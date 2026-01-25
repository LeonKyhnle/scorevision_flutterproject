import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/settings_service.dart';

/// Zentrales App-Menü als BottomSheet
/// Verwendung: AppMenu.show(context, currentRoute: '/players');
class AppMenu {
  static void show(BuildContext context, {
    String? currentRoute,
    VoidCallback? onNavigateAway,  // Callback vor Navigation (z.B. für Spiel-Warnung im Game)
  }) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _AppMenuSheet(
        currentRoute: currentRoute,
        onNavigateAway: onNavigateAway,
      ),
    );
  }
}

class _AppMenuSheet extends StatefulWidget {
  final String? currentRoute;
  final VoidCallback? onNavigateAway;

  const _AppMenuSheet({
    this.currentRoute,
    this.onNavigateAway,
  });

  @override
  State<_AppMenuSheet> createState() => _AppMenuSheetState();
}

class _AppMenuSheetState extends State<_AppMenuSheet> {
  bool _showSettings = false;

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<SettingsService>(context);
    final isGerman = settings.language == 'de';

    final cardBg = Theme.of(context).colorScheme.surface;
    final textColor = Theme.of(context).colorScheme.onSurface;
    final primary = Theme.of(context).colorScheme.primary;
    final secondary = Theme.of(context).colorScheme.secondary;

    // Farben für die Icons
    const homeColor = Color(0xFF6366F1);      // Primary/Indigo
    const gameColor = Color(0xFF10B981);      // Secondary/Green
    const newGameColor = Color(0xFFF59E0B);   // Accent/Orange
    const statsColor = Color(0xFFEC4899);     // Pink
    const settingsColor = Color(0xFF6B7280);  // Gray
    const helpColor = Color(0xFF8B5CF6);      // Purple

