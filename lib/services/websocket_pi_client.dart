import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;

import '../models/player_stats.dart';
import 'pi_client_base.dart';

/// WebSocket-Client für die Kommunikation mit dem Raspberry Pi (WEB VERSION)
/// 
/// Verwendet dart:html WebSocket für Browser-Kompatibilität
class WebSocketPiClient implements PiClientBase {
  final Uri uri;
  html.WebSocket? _socket;
  Timer? _reconnectTimer;
  Timer? _pingTimer;
  int _reconnectAttempts = 0;
  static const int _maxReconnectAttempts = 5;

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

  @override
  bool get isConnected => _socket != null && _socket!.readyState == html.WebSocket.OPEN;

  WebSocketPiClient(this.uri);

  @override
  Future<void> connect() async {
    try {
      print('[WebSocketPiClient-Web] 🔌 Verbinde zu $uri...');
      _socket = html.WebSocket(uri.toString());

      _socket!.onOpen.listen((_) {
        _reconnectAttempts = 0;
        onConnectionStatusChange?.call(true);
        print('[WebSocketPiClient-Web] ✓ Verbunden!');
        _startPingTimer();
      });

      _socket!.onMessage.listen((html.MessageEvent event) {
        _handleMessage(event.data);
      });

      _socket!.onError.listen((event) {
        print('[WebSocketPiClient-Web] ✗ WebSocket-Fehler: $event');
        _handleError(event);
      });

      _socket!.onClose.listen((_) {
        _handleDisconnect();
      });

    } catch (e) {
      print('[WebSocketPiClient-Web] ✗ Verbindungsfehler: $e');
      _attemptReconnect();
    }
  }

  @override
  Future<void> sendRoster(
      List<Map<String, dynamic>> roster, {
        int? startingScore,
        String? checkout,
        int? bestOfSets,
        int? legsPerSet,
      }) async {
    if (_socket == null || !isConnected) {
      print('[WebSocketPiClient-Web] ✗ Nicht verbunden - Roster ignoriert');
      return;
    }

    final message = jsonEncode({
      'type': 'roster',
      'players': roster,
      'startingScore': startingScore ?? 501,
      'checkout': checkout ?? 'Double Out',
      'bestOfSets': bestOfSets ?? 1,
      'legsPerSet': legsPerSet ?? 3,
      'timestamp': DateTime.now().toIso8601String(),
    });

    _socket!.send(message);
    print('[WebSocketPiClient-Web] ✓ Roster gesendet: ${roster.length} Spieler');
  }

  @override
  Future<void> sendActive(String playerId) async {
    if (_socket == null || !isConnected) return;

    final message = jsonEncode({
      'type': 'set_active',
      'playerId': playerId,
      'timestamp': DateTime.now().toIso8601String(),
    });

    _socket!.send(message);
    print('[WebSocketPiClient-Web] 👤 Aktiviere Spieler: $playerId');
  }

  @override
  Future<void> sendCorrection(String playerId, String value) async {
    if (_socket == null || !isConnected) return;

    final message = jsonEncode({
      'type': 'correction',
      'playerId': playerId,
      'value': value,
      'timestamp': DateTime.now().toIso8601String(),
    });

    _socket!.send(message);
    print('[WebSocketPiClient-Web] ✏️  Korrektur für $playerId: $value');
  }

  @override
  Future<void> sendScore(int score) async {
    if (_socket == null || !isConnected) return;

    final message = jsonEncode({
      'type': 'manual_score',
      'score': score,
      'timestamp': DateTime.now().toIso8601String(),
    });

    _socket!.send(message);
    print('[WebSocketPiClient-Web] ℹ️  Manueller Score: $score');
  }

  @override
  Future<void> sendUndo() async {
    if (_socket == null || !isConnected) return;

    final message = jsonEncode({
      'type': 'undo',
      'timestamp': DateTime.now().toIso8601String(),
    });

    _socket!.send(message);
    print('[WebSocketPiClient-Web] ↩️  Undo gesendet');
  }

  @override
  Future<void> sendNextPlayer() async {
    if (_socket == null || !isConnected) return;

    final message = jsonEncode({
      'type': 'next_player',
      'timestamp': DateTime.now().toIso8601String(),
    });

    _socket!.send(message);
    print('[WebSocketPiClient-Web] 🔘 Next Player gesendet (Taster gedrückt)');
  }

  @override
  Future<void> sendLegConfirmed(String playerId) async {
    if (_socket == null || !isConnected) return;

    final message = jsonEncode({
      'type': 'leg_confirmed',
      'playerId': playerId,
      'timestamp': DateTime.now().toIso8601String(),
    });

    _socket!.send(message);
    print('[WebSocketPiClient-Web] 🏁 Leg bestätigt für: $playerId');
  }

  @override
  Future<void> sendSetConfirmed(String playerId) async {
    if (_socket == null || !isConnected) return;

    final message = jsonEncode({
      'type': 'set_confirmed',
      'playerId': playerId,
      'timestamp': DateTime.now().toIso8601String(),
    });

    _socket!.send(message);
    print('[WebSocketPiClient-Web] 🏆 Set bestätigt für: $playerId');
  }

