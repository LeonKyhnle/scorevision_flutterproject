import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;

import '../models/player_stats.dart';
import 'pi_client_base.dart';

typedef ScreenSyncCallback = void Function(String route, Map<String, dynamic>? args);

/// Callback fuer LED-Status Updates vom Server
typedef LightingStatusCallback = void Function(bool enabled);

class WebSocketPiClient implements PiClientBase {
  html.WebSocket? _socket;

  Timer? _reconnectTimer;
  Timer? _pingTimer;

  /// FIX: Letzten Pong-Zeitpunkt tracken fuer Verbindungs-Watchdog
  DateTime _lastPong = DateTime.now();

  int _reconnectAttempts = 0;
  static const int _maxReconnectAttempts = 10;

  /// WS-Port (FastAPI läuft auf 8000)
  final int wsPort;

  /// WS-Path
  final String wsPath;

  /// Flag um Endlosschleife zu vermeiden
  /// Wenn true: Navigation kam vom Server, nicht wieder raussenden
  bool _isRemoteNavigation = false;

  bool get isRemoteNavigation => _isRemoteNavigation;

  void setRemoteNavigation(bool value) {
    _isRemoteNavigation = value;
  }

  /// Aktuelle Route tracken um doppelte Navigationen zu vermeiden
  String _currentRoute = '';

  /// Letzter per screen_sync übertragener Spielmodus (kleingeschrieben)
  String? _lastScreenSyncGameMode;

  /// Flag ob gerade ein State-Restore laeuft (Reconnect)
  /// Waehrend State-Restore soll kein Roster gesendet werden
  bool _isStateRestore = false;

  bool get isStateRestore => _isStateRestore;

  /// FIX: Zaehler fuer erwartete player_updates bei State-Restore
  /// Wird auf Anzahl Spieler gesetzt, bei jedem player_update decrementiert
  int _stateRestoreRemaining = 0;

  /// FIX: Safety-Timer fuer State-Restore (falls player_updates nicht kommen)
  Timer? _stateRestoreSafetyTimer;

  /// FIX: Debounce-Timer fuer Reconnects - verhindert Reconnect-Sturm
  bool _isReconnecting = false;

  WebSocketPiClient({
    this.wsPort = 8000,
    this.wsPath = '/ws',
  });

  // -------------------------
  // Callbacks
  // -------------------------
  @override
  PlayerUpdate? onPlayerUpdate;

  @override
  ConnectionStatusChange? onConnectionStatusChange;

  @override
  BustCallback? onBust;

  @override
  LegWonCallback? onLegWon;

  @override
  SetWonCallback? onSetWon;

  @override
  GameOverCallback? onGameOver;

  ScreenSyncCallback? onScreenSync;

  /// Callback fuer LED-Status
  LightingStatusCallback? onLightingStatus;

  @override
  bool get isConnected =>
      _socket != null && _socket!.readyState == html.WebSocket.OPEN;

  // -------------------------
  // Connect / Disconnect
  // -------------------------
  Uri _buildWsUri() {
    final isHttps = html.window.location.protocol == 'https:';
    final host = html.window.location.hostname;

    return Uri(
      scheme: isHttps ? 'wss' : 'ws',
      host: host,
      port: wsPort,
      path: wsPath,
    );
  }

  @override
  Future<void> connect() async {
    if (_socket != null &&
        (_socket!.readyState == html.WebSocket.OPEN ||
            _socket!.readyState == html.WebSocket.CONNECTING)) {
      return;
    }

    try {
      final wsUri = _buildWsUri();

      print('[WS] Verbinde zu $wsUri...');
      _socket = html.WebSocket(wsUri.toString());

      _socket!.onOpen.listen((_) {
        _reconnectAttempts = 0;
        _isReconnecting = false;
        _lastPong = DateTime.now();
        onConnectionStatusChange?.call(true);
        print('[WS] Verbunden!');
        _startPingTimer();
      });

      _socket!.onMessage.listen((html.MessageEvent event) {
        _handleMessage(event.data);
      });

      _socket!.onError.listen((event) {
        print('[WS] Fehler: $event');
        _handleError(event);
      });

      _socket!.onClose.listen((html.CloseEvent event) {
        // FIX: Close-Code loggen fuer Debugging
        print('[WS] Verbindung geschlossen - Code: ${event.code}, Reason: ${event.reason}');
        _handleDisconnect();
      });
    } catch (e) {
      print('[WS] Verbindungsfehler: $e');
      _attemptReconnect();
    }
  }

