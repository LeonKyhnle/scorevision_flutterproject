import '../models/player_stats.dart';
import 'pi_client_base.dart';

/// Stub für Flutter Web (verhindert dart:io im Web-Build)
/// Diese Datei wird nur im Web-Kontext verwendet und macht nichts
/// 
/// Für Flutter Web sollte der FakePiClient verwendet werden:
/// ```dart
/// final client = FakePiClient();  // Funktioniert auch im Web
/// ```
class WebSocketPiClient implements PiClientBase {
  final Uri? uri;
  
  WebSocketPiClient([this.uri]) {
    print('[WebSocketPiClient-Stub] ⚠️  Web-Build: Keine WebSocket-Verbindung verfügbar');
    print('[WebSocketPiClient-Stub] 💡 Tipp: Verwende FakePiClient() für Web-Tests');
  }

  @override
  PlayerUpdate? onPlayerUpdate;

  @override
  ConnectionStatusChange? onConnectionStatusChange;
  
  @override
  BustCallback? onBust;

  @override
  bool get isConnected => false;

  @override
  Future<void> connect() async {
    print('[WebSocketPiClient-Stub] ✗ connect() nicht verfügbar im Web-Build');
    onConnectionStatusChange?.call(false);
  }

  @override
  Future<void> sendRoster(List<Map<String, dynamic>> roster, {int? startingScore, String? checkout}) async {
    print('[WebSocketPiClient-Stub] ✗ sendRoster() nicht verfügbar im Web-Build');
  }

  @override
  Future<void> sendActive(String playerId) async {
    print('[WebSocketPiClient-Stub] ✗ sendActive() nicht verfügbar im Web-Build');
  }

  @override
  Future<void> sendCorrection(String playerId, String value) async {
    print('[WebSocketPiClient-Stub] ✗ sendCorrection() nicht verfügbar im Web-Build');
  }

  @override
  Future<void> sendScore(int score) async {
    print('[WebSocketPiClient-Stub] ✗ sendScore() nicht verfügbar im Web-Build');
  }

  @override
  Future<void> sendUndo() async {
    print('[WebSocketPiClient-Stub] ✗ sendUndo() nicht verfügbar im Web-Build');
  }

  @override
  Future<void> sendNextPlayer() async {
    print('[WebSocketPiClient-Stub] ✗ sendNextPlayer() nicht verfügbar im Web-Build');
  }

  @override
  Future<void> dispose() async {
    print('[WebSocketPiClient-Stub] ✓ dispose()');
  }
}
