import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;

import '../models/player_stats.dart';
import 'pi_client_base.dart';

typedef ScreenSyncCallback = void Function(String route, Map<String, dynamic>? args);

class WebSocketPiClient implements PiClientBase {
  html.WebSocket? _socket;

  Timer? _reconnectTimer;
  Timer? _pingTimer;

  int _reconnectAttempts = 0;
  static const int _maxReconnectAttempts = 5;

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

      _socket!.onClose.listen((_) {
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

    try {
      _socket?.close();
    } catch (_) {}

    _socket = null;
    onConnectionStatusChange?.call(false);
  }

  void _handleError(dynamic error) {
    onConnectionStatusChange?.call(false);
    _attemptReconnect();
  }

  void _handleDisconnect() {
    _socket = null;
    onConnectionStatusChange?.call(false);
    _attemptReconnect();
  }

  void _attemptReconnect() {
    if (_reconnectAttempts >= _maxReconnectAttempts) {
      print('[WS] Max Reconnects erreicht');
      return;
    }

    _reconnectTimer?.cancel();
    _reconnectAttempts++;

    final delay = Duration(seconds: _reconnectAttempts * 2);
    print('[WS] Reconnect in ${delay.inSeconds}s');

    _reconnectTimer = Timer(delay, () {
      connect();
    });
  }

  void _startPingTimer() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      if (_socket == null || !isConnected) {
        timer.cancel();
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
      }
    });
  }

  // -------------------------
  // Send helpers
  // -------------------------
  void _sendJson(Map<String, dynamic> obj) {
    if (_socket == null || !isConnected) return;
    _socket!.send(jsonEncode(obj));
  }

  /// Navigation senden - wird vom SyncNavigatorObserver aufgerufen
  Future<void> sendNavigate(String route, [Map<String, dynamic>? args]) async {
    // Nicht senden wenn Navigation vom Server kam
    if (_isRemoteNavigation) return;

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
        case 'pong':
        // ok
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

      Map<String, dynamic>? args;
      if (argsRaw != null && argsRaw is Map) {
        args = Map<String, dynamic>.from(argsRaw);
      }

      // Flag setzen damit der Observer nicht wieder sendet
      _isRemoteNavigation = true;

      onScreenSync?.call(route, args);
      print('[WS] Screen sync: $route');

      // Flag nach kurzer Verzögerung zurücksetzen
      Future.delayed(const Duration(milliseconds: 100), () {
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
}