    final isStartScreen = widget.currentRoute == '/start' || widget.currentRoute == '/';
    final isPlayersScreen = widget.currentRoute == '/players';
    final isGameScreen = widget.currentRoute == '/game';
    final isStatsScreen = widget.currentRoute == '/stats';

    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.15),
            blurRadius: 20,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ===== HANDLE =====
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: textColor.withOpacity(0.2),
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // ===== HEADER =====
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: primary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.menu_rounded, color: primary, size: 24),
                ),
                const SizedBox(width: 14),
                Text(
                  isGerman ? 'Menü' : 'Menu',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: textColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.close, color: textColor.withOpacity(0.6), size: 20),
                  ),
                ),
              ],
            ),
          ),

          // ===== NAVIGATION ITEMS =====
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                // Start
                _MenuItem(
                  icon: Icons.home_rounded,
                  color: homeColor,
                  title: 'Start',
                  subtitle: isGerman ? 'Zur Startseite' : 'Go to home',
                  isActive: isStartScreen,
                  onTap: () => _navigate(context, '/start'),
                ),

                // Aktuelles Spiel (nur wenn im Spiel)
                if (isGameScreen)
                  _MenuItem(
                    icon: Icons.sports_esports_rounded,
                    color: gameColor,
                    title: isGerman ? 'Aktuelles Spiel' : 'Current Game',
                    subtitle: isGerman ? 'Aktueller Bildschirm' : 'Current screen',
                    isActive: true,
                    onTap: () => Navigator.pop(context),
                  ),

                // Neues Spiel
                _MenuItem(
                  icon: Icons.play_arrow_rounded,
                  color: newGameColor,
                  title: isGerman ? 'Neues Spiel' : 'New Game',
                  subtitle: isGameScreen
                      ? (isGerman ? 'Neues Spiel starten' : 'Start new game')
                      : (isGerman ? 'Spiel konfigurieren' : 'Configure game'),
                  isActive: isPlayersScreen,
                  onTap: () => _navigate(context, '/players'),
                ),

                // Statistiken
                _MenuItem(
                  icon: Icons.insights_rounded,
                  color: statsColor,
                  title: isGerman ? 'Statistiken' : 'Statistics',
                  subtitle: isGerman ? 'Spielverlauf ansehen' : 'View game history',
                  isActive: isStatsScreen,
                  onTap: () => _navigate(context, '/stats'),
                ),

                // Einstellungen (nur im Start Screen)
                if (isStartScreen)
                  _ExpandableMenuItem(
                    icon: Icons.settings_rounded,
                    color: settingsColor,
                    title: isGerman ? 'Einstellungen' : 'Settings',
                    subtitle: isGerman ? 'Design, Licht & Sprache' : 'Design, Light & Language',
                    isExpanded: _showSettings,
                    onTap: () => setState(() => _showSettings = !_showSettings),
                    child: _SettingsPanel(settings: settings),
                  ),

                // Hilfe - je nach Screen unterschiedlich
                if (isPlayersScreen)
                  _MenuItem(
                    icon: Icons.help_outline_rounded,
                    color: helpColor,
                    title: isGerman ? 'Hilfe' : 'Help',
                    subtitle: isGerman ? 'Spielkonfiguration erklärt' : 'Game setup explained',
                    isActive: false,
                    onTap: () {
                      Navigator.pop(context);
                      _showGameModesHelp(context, isGerman);
                    },
                  ),

                if (isGameScreen)
                  _MenuItem(
                    icon: Icons.help_outline_rounded,
                    color: helpColor,
                    title: isGerman ? 'Hilfe' : 'Help',
                    subtitle: isGerman ? 'Spielanleitung' : 'Game instructions',
                    isActive: false,
                    onTap: () {
                      Navigator.pop(context);
                      _showGameHelp(context, isGerman);
                    },
                  ),

                if (isStatsScreen)
                  _MenuItem(
                    icon: Icons.help_outline_rounded,
                    color: helpColor,
                    title: isGerman ? 'Hilfe' : 'Help',
                    subtitle: isGerman ? 'Statistiken erklärt' : 'Statistics explained',
                    isActive: false,
                    onTap: () {
                      Navigator.pop(context);
                      _showStatsHelp(context, isGerman);
                    },
                  ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // ===== FOOTER =====
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Text(
              '© ScoreVision – v1.0',
              style: TextStyle(
                color: textColor.withOpacity(0.4),
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _navigate(BuildContext context, String route) {
    Navigator.pop(context);

    // Wenn wir im Spiel sind und navigieren wollen, erst Warnung zeigen
    if (widget.currentRoute == '/game' && route != '/game' && widget.onNavigateAway != null) {
      widget.onNavigateAway!();
      return;
    }

    // Nicht zur gleichen Route navigieren
    if (widget.currentRoute == route) return;

    if (route == '/start') {
      Navigator.pushNamedAndRemoveUntil(context, '/start', (route) => false);
    } else {
      Navigator.pushNamed(context, route);
    }
  }

  // ===== HILFE DIALOGE =====

  void _showGameModesHelp(BuildContext context, bool isGerman) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Padding(
            padding: const EdgeInsets.all(0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: [
                      Icon(Icons.help_rounded, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          isGerman ? 'Spielkonfiguration' : 'Game Setup',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Content
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Spieler
                        _HelpSection(
                          title: isGerman ? 'Spieler einrichten' : 'Player Setup',
                          isGerman: isGerman,
                        ),
                        const SizedBox(height: 8),
                        _HelpItem(
                          icon: Icons.person_add_rounded,
                          title: isGerman ? 'Name eingeben' : 'Enter Name',
                          text: isGerman
                              ? 'Tippe auf das Namensfeld um einen Spielernamen einzugeben. Der Name wird in der Spielanzeige und Statistik verwendet.'
                              : 'Tap the name field to enter a player name. The name is used in the game display and statistics.',
                        ),
                        const SizedBox(height: 12),
                        _HelpItem(
                          icon: Icons.emoji_emotions_rounded,
                          title: isGerman ? 'Avatar auswählen' : 'Select Avatar',
                          text: isGerman
                              ? 'Tippe auf den Avatar-Kreis um ein Bild für den Spieler auszuwählen. Dies hilft bei der schnellen Identifikation während des Spiels.'
                              : 'Tap the avatar circle to select an image for the player. This helps with quick identification during the game.',
                        ),

                        const SizedBox(height: 20),

                        // Spielmodus
                        _HelpSection(
                          title: isGerman ? 'Spielmodus' : 'Game Mode',
                          isGerman: isGerman,
                        ),
                        const SizedBox(height: 8),
                        _HelpItem(
                          icon: Icons.flag_rounded,
                          title: '501 / 301',
                          text: isGerman
                              ? 'Wähle den Startpunktestand. 501 ist der Standard für Profis, 301 ist kürzer und gut für schnelle Spiele.'
                              : 'Choose the starting score. 501 is the standard for professionals, 301 is shorter and good for quick games.',
                        ),

                        const SizedBox(height: 20),

                        // Checkout-Modi
                        _HelpSection(
                          title: isGerman ? 'Checkout-Modus' : 'Checkout Mode',
                          isGerman: isGerman,
                        ),
                        const SizedBox(height: 8),
                        _HelpItem(
                          icon: Icons.looks_two_rounded,
                          title: 'Double Out',
                          text: isGerman
                              ? 'Das Spiel muss mit einem Treffer auf ein Double-Feld (äußerer schmaler Ring) beendet werden. Dies ist der Standard bei Turnieren.'
                              : 'The game must be finished by hitting a double field (outer narrow ring). This is the standard in tournaments.',
                        ),
                        const SizedBox(height: 12),
                        _HelpItem(
                          icon: Icons.star_rounded,
                          title: 'Master Out',
                          text: isGerman
                              ? 'Das Spiel kann mit einem Double ODER Triple beendet werden. Bietet mehr Checkout-Möglichkeiten als Double Out.'
                              : 'The game can be finished with a double OR triple. Offers more checkout options than Double Out.',
                        ),
                        const SizedBox(height: 12),
                        _HelpItem(
                          icon: Icons.radio_button_unchecked_rounded,
                          title: 'Straight Out',
                          text: isGerman
                              ? 'Das Spiel kann mit jedem Feld beendet werden. Ideal für Anfänger oder lockere Runden.'
                              : 'The game can be finished with any field. Ideal for beginners or casual rounds.',
                        ),

                        const SizedBox(height: 20),

                        // Legs & Sets
                        _HelpSection(
                          title: isGerman ? 'Legs & Sets' : 'Legs & Sets',
                          isGerman: isGerman,
                        ),
                        const SizedBox(height: 8),
                        _HelpItem(
                          icon: Icons.looks_one_rounded,
                          title: 'Leg',
                          text: isGerman
                              ? 'Ein Leg ist ein einzelnes Spiel von z.B. 501 auf 0. Wer zuerst 0 erreicht, gewinnt das Leg.'
                              : 'A leg is a single game from e.g. 501 to 0. Whoever reaches 0 first wins the leg.',
                        ),
                        const SizedBox(height: 12),
                        _HelpItem(
                          icon: Icons.emoji_events_rounded,
                          title: 'Best of 3 / 5 / 7',
                          text: isGerman
                              ? 'Bestimmt wie viele Legs gespielt werden. "Best of 3" bedeutet: Wer zuerst 2 Legs gewinnt, gewinnt das Match. "Best of 5" = 3 Legs zum Sieg, usw.'
                              : 'Determines how many legs are played. "Best of 3" means: Whoever wins 2 legs first wins the match. "Best of 5" = 3 legs to win, etc.',
                        ),
                        const SizedBox(height: 12),
                        _HelpItem(
                          icon: Icons.layers_rounded,
                          title: 'Sets',
                          text: isGerman
                              ? 'Ein Set besteht aus mehreren Legs. Bei Profi-Turnieren wird oft "Best of 5 Sets" gespielt, wobei jedes Set aus "Best of 5 Legs" besteht.'
                              : 'A set consists of multiple legs. Professional tournaments often play "Best of 5 Sets", where each set consists of "Best of 5 Legs".',
                        ),
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),

                // Footer
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(isGerman ? 'Verstanden' : 'Got it'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showGameHelp(BuildContext context, bool isGerman) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Padding(
            padding: const EdgeInsets.all(0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: [
                      Icon(Icons.help_rounded, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(width: 12),
                      Text(
                        isGerman ? 'Spielhilfe' : 'Game Help',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),

                // Content
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Grundlagen
                        _HelpSection(
                          title: isGerman ? 'Grundlagen' : 'Basics',
                          isGerman: isGerman,
                        ),
                        const SizedBox(height: 8),
                        _HelpItem(
                          icon: Icons.visibility_rounded,
                          title: isGerman ? 'Aktiver Spieler' : 'Active Player',
                          text: isGerman
                              ? 'Der aktive Spieler wird mit einem grünen Rahmen hervorgehoben. Dieser Spieler ist gerade am Wurf.'
                              : 'The active player is highlighted with a green border. This player is currently throwing.',
                        ),
                        const SizedBox(height: 12),
                        _HelpItem(
                          icon: Icons.sports_rounded,
                          title: isGerman ? 'Aufnahme (3 Darts)' : 'Visit (3 Darts)',
                          text: isGerman
                              ? 'Jeder Spieler wirft pro Runde 3 Darts. Die Punkte werden automatisch von deinem Punktestand abgezogen.'
                              : 'Each player throws 3 darts per round. Points are automatically subtracted from your score.',
                        ),

                        const SizedBox(height: 20),

                        // Punkteeingabe
                        _HelpSection(
                          title: isGerman ? 'Punkteeingabe' : 'Score Entry',
                          isGerman: isGerman,
                        ),
                        const SizedBox(height: 8),
                        _HelpItem(
                          icon: Icons.touch_app_rounded,
                          title: isGerman ? 'Automatische Erkennung' : 'Auto Detection',
                          text: isGerman
                              ? 'ScoreVision erkennt deine Würfe automatisch per Kamera. Du musst nichts manuell eingeben.'
                              : 'ScoreVision automatically detects your throws via camera. You don\'t need to enter anything manually.',
                        ),
                        const SizedBox(height: 12),
                        _HelpItem(
                          icon: Icons.edit_rounded,
                          title: isGerman ? 'Wurf korrigieren' : 'Correct Throw',
                          text: isGerman
                              ? 'Tippe auf einen erkannten Wurf um ihn zu korrigieren, falls die Erkennung nicht stimmt.'
                              : 'Tap on a detected throw to correct it if the detection is wrong.',
                        ),

                        const SizedBox(height: 20),

                        // Spielverlauf
                        _HelpSection(
                          title: isGerman ? 'Spielverlauf' : 'Game Progress',
                          isGerman: isGerman,
                        ),
                        const SizedBox(height: 8),
                        _HelpItem(
                          icon: Icons.format_list_numbered_rounded,
                          title: isGerman ? 'Leg-Anzeige' : 'Leg Display',
                          text: isGerman
                              ? 'Oben siehst du den aktuellen Leg-Stand (z.B. "Leg 1 von 3"). Bei "Best of 3" gewinnt wer zuerst 2 Legs hat.'
                              : 'At the top you see the current leg status (e.g. "Leg 1 of 3"). In "Best of 3" whoever has 2 legs first wins.',
                        ),
                        const SizedBox(height: 12),
                        _HelpItem(
                          icon: Icons.cancel_rounded,
                          title: 'Bust / Überworfen',
                          text: isGerman
                              ? 'Wenn du mehr Punkte wirfst als du hast, oder bei Double Out nicht mit einem Double endest, ist die Aufnahme ungültig (Bust). Dein Punktestand wird zurückgesetzt.'
                              : 'If you throw more points than you have, or don\'t finish with a double in Double Out, the visit is invalid (Bust). Your score is reset.',
                        ),

                        const SizedBox(height: 20),

                        // Checkout
                        _HelpSection(
                          title: isGerman ? 'Gewinner' : 'Winner',
                          isGerman: isGerman,
                        ),
                        const SizedBox(height: 8),
                        _HelpItem(
                          icon: Icons.emoji_events_rounded,
                          title: isGerman ? 'Leg/Match gewonnen' : 'Leg/Match Won',
                          text: isGerman
                              ? 'Wenn du exakt 0 erreichst (mit korrektem Checkout), gewinnst du das Leg. Wer genug Legs gewinnt, gewinnt das Match.'
                              : 'When you reach exactly 0 (with correct checkout), you win the leg. Whoever wins enough legs wins the match.',
                        ),
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),

                // Footer
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(isGerman ? 'Verstanden' : 'Got it'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showStatsHelp(BuildContext context, bool isGerman) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Padding(
            padding: const EdgeInsets.all(0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: [
                      Icon(Icons.help_rounded, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(width: 12),
                      Text(
                        isGerman ? 'Statistiken' : 'Statistics',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),

                // Content
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Durchschnitte
                        _HelpSection(
                          title: isGerman ? 'Durchschnittswerte' : 'Averages',
                          isGerman: isGerman,
                        ),
                        const SizedBox(height: 8),
                        _HelpItem(
                          icon: Icons.calculate_rounded,
                          title: isGerman ? '3-Dart-Average' : '3-Dart Average',
                          text: isGerman
                              ? 'Durchschnittliche Punkte pro Aufnahme (3 Darts). Ein guter Hobbyspieler liegt bei 40-50, Profis bei 90-100+.'
                              : 'Average points per visit (3 darts). A good casual player averages 40-50, professionals 90-100+.',
                        ),
                        const SizedBox(height: 12),
                        _HelpItem(
                          icon: Icons.trending_up_rounded,
                          title: isGerman ? 'First 9 Average' : 'First 9 Average',
                          text: isGerman
                              ? 'Durchschnitt der ersten 9 Darts (3 Aufnahmen). Zeigt wie stark ein Spieler ins Leg startet.'
                              : 'Average of the first 9 darts (3 visits). Shows how strongly a player starts a leg.',
                        ),

                        const SizedBox(height: 20),

                        // Checkout
                        _HelpSection(
                          title: isGerman ? 'Checkout-Statistiken' : 'Checkout Stats',
                          isGerman: isGerman,
                        ),
                        const SizedBox(height: 8),
                        _HelpItem(
                          icon: Icons.percent_rounded,
                          title: isGerman ? 'Checkout-Quote' : 'Checkout Rate',
                          text: isGerman
                              ? 'Prozentsatz erfolgreicher Checkouts. Zeigt wie oft du triffst, wenn du die Chance zum Auschecken hast.'
                              : 'Percentage of successful checkouts. Shows how often you hit when you have a chance to check out.',
                        ),
                        const SizedBox(height: 12),
                        _HelpItem(
                          icon: Icons.stars_rounded,
                          title: isGerman ? 'Highest Checkout' : 'Highest Checkout',
                          text: isGerman
                              ? 'Der höchste Checkout den du geschafft hast. Maximum ist 170 (T20-T20-Bull).'
                              : 'The highest checkout you\'ve achieved. Maximum is 170 (T20-T20-Bull).',
                        ),

                        const SizedBox(height: 20),

                        // Spielstatistiken
                        _HelpSection(
                          title: isGerman ? 'Spielstatistiken' : 'Game Statistics',
                          isGerman: isGerman,
                        ),
                        const SizedBox(height: 8),
                        _HelpItem(
                          icon: Icons.emoji_events_rounded,
                          title: isGerman ? 'Siege / Niederlagen' : 'Wins / Losses',
                          text: isGerman
                              ? 'Anzahl gewonnener und verlorener Matches. Bei "Best of 3" zählt das gesamte Match, nicht einzelne Legs.'
                              : 'Number of matches won and lost. In "Best of 3" the entire match counts, not individual legs.',
                        ),
                        const SizedBox(height: 12),
                        _HelpItem(
                          icon: Icons.format_list_numbered_rounded,
                          title: isGerman ? 'Legs gewonnen' : 'Legs Won',
                          text: isGerman
                              ? 'Gesamtzahl aller gewonnenen Legs über alle Matches hinweg.'
                              : 'Total number of legs won across all matches.',
                        ),
                        const SizedBox(height: 12),
                        _HelpItem(
                          icon: Icons.star_rounded,
                          title: isGerman ? 'High Score' : 'High Score',
                          text: isGerman
                              ? 'Höchste Punktzahl in einer einzelnen Aufnahme. Maximum ist 180 (3x Triple 20).'
                              : 'Highest score in a single visit. Maximum is 180 (3x Triple 20).',
                        ),

                        const SizedBox(height: 20),

                        // Spezielle Würfe
                        _HelpSection(
                          title: isGerman ? 'Besondere Würfe' : 'Special Throws',
                          isGerman: isGerman,
                        ),
                        const SizedBox(height: 8),
                        _HelpItem(
                          icon: Icons.military_tech_rounded,
                          title: '180er',
                          text: isGerman
                              ? 'Anzahl der perfekten Aufnahmen (3x Triple 20 = 180 Punkte). Das Maximum pro Aufnahme.'
                              : 'Number of perfect visits (3x Triple 20 = 180 points). The maximum per visit.',
                        ),
                        const SizedBox(height: 12),
                        _HelpItem(
                          icon: Icons.add_circle_rounded,
                          title: '100+ / 140+',
                          text: isGerman
                              ? 'Anzahl der Aufnahmen mit 100+ bzw. 140+ Punkten. Zeigt Konstanz auf hohem Niveau.'
                              : 'Number of visits with 100+ or 140+ points. Shows consistency at a high level.',
                        ),
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),

                // Footer
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(isGerman ? 'Verstanden' : 'Got it'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============ HELP SECTION HEADER ============
class _HelpSection extends StatelessWidget {
  final String title;
  final bool isGerman;

  const _HelpSection({
    required this.title,
    required this.isGerman,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: primary.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: primary,
          fontSize: 14,
        ),
      ),
    );
  }
}

// ============ MENU ITEM ============
class _MenuItem extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool isActive;
  final VoidCallback onTap;

  const _MenuItem({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = Theme.of(context).colorScheme.onSurface;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: isActive ? color.withOpacity(0.1) : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
              border: isActive
                  ? Border.all(color: color.withOpacity(0.3), width: 1.5)
                  : null,
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: color.withOpacity(isActive ? 0.2 : 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: color, size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
                          color: isActive ? color : textColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 13,
                          color: textColor.withOpacity(0.5),
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: isActive ? color : textColor.withOpacity(0.3),
                  size: 24,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============ EXPANDABLE MENU ITEM ============
class _ExpandableMenuItem extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool isExpanded;
  final VoidCallback onTap;
  final Widget child;

  const _ExpandableMenuItem({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.isExpanded,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = Theme.of(context).colorScheme.onSurface;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: isExpanded ? color.withOpacity(0.05) : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: color.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(icon, color: color, size: 24),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: textColor,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: TextStyle(
                              fontSize: 13,
                              color: textColor.withOpacity(0.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                    AnimatedRotation(
                      turns: isExpanded ? 0.25 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        color: textColor.withOpacity(0.3),
                        size: 24,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox.shrink(),
            secondChild: Padding(
              padding: const EdgeInsets.only(left: 16, right: 16, top: 8),
              child: child,
            ),
            crossFadeState: isExpanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 200),
          ),
        ],
      ),
    );
  }
}

// ============ SETTINGS PANEL ============
class _SettingsPanel extends StatefulWidget {
  final SettingsService settings;

  const _SettingsPanel({required this.settings});

  @override
  State<_SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends State<_SettingsPanel> {
  bool _isLightOn = false;  // Später vom Backend/WebSocket synchronisieren

  @override
  Widget build(BuildContext context) {
    final textColor = Theme.of(context).colorScheme.onSurface;
    final primary = Theme.of(context).colorScheme.primary;
    final secondary = Theme.of(context).colorScheme.secondary;
    final isGerman = widget.settings.language == 'de';
    const lightColor = Color(0xFFFBBF24);  // Yellow/Amber für Licht

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: textColor.withOpacity(0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: textColor.withOpacity(0.08)),
      ),
      child: Column(
        children: [
          // Theme Toggle
          Row(
            children: [
              Icon(
                widget.settings.isDarkMode ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                color: primary,
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  isGerman ? 'Dunkelmodus' : 'Dark Mode',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: textColor,
                  ),
                ),
              ),
              Switch(
                value: widget.settings.isDarkMode,
                onChanged: (_) => widget.settings.toggleTheme(),
                activeColor: primary,
              ),
            ],
          ),

          Divider(color: textColor.withOpacity(0.08), height: 24),

          // Beleuchtung Toggle
          Row(
            children: [
              Icon(
                _isLightOn ? Icons.lightbulb_rounded : Icons.lightbulb_outline_rounded,
                color: lightColor,
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  isGerman ? 'Beleuchtung' : 'Lighting',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: textColor,
                  ),
                ),
              ),
              Switch(
                value: _isLightOn,
                onChanged: (value) {
                  setState(() => _isLightOn = value);
                  // TODO: WebSocket-Befehl senden
                  // websocket.send({'command': 'light', 'state': value});
                },
                activeColor: lightColor,
              ),
            ],
          ),

          Divider(color: textColor.withOpacity(0.08), height: 24),

          // Language Toggle
          Row(
            children: [
              Text(
                widget.settings.language == 'de' ? '🇩🇪' : '🇬🇧',
                style: const TextStyle(fontSize: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  isGerman ? 'Sprache' : 'Language',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: textColor,
                  ),
                ),
              ),
              _LanguageToggle(
                language: widget.settings.language,
                onToggle: () => widget.settings.toggleLanguage(),
                color: secondary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ============ LANGUAGE TOGGLE ============
class _LanguageToggle extends StatelessWidget {
  final String language;
  final VoidCallback onToggle;
  final Color color;

  const _LanguageToggle({
    required this.language,
    required this.onToggle,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onToggle,
      child: Container(
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _LanguageOption(label: 'DE', isSelected: language == 'de', color: color),
            _LanguageOption(label: 'EN', isSelected: language == 'en', color: color),
          ],
        ),
      ),
    );
  }
}

class _LanguageOption extends StatelessWidget {
  final String label;
  final bool isSelected;
  final Color color;

  const _LanguageOption({
    required this.label,
    required this.isSelected,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: isSelected ? color : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: isSelected ? Colors.white : color,
          fontWeight: FontWeight.bold,
          fontSize: 14,
        ),
      ),
    );
  }
}

// ============ HELP ITEM ============
class _HelpItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;

  const _HelpItem({
    required this.icon,
    required this.title,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final textColor = Theme.of(context).colorScheme.onSurface;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: primary, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                text,
                style: TextStyle(
                  fontSize: 13,
                  color: textColor.withOpacity(0.7),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}