  @override
  Future<void> dispose() async {
    _reconnectTimer?.cancel();
    _pingTimer?.cancel();
    _socket?.close();
    _socket = null;
    onConnectionStatusChange?.call(false);
    print('[WebSocketPiClient-Web] ✓ Verbindung getrennt');
  }

  // -------------------- Message Handling --------------------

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
        case 'error':
          print('[WebSocketPiClient-Web] ✗ Fehler vom Pi: ${json['message']}');
          break;
        case 'pong':
        // Ping-Response vom Server
          break;
        default:
          print('[WebSocketPiClient-Web] ⚠️  Unbekannter Nachrichtentyp: $type');
      }
    } catch (e) {
      print('[WebSocketPiClient-Web] ✗ Fehler beim Parsen: $e');
    }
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
      final lastThree = lastThreeRaw?.map((e) => e.toString()).toList() ??
          const ['—', '—', '—'];

      final stats = PlayerStats(
        score: score,
        sum: sum,
        darts: darts,
        lastThree: lastThree,
        active: active,
        avg: avg,
      );

      onPlayerUpdate?.call(playerId, stats);
      print('[WebSocketPiClient-Web] 🎯 Update: Player $playerId → Score: $score, Avg: ${avg.toStringAsFixed(1)}');
    } catch (e) {
      print('[WebSocketPiClient-Web] ✗ Fehler beim Verarbeiten des Updates: $e');
    }
  }

  void _handleBust(Map<String, dynamic> json) {
    try {
      final playerId = json['playerId'] as String;
      onBust?.call(playerId);
      print('[WebSocketPiClient-Web] 🚫 BUST: Player $playerId');
    } catch (e) {
      print('[WebSocketPiClient-Web] ✗ Fehler beim Verarbeiten von Bust: $e');
    }
  }

  void _handleLegWon(Map<String, dynamic> json) {
    try {
      final playerId = json['playerId'] as String;
      final legsWon = json['legsWon'] as int;
      final legsNeeded = json['legsNeeded'] as int;
      onLegWon?.call(playerId, legsWon, legsNeeded);
      print('[WebSocketPiClient-Web] 🏁 LEG WON: Player $playerId ($legsWon/$legsNeeded)');
    } catch (e) {
      print('[WebSocketPiClient-Web] ✗ Fehler beim Verarbeiten von Leg Won: $e');
    }
  }

  void _handleSetWon(Map<String, dynamic> json) {
    try {
      final playerId = json['playerId'] as String;
      final setsWon = json['setsWon'] as int;
      final setsNeeded = json['setsNeeded'] as int;
      onSetWon?.call(playerId, setsWon, setsNeeded);
      print('[WebSocketPiClient-Web] 🏆 SET WON: Player $playerId ($setsWon/$setsNeeded)');
    } catch (e) {
      print('[WebSocketPiClient-Web] ✗ Fehler beim Verarbeiten von Set Won: $e');
    }
  }

  void _handleGameOver(Map<String, dynamic> json) {
    try {
      final resultsRaw = json['results'] as List<dynamic>;
      final results = resultsRaw.map((e) => e as Map<String, dynamic>).toList();
      onGameOver?.call(results);
      print('[WebSocketPiClient-Web] 👑 GAME OVER!');
    } catch (e) {
      print('[WebSocketPiClient-Web] ✗ Fehler beim Verarbeiten von Game Over: $e');
    }
  }

  void _handleNextPlayerAuto(Map<String, dynamic> json) {
    try {
      final nextPlayerId = json['nextPlayerId'] as String?;
      print('[WebSocketPiClient-Web] ⏭️  AUTO-WECHSEL zu: ${nextPlayerId ?? "nächster Spieler"}');

      // Der neue aktive Spieler wird automatisch über player_update
      // mit active: true gesendet, daher keine weitere Aktion nötig
      // Der game_screen reagiert automatisch auf das active flag
    } catch (e) {
      print('[WebSocketPiClient-Web] ✗ Fehler beim Verarbeiten von Auto-Wechsel: $e');
    }
  }

  void _handleError(dynamic error) {
    print('[WebSocketPiClient-Web] ✗ WebSocket-Fehler: $error');
    onConnectionStatusChange?.call(false);
    _attemptReconnect();
  }

  void _handleDisconnect() {
    print('[WebSocketPiClient-Web] 🔌 Verbindung getrennt');
    _socket = null;
    onConnectionStatusChange?.call(false);
    _attemptReconnect();
  }

  // -------------------- Reconnect Logic --------------------

  void _attemptReconnect() {
    if (_reconnectAttempts >= _maxReconnectAttempts) {
      print('[WebSocketPiClient-Web] ✗ Max. Reconnect-Versuche erreicht');
      return;
    }

    _reconnectTimer?.cancel();
    _reconnectAttempts++;

    final delay = Duration(seconds: _reconnectAttempts * 2);
    print('[WebSocketPiClient-Web] 🔄 Reconnect in ${delay.inSeconds}s (Versuch $_reconnectAttempts/$_maxReconnectAttempts)');

    _reconnectTimer = Timer(delay, () {
      connect();
    });
  }

  // -------------------- Ping/Pong --------------------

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
        print('[WebSocketPiClient-Web] ✗ Ping fehlgeschlagen: $e');
      }
    });
  }
}