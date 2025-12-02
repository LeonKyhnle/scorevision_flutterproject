import '../models/player_stats.dart';

typedef PlayerUpdate = void Function(String playerId, PlayerStats stats);
typedef ConnectionStatusChange = void Function(bool isConnected);
typedef BustCallback = void Function(String playerId);
typedef LegWonCallback = void Function(String playerId, int legsWon, int legsNeeded);
typedef SetWonCallback = void Function(String playerId, int setsWon, int setsNeeded);
typedef GameOverCallback = void Function(List<Map<String, dynamic>> results);

/// Basis-Interface für Pi-Clients (Fake & WebSocket)
abstract class PiClientBase {
  /// Callback wenn sich Spieler-Stats ändern
  PlayerUpdate? onPlayerUpdate;

  /// Callback wenn sich der Verbindungsstatus ändert
  ConnectionStatusChange? onConnectionStatusChange;

  /// Callback wenn ein Spieler einen Bust hat (überworfen)
  BustCallback? onBust;

  /// Callback wenn ein Spieler ein Leg gewinnt
  LegWonCallback? onLegWon;

  /// Callback wenn ein Spieler ein Set gewinnt
  SetWonCallback? onSetWon;

  /// Callback wenn das Spiel zu Ende ist
  GameOverCallback? onGameOver;

  /// Gibt an, ob der Client verbunden ist
  bool get isConnected;

  /// Verbindung zum Pi herstellen
  Future<void> connect();

  /// Spieler-Roster an den Pi senden (zu Beginn des Spiels)
  Future<void> sendRoster(
      List<Map<String, dynamic>> roster, {
        int? startingScore,
        String? checkout,
        int? bestOfSets,
        int? legsPerSet,
      });

  /// Spieler als aktiv markieren (für manuelle Steuerung)
  Future<void> sendActive(String playerId);

  /// Korrektur eines Wurfs senden
  Future<void> sendCorrection(String playerId, String value);

  /// Score manuell senden (optional, für Testing)
  Future<void> sendScore(int score);

  /// Letzten Wurf rückgängig machen
  Future<void> sendUndo();

  /// Taster gedrückt - wechsle zum nächsten Spieler (optional für Debug)
  Future<void> sendNextPlayer();

  /// Bestätige Leg-Gewinn (Dialog wurde geschlossen, Pi kann weitermachen)
  Future<void> sendLegConfirmed(String playerId);

  /// Bestätige Set-Gewinn (Dialog wurde geschlossen, Pi kann weitermachen)
  Future<void> sendSetConfirmed(String playerId);

  /// Verbindung trennen und aufräumen
  Future<void> dispose();
}