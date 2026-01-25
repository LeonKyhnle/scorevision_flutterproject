class AppTranslations {
  static final Map<String, Map<String, String>> _translations = {
    'de': {
      // Start Screen
      'app_title': 'ScoreVision',
      'start_game': 'Spiel starten',
      'statistics': 'Statistiken',
      'settings': 'Einstellungen',
      
      // Settings
      'theme': 'Design',
      'light_mode': 'Hell',
      'dark_mode': 'Dunkel',
      'language': 'Sprache',
      'german': 'Deutsch',
      'english': 'Englisch',
      
      // Game Settings
      'game_settings': 'Spieleinstellungen',
      'starting_score': 'Startpunkte',
      'checkout_mode': 'Checkout-Modus',
      'single_out': 'Single Out',
      'double_out': 'Double Out',
      'best_of_sets': 'Best-of Sets',
      'legs_per_set': 'Legs pro Set',
      
      // Player Setup
      'add_players': 'Spieler hinzufügen',
      'player_name': 'Spielername',
      'add_player': 'Spieler hinzufügen',
      'start': 'Starten',
      
      // Game Screen
      'current_game': 'Aktuelles Spiel',
      'score': 'Score',
      'checkout': 'Checkout',
      'sets': 'Sets',
      'legs_short': 'Legs',
      'average': 'Durchschnitt',
      'last_throws': 'Letzte Würfe',
      'active_player': 'Am Wurf',
      'game_running': 'Spiel läuft...',
      
      // Correction Dialog
      'correct_throw': 'Wurf korrigieren',
      'throw': 'Wurf',
      'current': 'Aktuell',
      'multiplier': 'Multiplikator',
      'number': 'Zahl',
      'cancel': 'Abbrechen',
      'confirm': 'Bestätigen',
      'miss': 'Miss',
      
      // Win Dialogs
      'leg_won': 'Leg gewonnen!',
      'set_won': 'Set gewonnen!',
      'game_over': 'Spiel beendet!',
      'bust': 'ÜBERWORFEN!',
      'turn_ended': 'Zug beendet',
      'next_leg': 'Nächstes Leg startet...',
      'next_set': 'Nächstes Set startet...',
      
      // Exit Dialog
      'exit_game': 'Spiel beenden?',
      'exit_warning': 'Möchtest du das laufende Spiel wirklich beenden? Alle Fortschritte gehen verloren.',
      'exit_confirm': 'Spiel beenden',
      
      // Help
      'help': 'Hilfe',
      'help_active': 'Aktiver Spieler',
      'help_active_text': 'Der aktive Spieler wird mit grünem Rahmen und "Am Wurf" Badge angezeigt.',
      'help_throws': 'Würfe',
      'help_throws_text': 'Die letzten 3 Würfe werden unten als farbige Badges angezeigt. Klicke auf einen Wurf um ihn zu korrigieren.',
      'help_switch': 'Spielerwechsel',
      'help_switch_text': 'Nach 3 Würfen drücke Taste M zum Wechseln.',
      'help_winner': 'Gewinner',
      'help_winner_text': 'Das Spiel endet automatisch wenn ein Spieler genau 0 Punkte erreicht.',
      
      // Menu
      'home': 'Start',
      'new_game': 'Neues Spiel',
    },
    
    'en': {
      // Start Screen
      'app_title': 'ScoreVision',
      'start_game': 'Start Game',
      'statistics': 'Statistics',
      'settings': 'Settings',
      
      // Settings
      'theme': 'Theme',
      'light_mode': 'Light',
      'dark_mode': 'Dark',
      'language': 'Language',
      'german': 'German',
      'english': 'English',
      
      // Game Settings
      'game_settings': 'Game Settings',
      'starting_score': 'Starting Score',
      'checkout_mode': 'Checkout Mode',
      'single_out': 'Single Out',
      'double_out': 'Double Out',
      'best_of_sets': 'Best-of Sets',
      'legs_per_set': 'Legs per Set',
      
      // Player Setup
      'add_players': 'Add Players',
      'player_name': 'Player Name',
      'add_player': 'Add Player',
      'start': 'Start',
      
      // Game Screen
      'current_game': 'Current Game',
      'score': 'Score',
      'checkout': 'Checkout',
      'sets': 'Sets',
      'legs_short': 'Legs',
      'average': 'Average',
      'last_throws': 'Last Throws',
      'active_player': 'Throwing',
      'game_running': 'Game running...',
      
      // Correction Dialog
      'correct_throw': 'Correct Throw',
      'throw': 'Throw',
      'current': 'Current',
      'multiplier': 'Multiplier',
      'number': 'Number',
      'cancel': 'Cancel',
      'confirm': 'Confirm',
      'miss': 'Miss',
      
      // Win Dialogs
      'leg_won': 'Leg Won!',
      'set_won': 'Set Won!',
      'game_over': 'Game Over!',
      'bust': 'BUST!',
      'turn_ended': 'Turn Ended',
      'next_leg': 'Next leg starting...',
      'next_set': 'Next set starting...',
      
      // Exit Dialog
      'exit_game': 'Exit Game?',
      'exit_warning': 'Do you really want to exit the running game? All progress will be lost.',
      'exit_confirm': 'Exit Game',
      
      // Help
      'help': 'Help',
      'help_active': 'Active Player',
      'help_active_text': 'The active player is shown with a green border and "Throwing" badge.',
      'help_throws': 'Throws',
      'help_throws_text': 'The last 3 throws are shown as colored badges. Click on a throw to correct it.',
      'help_switch': 'Player Switch',
      'help_switch_text': 'After 3 throws press M key to switch.',
      'help_winner': 'Winner',
      'help_winner_text': 'The game ends automatically when a player reaches exactly 0 points.',
      
      // Menu
      'home': 'Home',
      'new_game': 'New Game',
    },
  };

  static String get(String key, String language) {
    return _translations[language]?[key] ?? _translations['de']?[key] ?? key;
  }
}

// Extension für einfachen Zugriff
extension TranslationExtension on String {
  String tr(String language) {
    return AppTranslations.get(this, language);
  }
}