  @override
  Future<void> dispose() async {
    _reconnectTimer?.cancel();
    _pingTimer?.cancel();
    _stateRestoreSafetyTimer?.cancel();

    try {
      _socket?.close();
    } catch (_) {}

    _socket = null;
    _isReconnecting = false;
    _isStateRestore = false;
    _stateRestoreRemaining = 0;
    onConnectionStatusChange?.call(false);
  }

  void _handleError(dynamic error) {
    // FIX: Nicht sofort reconnecten wenn bereits einer laeuft
    if (!_isReconnecting) {
      onConnectionStatusChange?.call(false);
      _attemptReconnect();
    }
  }

  void _handleDisconnect() {
    _pingTimer?.cancel();
    _socket = null;

    // FIX: Nicht sofort reconnecten wenn bereits einer laeuft
    if (!_isReconnecting) {
      onConnectionStatusChange?.call(false);
      _attemptReconnect();
    }
  }

  void _attemptReconnect() {
    if (_reconnectAttempts >= _maxReconnectAttempts) {
      print('[WS] Max Reconnects erreicht');
      _isReconnecting = false;
      return;
    }

    if (_isReconnecting) return;
    _isReconnecting = true;

    _reconnectTimer?.cancel();
    _reconnectAttempts++;

    final delay = Duration(seconds: _reconnectAttempts * 2);
    print('[WS] Reconnect in ${delay.inSeconds}s (Versuch $_reconnectAttempts/$_maxReconnectAttempts)');

    _reconnectTimer = Timer(delay, () {
      _isReconnecting = false;
      connect();
    });
  }

