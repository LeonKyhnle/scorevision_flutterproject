import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;

import '../models/player_stats.dart';

// =============================================================================
// Callback-Typdefinitionen
// =============================================================================
typedef PlayerUpdate = void Function(String playerId, PlayerStats stats);
typedef ConnectionStatusChange = void Function(bool isConnected);
typedef BustCallback = void Function(String playerId);
typedef LegWonCallback = void Function(String playerId, int legsWon, int legsNeeded);
typedef SetWonCallback = void Function(String playerId, int setsWon, int setsNeeded);
typedef GameOverCallback = void Function(List<Map<String, dynamic>> results);
typedef ScreenSyncCallback = void Function(String route, Map<String, dynamic>? args);
typedef LightingStatusCallback = void Function(bool enabled);
typedef LegConfirmedCallback = void Function(String playerId);
typedef SetConfirmedCallback = void Function(String playerId);

// =============================================================================
// WebSocketPiClient
//
// Kommunikation zwischen Flutter-Frontend und Raspberry Pi Backend.
//
// GESENDET (Flutter → Pi):
//   ping             – Heartbeat (alle 10s), Server antwortet mit pong
//   navigate         – Screen-Navigation synchronisieren
//   roster           – Spieler-Aufstellung + Spieleinstellungen senden
//   set_active       – Spieler als aktiv markieren
//   correction       – Einzelnen Wurf korrigieren
//   manual_score     – Score manuell setzen (Debug/Testing)
//   undo             – Letzten Wurf rückgängig machen
//   next_player      – Nächster Spieler (manuell)
//   leg_confirmed    – Leg-Gewinn-Dialog bestätigt
//   set_confirmed    – Set-Gewinn-Dialog bestätigt
//   lighting         – LED-Beleuchtung an/aus
//
// EMPFANGEN (Pi → Flutter):
//   pong             – Antwort auf Ping (Heartbeat)
//   screen_sync      – Navigation + State-Restore bei Reconnect
//   roster           – Roster vom Server (wird über screen_sync verarbeitet)
//   player_update    – Aktueller Spielstand eines Spielers
//   bust             – Spieler hat überworfen
//   leg_won          – Spieler hat ein Leg gewonnen
//   set_won          – Spieler hat ein Set gewonnen
//   game_over        – Spiel ist beendet, Ergebnisse
//   next_player_auto – Server wechselt automatisch zum nächsten Spieler
//   leg_confirmed    – Ein anderer Client hat den Leg-Gewinn bestätigt
//   set_confirmed    – Ein anderer Client hat den Set-Gewinn bestätigt
//   lighting_status  – Aktueller LED-Status vom Server
// =============================================================================

class WebSocketPiClient {
  html.WebSocket? _socket;

  Timer? _reconnectTimer;
  Timer? _pingTimer;

  /// Letzten Pong-Zeitpunkt tracken für Verbindungs-Watchdog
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

  /// Flag ob gerade ein State-Restore läuft (Reconnect)
  /// Während State-Restore soll kein Roster gesendet werden
  bool _isStateRestore = false;

  bool get isStateRestore => _isStateRestore;

  /// Zähler für erwartete player_updates bei State-Restore
  int _stateRestoreRemaining = 0;

  /// Safety-Timer für State-Restore (falls player_updates nicht kommen)
  Timer? _stateRestoreSafetyTimer;

  /// Debounce für Reconnects - verhindert Reconnect-Sturm
  bool _isReconnecting = false;

  /// Visibility-Handler nur einmal registrieren
  bool _visibilityHandlerRegistered = false;

  WebSocketPiClient({
    this.wsPort = 8000,
    this.wsPath = '/ws',
  });

  // ==========================================================================
  // Callbacks
  // ==========================================================================
  PlayerUpdate? onPlayerUpdate;
  ConnectionStatusChange? onConnectionStatusChange;
  BustCallback? onBust;
  LegWonCallback? onLegWon;
  SetWonCallback? onSetWon;
  GameOverCallback? onGameOver;
  ScreenSyncCallback? onScreenSync;
  LightingStatusCallback? onLightingStatus;
  LegConfirmedCallback? onLegConfirmed;
  SetConfirmedCallback? onSetConfirmed;

  bool get isConnected =>
      _socket != null && _socket!.readyState == html.WebSocket.OPEN;

  // ==========================================================================
  // Verbindung (Connect / Disconnect / Reconnect)
  // ==========================================================================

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

