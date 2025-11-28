import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/player_stats.dart';
import 'pi_client_base.dart';

/// WebSocket-Client für die Kommunikation mit dem Raspberry Pi
/// 
/// Verwendung im GameScreen (auf dem Raspberry Pi):
/// ```dart
/// final client = WebSocketPiClient(Uri.parse('ws://localhost:8080'));
/// ```
/// 
/// Erwartet JSON-Messages vom Python-Backend:
/// ```json
/// {
///   "type": "player_update",
///   "playerId": "1",
///   "score": 441,
///   "sum": 60,
///   "darts": 1,
///   "lastThree": ["60", "—", "—"],
///   "active": true
/// }
/// ```
class WebSocketPiClient implements PiClientBase {
  final Uri uri;
  WebSocket? _socket;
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
  bool get isConnected => _socket != null;

  WebSocketPiClient(this.uri);

  @override
  Future<void> connect() async {
    try {
      print('[WebSocketPiClient] 🔌 Verbinde zu $uri...');
      _socket = await WebSocket.connect(
        uri.toString(),
        headers: {'Client-Type': 'Flutter-Darts-App'},
      ).timeout(const Duration(seconds: 5));
      
      _reconnectAttempts = 0;
      onConnectionStatusChange?.call(true);
      print('[WebSocketPiClient] ✓ Verbunden!');
      
      // Nachrichten vom Pi empfangen
      _socket!.listen(
        _handleMessage,
        onError: _handleError,
        onDone: _handleDisconnect,
        cancelOnError: false,
      );
      
      // Ping alle 30 Sekunden um Verbindung aufrecht zu erhalten
      _startPingTimer();
      
    } on TimeoutException {
      print('[WebSocketPiClient] ✗ Timeout - Pi nicht erreichbar');
      _attemptReconnect();
    } catch (e) {
      print('[WebSocketPiClient] ✗ Verbindungsfehler: $e');
      _attemptReconnect();
    }
  }

  @override
  Future<void> sendRoster(List<Map<String, dynamic>> roster, {int? startingScore, String? checkout}) async {
    if (_socket == null) {
      print('[WebSocketPiClient] ✗ Nicht verbunden - Roster ignoriert');
      return;
    }

    final message = jsonEncode({
      'type': 'roster',
      'players': roster,
      'startingScore': startingScore ?? 501,
      'checkout': checkout ?? 'Double',
      'timestamp': DateTime.now().toIso8601String(),
    });

    _socket!.add(message);
    print('[WebSocketPiClient] ✓ Roster gesendet: ${roster.length} Spieler (Starting Score: ${startingScore ?? 501}, Checkout: ${checkout ?? 'Double'})');
  }

  @override
  Future<void> sendActive(String playerId) async {
    if (_socket == null) return;

    final message = jsonEncode({
      'type': 'set_active',
      'playerId': playerId,
      'timestamp': DateTime.now().toIso8601String(),
    });

    _socket!.add(message);
    print('[WebSocketPiClient] 👤 Aktiviere Spieler: $playerId');
  }

  @override
  Future<void> sendCorrection(String playerId, String value) async {
    if (_socket == null) return;

    final message = jsonEncode({
      'type': 'correction',
      'playerId': playerId,
      'value': value,
      'timestamp': DateTime.now().toIso8601String(),
    });

    _socket!.add(message);
    print('[WebSocketPiClient] ✏️  Korrektur für $playerId: $value');
  }

  @override
  Future<void> sendScore(int score) async {
    if (_socket == null) return;

    final message = jsonEncode({
      'type': 'manual_score',
      'score': score,
      'timestamp': DateTime.now().toIso8601String(),
    });

    _socket!.add(message);
    print('[WebSocketPiClient] ℹ️  Manueller Score: $score');
  }

  @override
  Future<void> sendUndo() async {
    if (_socket == null) return;

    final message = jsonEncode({
      'type': 'undo',
      'timestamp': DateTime.now().toIso8601String(),
    });

    _socket!.add(message);
    print('[WebSocketPiClient] ↩️  Undo gesendet');
  }

  @override
  Future<void> sendNextPlayer() async {
    if (_socket == null) return;

    final message = jsonEncode({
      'type': 'next_player',
      'timestamp': DateTime.now().toIso8601String(),
    });

    _socket!.add(message);
    print('[WebSocketPiClient] 🔘 Next Player gesendet (Taster gedrückt)');
  }

  @override
  Future<void> dispose() async {
    _reconnectTimer?.cancel();
    _pingTimer?.cancel();
    await _socket?.close();
    _socket = null;
    onConnectionStatusChange?.call(false);
    print('[WebSocketPiClient] ✓ Verbindung getrennt');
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
        case 'game_complete':
          print('[WebSocketPiClient] 🎮 Spiel beendet');
          break;
        case 'error':
          print('[WebSocketPiClient] ✗ Fehler vom Pi: ${json['message']}');
          break;
        case 'pong':
          // Ping-Response vom Server
          break;
        default:
          print('[WebSocketPiClient] ⚠️  Unbekannter Nachrichtentyp: $type');
      }
    } catch (e) {
      print('[WebSocketPiClient] ✗ Fehler beim Parsen: $e');
    }
  }

  void _handlePlayerUpdate(Map<String, dynamic> json) {
    try {
      final playerId = json['playerId'] as String;
      final score = json['score'] as int;
      final sum = json['sum'] as int;
      final darts = json['darts'] as int;
      final active = json['active'] as bool? ?? false;
      
      final lastThreeRaw = json['lastThree'] as List<dynamic>?;
      final lastThree = lastThreeRaw?.map((e) => e.toString()).toList() ?? 
                       const ['—', '—', '—'];

      final stats = PlayerStats(
        score: score,
        sum: sum,
        darts: darts,
        lastThree: lastThree,
        active: active,
      );

      onPlayerUpdate?.call(playerId, stats);
      print('[WebSocketPiClient] 🎯 Update: Player $playerId → Score: $score, Darts: $darts');
    } catch (e) {
      print('[WebSocketPiClient] ✗ Fehler beim Verarbeiten des Updates: $e');
    }
  }

  void _handleError(dynamic error) {
    print('[WebSocketPiClient] ✗ WebSocket-Fehler: $error');
    onConnectionStatusChange?.call(false);
    _attemptReconnect();
  }

  void _handleDisconnect() {
    print('[WebSocketPiClient] 🔌 Verbindung getrennt');
    _socket = null;
    onConnectionStatusChange?.call(false);
    _attemptReconnect();
  }

  // -------------------- Reconnect Logic --------------------

  void _attemptReconnect() {
    if (_reconnectAttempts >= _maxReconnectAttempts) {
      print('[WebSocketPiClient] ✗ Max. Reconnect-Versuche erreicht');
      return;
    }

    _reconnectTimer?.cancel();
    _reconnectAttempts++;
    
    final delay = Duration(seconds: _reconnectAttempts * 2);
    print('[WebSocketPiClient] 🔄 Reconnect in ${delay.inSeconds}s (Versuch $_reconnectAttempts/$_maxReconnectAttempts)');
    
    _reconnectTimer = Timer(delay, () {
      connect();
    });
  }

  // -------------------- Ping/Pong --------------------

  void _startPingTimer() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      if (_socket == null) {
        timer.cancel();
        return;
      }
      
      try {
        final ping = jsonEncode({
          'type': 'ping',
          'timestamp': DateTime.now().toIso8601String(),
        });
        _socket!.add(ping);
      } catch (e) {
        print('[WebSocketPiClient] ✗ Ping fehlgeschlagen: $e');
      }
    });
  }
}
