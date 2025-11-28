import '../models/player_stats.dart';

typedef PlayerUpdate = void Function(String playerId, PlayerStats stats);
typedef ConnectionStatusChange = void Function(bool isConnected);
typedef BustCallback = void Function(String playerId); // NEU: Bust-Callback

/// Basis-Interface für Pi-Clients (Fake & WebSocket)
abstract class PiClientBase {
  /// Callback wenn sich Spieler-Stats ändern
  PlayerUpdate? onPlayerUpdate;
  
  /// Callback wenn sich der Verbindungsstatus ändert
  ConnectionStatusChange? onConnectionStatusChange;
  
  /// Callback wenn ein Spieler einen Bust hat (überworfen)
  BustCallback? onBust;
  
  /// Gibt an, ob der Client verbunden ist
  bool get isConnected;

  /// Verbindung zum Pi herstellen
  Future<void> connect();
  
  /// Spieler-Roster an den Pi senden (zu Beginn des Spiels)
  /// Optional mit startingScore (Standard: 501) und checkout (Standard: 'Double')
  Future<void> sendRoster(List<Map<String, dynamic>> roster, {int? startingScore, String? checkout});
  
  /// Spieler als aktiv markieren (für manuelle Steuerung)
  Future<void> sendActive(String playerId);
  
  /// Korrektur eines Wurfs senden
  Future<void> sendCorrection(String playerId, String value);
  
  /// Score manuell senden (optional, für Testing)
  Future<void> sendScore(int score);
  
  /// Letzten Wurf rückgängig machen
  Future<void> sendUndo();
  
  /// Taster gedrückt - wechsle zum nächsten Spieler
  /// Dies wird vom Raspberry Pi aufgerufen wenn der Hardware-Taster gedrückt wird
  Future<void> sendNextPlayer();
  
  /// Verbindung trennen und aufräumen
  Future<void> dispose();
}
