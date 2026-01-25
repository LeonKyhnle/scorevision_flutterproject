/// Models für Spiel-Einstellungen und Spieler
/// Diese Datei wird von game_screen.dart und players_screen.dart verwendet

class GameSettings {
  final int points;
  final String checkout;
  final int bestOfSets;
  final int legsPerSet;

  GameSettings({
    required this.points,
    required this.checkout,
    required this.bestOfSets,
    required this.legsPerSet,
  });
}

class PlayerModel {
  final String id;
  final String name;
  final int? avatarIndex;  // ✅ Avatar-Index für die Anzeige im GameScreen

  PlayerModel({
    required this.id,
    required this.name,
    this.avatarIndex,
  });
}