  void _startPingTimer() {
    _pingTimer?.cancel();
    _lastPong = DateTime.now();

    // Ping alle 10s - Server antwortet mit pong
    _pingTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
      if (_socket == null || !isConnected) {
        timer.cancel();
        return;
      }

      // FIX: Kein Pong seit 25s? -> Verbindung ist tot
      final sincePong = DateTime.now().difference(_lastPong).inSeconds;
      if (sincePong > 25) {
        print('[WS] Pong-Timeout (${sincePong}s) - Verbindung tot, Reconnect');
        timer.cancel();
        try {
          _socket?.close();
        } catch (_) {}
        _handleDisconnect();
        return;
      }

      try {
        final ping = jsonEncode({
          'type': 'ping',
          'timestamp': DateTime.now().toIso8601String(),
        });
        _socket!.send(ping);
      } catch (e) {
        print('[WS] Ping fehlgeschlagen: $e');
        timer.cancel();
        _handleDisconnect();
      }
    });
  }

  // -------------------------
  // State-Restore Helpers
  // -------------------------

  /// FIX: Startet State-Restore mit event-basiertem Ende statt Timer
  void _startStateRestore(int expectedUpdates) {
    _isStateRestore = true;
    _stateRestoreRemaining = expectedUpdates;

    // Safety-Timer: Falls player_updates nie kommen, nach 5s aufgeben
    _stateRestoreSafetyTimer?.cancel();
    _stateRestoreSafetyTimer = Timer(const Duration(seconds: 5), () {
      if (_isStateRestore) {
        _isStateRestore = false;
        _stateRestoreRemaining = 0;
        print('[WS] State-Restore Timeout (Safety) - Flag zurueckgesetzt');
      }
    });

    print('[WS] State-Restore gestartet (erwarte $expectedUpdates player_updates)');
  }

  /// FIX: Wird bei jedem player_update aufgerufen waehrend State-Restore
  void _onStateRestoreUpdate() {
    if (!_isStateRestore) return;

    _stateRestoreRemaining--;
    if (_stateRestoreRemaining <= 0) {
      _isStateRestore = false;
      _stateRestoreRemaining = 0;
      _stateRestoreSafetyTimer?.cancel();
      print('[WS] State-Restore abgeschlossen (alle player_updates empfangen)');
    }
  }

  // -------------------------
  // Send helpers
  // -------------------------
  void _sendJson(Map<String, dynamic> obj) {
    if (_socket == null || !isConnected) {
      print('[WS] Kann nicht senden - nicht verbunden');
      return;
    }
    try {
      _socket!.send(jsonEncode(obj));
    } catch (e) {
      print('[WS] Send fehlgeschlagen: $e');
    }
  }

  /// Navigation senden - wird vom SyncNavigatorObserver aufgerufen
  Future<void> sendNavigate(String route, [Map<String, dynamic>? args]) async {
    // Nicht senden wenn Navigation vom Server kam
    if (_isRemoteNavigation) return;

    // Nicht senden waehrend State-Restore (Reconnect)
    if (_isStateRestore) {
      print('[WS] Navigate unterdrueckt (State-Restore): $route');
      return;
    }

    _currentRoute = route;

    _sendJson({
      'type': 'navigate',
      'route': route,
      'args': args,
      'timestamp': DateTime.now().toIso8601String(),
    });
    print('[WS] Navigate: $route');
  }

  @override
  Future<void> sendRoster(
      List<Map<String, dynamic>> roster, {
        int? startingScore,
        String? checkout,
        int? bestOfSets,
        int? legsPerSet,
      }) async {
    // Waehrend State-Restore kein Roster senden
    // Der Server sendet uns den aktuellen Spielstand per player_update
    if (_isStateRestore) {
      print('[WS] Roster unterdrueckt (State-Restore, Spiel laeuft bereits)');
      return;
    }

    _sendJson({
      'type': 'roster',
      'players': roster,
      'startingScore': startingScore ?? 501,
      'checkout': checkout ?? 'Double Out',
      'bestOfSets': bestOfSets ?? 1,
      'legsPerSet': legsPerSet ?? 3,
      'timestamp': DateTime.now().toIso8601String(),
    });
    print('[WS] Roster gesendet: ${roster.length} Spieler');
  }

  @override
  Future<void> sendActive(String playerId) async {
    _sendJson({
      'type': 'set_active',
      'playerId': playerId,
      'timestamp': DateTime.now().toIso8601String(),
    });
  }

  @override
  Future<void> sendCorrection(String playerId, String value) async {
    _sendJson({
      'type': 'correction',
      'playerId': playerId,
      'value': value,
      'timestamp': DateTime.now().toIso8601String(),
    });
  }

  @override
  Future<void> sendScore(int score) async {
    _sendJson({
      'type': 'manual_score',
      'score': score,
      'timestamp': DateTime.now().toIso8601String(),
    });
  }

  @override
  Future<void> sendUndo() async {
    _sendJson({
      'type': 'undo',
      'timestamp': DateTime.now().toIso8601String(),
    });
  }

  @override
  Future<void> sendNextPlayer() async {
    _sendJson({
      'type': 'next_player',
      'timestamp': DateTime.now().toIso8601String(),
    });
  }

  @override
  Future<void> sendLegConfirmed(String playerId) async {
    _sendJson({
      'type': 'leg_confirmed',
      'playerId': playerId,
      'timestamp': DateTime.now().toIso8601String(),
    });
  }

  @override
  Future<void> sendSetConfirmed(String playerId) async {
    _sendJson({
      'type': 'set_confirmed',
      'playerId': playerId,
      'timestamp': DateTime.now().toIso8601String(),
    });
  }

  /// LED-Beleuchtung an/aus senden
  Future<void> sendLighting(bool enabled) async {
    _sendJson({
      'type': 'lighting',
      'enabled': enabled,
      'timestamp': DateTime.now().toIso8601String(),
    });
    print('[WS] Licht: ${enabled ? "AN" : "AUS"}');
  }

  // -------------------------
  // Incoming messages
  // -------------------------
  void _handleMessage(dynamic data) {
    try {
      final json = jsonDecode(data as String) as Map<String, dynamic>;
      final type = json['type'] as String?;

      switch (type) {
        case 'player_update':
          _handlePlayerUpdate(json);
          break;
        case 'bust':
          _handleBust(json);
          break;
        case 'leg_won':
          _handleLegWon(json);
          break;
        case 'set_won':
          _handleSetWon(json);
          break;
        case 'game_over':
          _handleGameOver(json);
          break;
        case 'next_player_auto':
          _handleNextPlayerAuto(json);
          break;
        case 'screen_sync':
          _handleScreenSync(json);
          break;
        case 'roster':
          _handleRoster(json);
          break;
        case 'lighting_status':
          _handleLightingStatus(json);
          break;
        case 'pong':
          _lastPong = DateTime.now();
          break;
        default:
          print('[WS] Unbekannt: $type');
      }
    } catch (e) {
      print('[WS] Parse-Fehler: $e');
    }
  }

  void _handleScreenSync(Map<String, dynamic> json) {
    try {
      final route = json['route'] as String;
      final argsRaw = json['args'];
      final isStateRestore = json['is_state_restore'] as bool? ?? false;

      // LED-Status aus screen_sync lesen (falls vorhanden)
      final ledOn = json['led_on'] as bool?;
      if (ledOn != null) {
        onLightingStatus?.call(ledOn);
      }

      Map<String, dynamic>? args;
      if (argsRaw != null && argsRaw is Map) {
        args = Map<String, dynamic>.from(argsRaw);
      }

      // Versuche eingehenden gameMode heuristisch zu bestimmen (falls vorhanden)
      String? incomingGameMode;
      try {
        if (args != null) {
          incomingGameMode = (args['gameMode'] as String?)?.toLowerCase();
          final settingsMap = args['settings'] is Map ? Map<String, dynamic>.from(args['settings']) : null;
          incomingGameMode ??= settingsMap?['gameMode']?.toString()?.toLowerCase();

          if (incomingGameMode == null && settingsMap != null) {
            final checkout = (settingsMap['checkout'] as String?)?.toLowerCase() ?? '';
            final startingScore = (settingsMap['startingScore'] as int?) ?? (settingsMap['points'] as int?) ?? 501;
            if (checkout.contains('best of 9') || checkout.contains('bestof9') || checkout.contains('best of')) {
              incomingGameMode = 'bestof9';
            } else if (checkout.contains('shanghai') || startingScore == 0) {
              if (checkout.contains('shanghai')) incomingGameMode = 'shanghai';
              else {
                final rounds = (settingsMap['rounds'] as int?) ?? 0;
                if (rounds == 9) incomingGameMode = 'bestof9';
                else if (startingScore == 0) incomingGameMode = 'shanghai';
              }
            } else {
              incomingGameMode = 'x01';
            }
          }
        }
      } catch (_) {
        incomingGameMode = null;
      }

      // ============================================================
      // Route-Check IMMER durchfuehren - auch bei State-Restore!
      // ============================================================
      if (route == _currentRoute) {
        if (incomingGameMode != null && _lastScreenSyncGameMode != null && incomingGameMode == _lastScreenSyncGameMode) {
          print('[WS] Screen sync ignoriert (bereits auf $route, Modus: $incomingGameMode)');
          if (isStateRestore) {
            int expectedUpdates = 0;
            if (args != null && args['players'] != null) {
              final players = args['players'];
              if (players is List) expectedUpdates = players.length;
            }
            if (expectedUpdates <= 0) expectedUpdates = 2;
            _startStateRestore(expectedUpdates);
          }
          return;
        }
        print('[WS] Screen sync: gleiche Route $route, aber Modus-Wechsel erkannt (incoming: $incomingGameMode, last: $_lastScreenSyncGameMode) — Sync wird erzwungen');
      }

      // FIX: State-Restore Flag event-basiert setzen
      if (isStateRestore) {
        int expectedUpdates = 0;
        if (args != null && args['players'] != null) {
          final players = args['players'];
          if (players is List) {
            expectedUpdates = players.length;
          }
        }
        if (expectedUpdates <= 0) expectedUpdates = 2;
        _startStateRestore(expectedUpdates);
      }

      // ============================================================
      // FIX: Erkannten gameMode in args injizieren damit main.dart
      // den Modus korrekt empfaengt (vorher ging er verloren!)
      // ============================================================
      if (incomingGameMode != null) {
        args ??= {};
        args['gameMode'] = incomingGameMode;
        // Auch in settings reinschreiben falls vorhanden
        if (args['settings'] is Map) {
          final settingsMap = Map<String, dynamic>.from(args['settings'] as Map);
          settingsMap['gameMode'] = incomingGameMode;
          args['settings'] = settingsMap;
        }
      }

      // Flag setzen damit der Observer nicht wieder sendet
      _isRemoteNavigation = true;

      _currentRoute = route;
      // Speichere den übertagenen Modus
      if (incomingGameMode != null) _lastScreenSyncGameMode = incomingGameMode;
      onScreenSync?.call(route, args);
      print('[WS] Screen sync: $route (gameMode: $incomingGameMode)${isStateRestore ? ' (restore)' : ''}');

      // Remote-Navigation Flag nach kurzer Verzoegerung zuruecksetzen
      Future.delayed(const Duration(milliseconds: 500), () {
        _isRemoteNavigation = false;
      });
    } catch (e) {
      print('[WS] Screen sync Fehler: $e');
    }
  }

  void _handleRoster(Map<String, dynamic> json) {
    // Roster-Daten werden über screen_sync mit args weitergegeben
    print('[WS] Roster empfangen');
  }

  void _handlePlayerUpdate(Map<String, dynamic> json) {
    try {
      // FIX: State-Restore Fortschritt tracken
      if (_isStateRestore) {
        _onStateRestoreUpdate();
      }

      final playerId = json['playerId'] as String;
      final score = json['score'] as int;
      final sum = json['sum'] as int;
      final darts = json['darts'] as int;
      final active = json['active'] as bool? ?? false;
      final avg = (json['avg'] as num?)?.toDouble() ?? 0.0;

      final lastThreeRaw = json['lastThree'] as List<dynamic>?;
      final lastThree =
          lastThreeRaw?.map((e) => e.toString()).toList() ?? const ['-', '-', '-'];

      final stats = PlayerStats(
        score: score,
        sum: sum,
        darts: darts,
        lastThree: lastThree,
        active: active,
        avg: avg,
      );

      onPlayerUpdate?.call(playerId, stats);
    } catch (e) {
      print('[WS] PlayerUpdate Fehler: $e');
    }
  }

  void _handleBust(Map<String, dynamic> json) {
    try {
      final playerId = json['playerId'] as String;
      onBust?.call(playerId);
    } catch (e) {
      print('[WS] Bust Fehler: $e');
    }
  }

  void _handleLegWon(Map<String, dynamic> json) {
    try {
      final playerId = json['playerId'] as String;
      final legsWon = json['legsWon'] as int;
      final legsNeeded = json['legsNeeded'] as int;
      onLegWon?.call(playerId, legsWon, legsNeeded);
    } catch (e) {
      print('[WS] LegWon Fehler: $e');
    }
  }

  void _handleSetWon(Map<String, dynamic> json) {
    try {
      final playerId = json['playerId'] as String;
      final setsWon = json['setsWon'] as int;
      final setsNeeded = json['setsNeeded'] as int;
      onSetWon?.call(playerId, setsWon, setsNeeded);
    } catch (e) {
      print('[WS] SetWon Fehler: $e');
    }
  }

  void _handleGameOver(Map<String, dynamic> json) {
    try {
      final resultsRaw = json['results'] as List<dynamic>?;
      final results = resultsRaw
          ?.map((e) => Map<String, dynamic>.from(e as Map))
          .toList() ??
          [];
      onGameOver?.call(results);
    } catch (e) {
      print('[WS] GameOver Fehler: $e');
    }
  }

  void _handleNextPlayerAuto(Map<String, dynamic> json) {
    try {
      final nextPlayerId = json['nextPlayerId'] as String?;
      print('[WS] Nächster Spieler (auto): $nextPlayerId');
    } catch (e) {
      print('[WS] NextPlayerAuto Fehler: $e');
    }
  }

  /// LED-Status vom Server empfangen
  void _handleLightingStatus(Map<String, dynamic> json) {
    try {
      final enabled = json['enabled'] as bool? ?? false;
      onLightingStatus?.call(enabled);
      print('[WS] Licht-Status vom Server: ${enabled ? "AN" : "AUS"}');
    } catch (e) {
      print('[WS] LightingStatus Fehler: $e');
    }
  }

  /// Aktuelle Route setzen (z.B. beim App-Start)
  void updateCurrentRoute(String route) {
    _currentRoute = route;
  }
}