  Future<void> connect() async {
    // Visibility-Handler einmalig registrieren
    if (!_visibilityHandlerRegistered) {
      _setupVisibilityHandler();
      _visibilityHandlerRegistered = true;
    }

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
        print('[WS] Verbindung geschlossen - Code: ${event.code}, Reason: ${event.reason}');
        _handleDisconnect();
      });
    } catch (e) {
      print('[WS] Verbindungsfehler: $e');
      _attemptReconnect();
    }
  }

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
    if (!_isReconnecting) {
      onConnectionStatusChange?.call(false);
      _attemptReconnect();
    }
  }

  void _handleDisconnect() {
    _pingTimer?.cancel();
    _socket = null;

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

  // ==========================================================================
  // Visibility-Handler: Tab kommt zurück → Verbindung sofort prüfen
  //
  // Browser drosseln Timer in inaktiven Tabs (teils auf 1min+).
  // Das führt dazu, dass Ping/Pong-Timeouts und Reconnect-Timer nicht
  // greifen. Statt sich auf Timer zu verlassen, reagieren wir auf das
  // visibilitychange-Event, das sofort feuert wenn der User zurückkommt.
  // ==========================================================================

  void _setupVisibilityHandler() {
    html.document.onVisibilityChange.listen((_) {
      if (html.document.visibilityState == 'visible') {
        print('[WS] Tab wieder sichtbar – prüfe Verbindung');

        // Reconnect-Counter zurücksetzen, damit wir nicht in einem
        // ausgeschöpften Zustand stecken bleiben
        _reconnectAttempts = 0;

        if (!isConnected) {
          print('[WS] Nicht verbunden – sofortiger Reconnect');
          _isReconnecting = false;
          _reconnectTimer?.cancel();
          connect();
        } else {
          // Verbindung sieht offen aus, könnte aber Zombie sein
          // (TCP noch nicht abgebaut, Server hat längst getrennt)
          // → Sofort Ping senden, Pong-Timeout greift beim nächsten Zyklus
          _lastPong = DateTime.now();
          try {
            _socket!.send(jsonEncode({
              'type': 'ping',
              'timestamp': DateTime.now().toIso8601String(),
            }));
            print('[WS] Ping nach Tab-Wechsel gesendet');
          } catch (e) {
            print('[WS] Zombie-Verbindung erkannt – Reconnect');
            _handleDisconnect();
          }
        }
      }
    });
  }

  /// Ping alle 10s senden. Kein Pong seit 25s → Verbindung tot → Reconnect
  void _startPingTimer() {
    _pingTimer?.cancel();
    _lastPong = DateTime.now();

    _pingTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
      if (_socket == null || !isConnected) {
        timer.cancel();
        return;
      }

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

  // ==========================================================================
  // State-Restore (bei Reconnect)
  //
  // Wenn ein Client sich neu verbindet, schickt der Server einen screen_sync
  // mit is_state_restore=true. Während des Restores werden Navigate und
  // Roster unterdrückt, bis alle erwarteten player_updates eingetroffen sind.
  // ==========================================================================

  void _startStateRestore(int expectedUpdates) {
    _isStateRestore = true;
    _stateRestoreRemaining = expectedUpdates;

    // Safety-Timer: Falls player_updates nie kommen, nach 5s aufgeben
    _stateRestoreSafetyTimer?.cancel();
    _stateRestoreSafetyTimer = Timer(const Duration(seconds: 5), () {
      if (_isStateRestore) {
        _isStateRestore = false;
        _stateRestoreRemaining = 0;
        print('[WS] State-Restore Timeout (Safety) - Flag zurückgesetzt');
      }
    });

    print('[WS] State-Restore gestartet (erwarte $expectedUpdates player_updates)');
  }

  /// Wird bei jedem player_update während State-Restore aufgerufen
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

  // ==========================================================================
  // Senden (Flutter → Pi)
  // ==========================================================================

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

  /// [navigate] Screen-Navigation an alle Clients synchronisieren
  Future<void> sendNavigate(String route, [Map<String, dynamic>? args]) async {
    if (_isRemoteNavigation) return;

    if (_isStateRestore) {
      print('[WS] Navigate unterdrückt (State-Restore): $route');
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

  /// [roster] Spieler-Aufstellung + Spieleinstellungen an den Pi senden
  Future<void> sendRoster(
      List<Map<String, dynamic>> roster, {
        int? startingScore,
        String? checkout,
        int? bestOfSets,
        int? legsPerSet,
        String? gameMode,
      }) async {
    if (_isStateRestore) {
      print('[WS] Roster unterdrückt (State-Restore, Spiel läuft bereits)');
      return;
    }

    _sendJson({
      'type': 'roster',
      'players': roster,
      'startingScore': startingScore ?? 501,
      'checkout': checkout ?? 'Double Out',
      'bestOfSets': bestOfSets ?? 1,
      'legsPerSet': legsPerSet ?? 3,
      'gameMode': gameMode ?? 'x01',
      'timestamp': DateTime.now().toIso8601String(),
    });
    print('[WS] Roster gesendet: ${roster.length} Spieler (Modus: ${gameMode ?? "x01"})');
  }

  /// [set_active] Spieler als aktiv markieren
  Future<void> sendActive(String playerId) async {
    _sendJson({
      'type': 'set_active',
      'playerId': playerId,
      'timestamp': DateTime.now().toIso8601String(),
    });
  }

  /// [correction] Einzelnen Wurf korrigieren
  Future<void> sendCorrection(String playerId, String value) async {
    _sendJson({
      'type': 'correction',
      'playerId': playerId,
      'value': value,
      'timestamp': DateTime.now().toIso8601String(),
    });
  }

  /// [manual_score] Score manuell setzen (Debug/Testing)
  Future<void> sendScore(int score) async {
    _sendJson({
      'type': 'manual_score',
      'score': score,
      'timestamp': DateTime.now().toIso8601String(),
    });
  }

  /// [undo] Letzten Wurf rückgängig machen
  Future<void> sendUndo() async {
    _sendJson({
      'type': 'undo',
      'timestamp': DateTime.now().toIso8601String(),
    });
  }

  /// [next_player] Nächster Spieler (manuell)
  Future<void> sendNextPlayer() async {
    _sendJson({
      'type': 'next_player',
      'timestamp': DateTime.now().toIso8601String(),
    });
  }

  /// [leg_confirmed] Leg-Gewinn-Dialog wurde bestätigt, Pi kann weitermachen
  Future<void> sendLegConfirmed(String playerId) async {
    _sendJson({
      'type': 'leg_confirmed',
      'playerId': playerId,
      'timestamp': DateTime.now().toIso8601String(),
    });
  }

  /// [set_confirmed] Set-Gewinn-Dialog wurde bestätigt, Pi kann weitermachen
  Future<void> sendSetConfirmed(String playerId) async {
    _sendJson({
      'type': 'set_confirmed',
      'playerId': playerId,
      'timestamp': DateTime.now().toIso8601String(),
    });
  }

  /// [lighting] LED-Beleuchtung an/aus
  Future<void> sendLighting(bool enabled) async {
    _sendJson({
      'type': 'lighting',
      'enabled': enabled,
      'timestamp': DateTime.now().toIso8601String(),
    });
    print('[WS] Licht: ${enabled ? "AN" : "AUS"}');
  }

  // ==========================================================================
  // Empfangen (Pi → Flutter)
  // ==========================================================================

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
        case 'leg_confirmed':
          _handleLegConfirmed(json);
          break;
        case 'set_confirmed':
          _handleSetConfirmed(json);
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

  /// [screen_sync] Navigation + State-Restore bei Reconnect
  /// Enthält Route, Args, gameMode-Heuristik und optionalen LED-Status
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

      // gameMode heuristisch bestimmen:
      // 1) Explizites gameMode-Feld (args oder args.settings)
      // 2) Fallback: checkout-String und startingScore auswerten
      String? incomingGameMode;
      try {
        if (args != null) {
          incomingGameMode = (args['gameMode'] as String?)?.toLowerCase();

          final settingsMap = args['settings'] is Map
              ? Map<String, dynamic>.from(args['settings'])
              : null;
          incomingGameMode ??= (settingsMap?['gameMode'] as String?)?.toLowerCase();

          if (incomingGameMode == null) {
            final checkout = (settingsMap?['checkout'] as String?)?.toLowerCase()
                ?? (args['checkout'] as String?)?.toLowerCase()
                ?? '';
            final startingScore = (settingsMap?['startingScore'] as int?)
                ?? (args['startingScore'] as int?)
                ?? (settingsMap?['points'] as int?)
                ?? (args['points'] as int?)
                ?? 501;

            if (checkout.contains('best of 9') || checkout.contains('bestof9') || checkout.contains('best of')) {
              incomingGameMode = 'bestof9';
            } else if (checkout.contains('shanghai')) {
              incomingGameMode = 'shanghai';
            } else if (startingScore == 0) {
              final rounds = (settingsMap?['rounds'] as int?) ?? (args['rounds'] as int?) ?? 0;
              if (rounds == 9) {
                incomingGameMode = 'bestof9';
              } else {
                incomingGameMode = 'shanghai';
              }
            } else if (checkout.isNotEmpty) {
              incomingGameMode = 'x01';
            }
          }
        }
      } catch (_) {
        incomingGameMode = null;
      }

      // Route-Check: gleiche Route + gleicher Modus → ignorieren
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

      // State-Restore starten falls nötig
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

      // Erkannten gameMode in args injizieren damit main.dart
      // den Modus korrekt empfängt
      if (incomingGameMode != null) {
        args ??= {};
        args['gameMode'] = incomingGameMode;
        if (args['settings'] is Map) {
          final settingsMap = Map<String, dynamic>.from(args['settings'] as Map);
          settingsMap['gameMode'] = incomingGameMode;
          args['settings'] = settingsMap;
        }
      }

      // Flag setzen damit der NavigatorObserver nicht wieder sendet
      _isRemoteNavigation = true;

      _currentRoute = route;
      if (incomingGameMode != null) _lastScreenSyncGameMode = incomingGameMode;
      onScreenSync?.call(route, args);
      print('[WS] Screen sync: $route (gameMode: $incomingGameMode)${isStateRestore ? ' (restore)' : ''}');

      // Remote-Navigation Flag nach kurzer Verzögerung zurücksetzen
      Future.delayed(const Duration(milliseconds: 500), () {
        _isRemoteNavigation = false;
      });
    } catch (e) {
      print('[WS] Screen sync Fehler: $e');
    }
  }

  /// [roster] Roster vom Server empfangen (Daten kommen via screen_sync args)
  void _handleRoster(Map<String, dynamic> json) {
    print('[WS] Roster empfangen');
  }

  /// [player_update] Aktueller Spielstand: Score, Darts, Average, lastThree
  void _handlePlayerUpdate(Map<String, dynamic> json) {
    try {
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

  /// [bust] Spieler hat überworfen
  void _handleBust(Map<String, dynamic> json) {
    try {
      final playerId = json['playerId'] as String;
      onBust?.call(playerId);
    } catch (e) {
      print('[WS] Bust Fehler: $e');
    }
  }

  /// [leg_won] Spieler hat ein Leg gewonnen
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

  /// [set_won] Spieler hat ein Set gewonnen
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

  /// [game_over] Spiel beendet, Ergebnis-Liste zurückgeben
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

  /// [next_player_auto] Server wechselt automatisch zum nächsten Spieler
  void _handleNextPlayerAuto(Map<String, dynamic> json) {
    try {
      final nextPlayerId = json['nextPlayerId'] as String?;
      print('[WS] Nächster Spieler (auto): $nextPlayerId');
    } catch (e) {
      print('[WS] NextPlayerAuto Fehler: $e');
    }
  }

  /// [lighting_status] Aktueller LED-Status vom Server
  void _handleLightingStatus(Map<String, dynamic> json) {
    try {
      final enabled = json['enabled'] as bool? ?? false;
      onLightingStatus?.call(enabled);
      print('[WS] Licht-Status vom Server: ${enabled ? "AN" : "AUS"}');
    } catch (e) {
      print('[WS] LightingStatus Fehler: $e');
    }
  }

  /// [leg_confirmed] Ein anderer Client hat den Leg-Gewinn bestätigt
  /// Server broadcastet dies an alle anderen Clients → Dialog schliessen
  void _handleLegConfirmed(Map<String, dynamic> json) {
    try {
      final playerId = json['playerId'] as String;
      onLegConfirmed?.call(playerId);
      print('[WS] Leg-Bestätigung von anderem Client: $playerId');
    } catch (e) {
      print('[WS] LegConfirmed Fehler: $e');
    }
  }

  /// [set_confirmed] Ein anderer Client hat den Set-Gewinn bestätigt
  /// Server broadcastet dies an alle anderen Clients → Dialog schliessen
  void _handleSetConfirmed(Map<String, dynamic> json) {
    try {
      final playerId = json['playerId'] as String;
      onSetConfirmed?.call(playerId);
      print('[WS] Set-Bestätigung von anderem Client: $playerId');
    } catch (e) {
      print('[WS] SetConfirmed Fehler: $e');
    }
  }

  // ==========================================================================
  // Hilfsmethoden
  // ==========================================================================

  /// Aktuelle Route setzen (z.B. beim App-Start)
  void updateCurrentRoute(String route) {
    _currentRoute = route;
  }
}