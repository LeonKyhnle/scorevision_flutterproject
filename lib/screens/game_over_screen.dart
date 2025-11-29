import 'package:flutter/material.dart';
import 'players_screen.dart' show Brand;

class GameOverScreen extends StatelessWidget {
  const GameOverScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final args =
        (ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?) ??
            {};
    final List<dynamic> results =
    (args['results'] as List<dynamic>? ?? <dynamic>[]);

    // Sortiert nach Durchschnitt absteigend
    final sorted = List<Map<String, dynamic>>.from(
      results.cast<Map<String, dynamic>>(),
    )..sort(
          (a, b) =>
          ((b['avg'] ?? 0.0) as num).compareTo((a['avg'] ?? 0.0) as num),
    );

    // Responsive Variablen für 14 Zoll Standard
    final screenHeight = MediaQuery.of(context).size.height;
    final isSmallScreen = screenHeight < 550;
    
    final bannerHeight = isSmallScreen ? 60.0 : 70.0;
    final bannerTextSize = isSmallScreen ? 18.0 : 22.0;
    final iconSize = isSmallScreen ? 22.0 : 28.0;
    final cardPadding = isSmallScreen ? 14.0 : 18.0;
    final nameSize = isSmallScreen ? 18.0 : 22.0;
    final avgSize = isSmallScreen ? 15.0 : 18.0;
    final rankSize = isSmallScreen ? 24.0 : 32.0;
    final buttonSize = isSmallScreen ? 14.0 : 16.0;

    return Scaffold(
      backgroundColor: Brand.bg,
      drawer: _buildNavigationDrawer(context, isSmallScreen),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        toolbarHeight: isSmallScreen ? 56 : 64,
        centerTitle: false,
        leading: Builder(
          builder: (context) => IconButton(
            icon: Icon(
              Icons.menu_rounded,
              color: Brand.textDark,
              size: isSmallScreen ? 22 : 26,
            ),
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
        title: Row(
          mainAxisAlignment: MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Image.asset(
              'assets/images/logo.png',
              height: isSmallScreen ? 60 : 80,
              fit: BoxFit.contain,
            ),
            const SizedBox(width: 10),
            Text(
              'ScoreVision',
              style: TextStyle(
                fontSize: isSmallScreen ? 20 : 26,
                fontWeight: FontWeight.w800,
                color: Brand.textDark,
                letterSpacing: -0.3,
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          // Lila Banner mit Pokal und "Spiel beendet" als Card
          Padding(
            padding: EdgeInsets.fromLTRB(
              isSmallScreen ? 14 : 18,
              isSmallScreen ? 8 : 12,
              isSmallScreen ? 14 : 18,
              isSmallScreen ? 8 : 12,
            ),
            child: Container(
              height: bannerHeight,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Brand.primary, Brand.secondary],
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.emoji_events,
                    color: Colors.white,
                    size: iconSize,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Spiel beendet',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: bannerTextSize,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.3,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Platzierungs-Cards
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isSmallScreen ? 14 : 18,
              ),
              child: sorted.isEmpty
                  ? Center(
                child: Text(
                  'Keine Ergebnisse vorhanden',
                  style: TextStyle(
                    color: Brand.textMedium,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              )
                  : ListView.separated(
                itemCount: sorted.length,
                separatorBuilder: (context, index) => SizedBox(
                  height: isSmallScreen ? 10 : 14,
                ),
                itemBuilder: (context, i) => _PlacementCard(
                  rank: i + 1,
                  name: (sorted[i]['name'] as String?) ?? '-',
                  average: ((sorted[i]['avg'] ?? 0.0) as num).toDouble(),
                  cardPadding: cardPadding,
                  nameSize: nameSize,
                  avgSize: avgSize,
                  rankSize: rankSize,
                  isSmallScreen: isSmallScreen,
                ),
              ),
            ),
          ),

          // Buttons: Menü & Neues Spiel (exakt wie PlayersScreen)
          Padding(
            padding: EdgeInsets.all(isSmallScreen ? 14 : 18),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: isSmallScreen ? 50 : 56,
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(context)
                          .pushNamed('/start'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Brand.cardBg,
                        foregroundColor: Brand.textDark,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
                        side: const BorderSide(color: Brand.textLight, width: 1.5),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.home, size: isSmallScreen ? 18 : 20),
                          const SizedBox(width: 8),
                          Text(
                            'Menü',
                            style: TextStyle(
                              fontSize: buttonSize,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: isSmallScreen ? 50 : 56,
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Brand.primary, Brand.primaryLight],
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: ElevatedButton(
                        onPressed: () => Navigator.of(context)
                            .pushNamedAndRemoveUntil('/', (r) => false),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: isSmallScreen ? 20 : 24,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Neues Spiel',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: buttonSize,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavigationDrawer(BuildContext context, bool isSmallScreen) {
    return Drawer(
      backgroundColor: Brand.cardBg,
      child: SafeArea(
        child: Column(
          children: [
            // Header mit Logo
            Container(
              padding: EdgeInsets.all(isSmallScreen ? 16 : 24),
              child: Column(
                children: [
                  Image.asset(
                    'assets/images/logo.png',
                    height: isSmallScreen ? 50 : 60,
                    fit: BoxFit.contain,
                  ),
                  SizedBox(height: isSmallScreen ? 8 : 12),
                  Text(
                    'ScoreVision',
                    style: TextStyle(
                      fontSize: isSmallScreen ? 18 : 20,
                      fontWeight: FontWeight.w800,
                      color: Brand.textDark,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Navigation Items
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Brand.primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.home_rounded,
                  color: Brand.primary,
                  size: isSmallScreen ? 20 : 22,
                ),
              ),
              title: Text(
                'Start',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: isSmallScreen ? 14 : 16,
                ),
              ),
              onTap: () {
                Navigator.pop(context);
                Navigator.pushNamed(context, '/start');
              },
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Brand.secondary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.play_arrow_rounded,
                  color: Brand.secondary,
                  size: isSmallScreen ? 20 : 22,
                ),
              ),
              title: Text(
                'Neues Spiel',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: isSmallScreen ? 14 : 16,
                ),
              ),
              onTap: () {
                Navigator.pop(context);
                Navigator.of(context).pushNamedAndRemoveUntil('/', (r) => false);
              },
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Brand.accent.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.insights_rounded,
                  color: Brand.accent,
                  size: isSmallScreen ? 20 : 22,
                ),
              ),
              title: Text(
                'Statistiken',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: isSmallScreen ? 14 : 16,
                ),
              ),
              onTap: () {
                Navigator.pop(context);
                Navigator.pushNamed(context, '/stats');
              },
            ),
            const Spacer(),

            // Footer
            Padding(
              padding: EdgeInsets.all(isSmallScreen ? 16 : 20),
              child: Text(
                '© ScoreVision – v1.0',
                style: TextStyle(
                  color: Brand.textLight,
                  fontSize: isSmallScreen ? 10 : 11,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------
// Platzierungs-Card
// ---------------------------
class _PlacementCard extends StatelessWidget {
  final int rank;
  final String name;
  final double average;
  final double cardPadding;
  final double nameSize;
  final double avgSize;
  final double rankSize;
  final bool isSmallScreen;

  const _PlacementCard({
    required this.rank,
    required this.name,
    required this.average,
    required this.cardPadding,
    required this.nameSize,
    required this.avgSize,
    required this.rankSize,
    required this.isSmallScreen,
  });

  Color _medalColor(int r) {
    switch (r) {
      case 1:
        return const Color(0xFFFFD700); // Gold
      case 2:
        return const Color(0xFFC0C0C0); // Silber
      case 3:
        return const Color(0xFFCD7F32); // Bronze
      default:
        return Brand.primary; // Lila
    }
  }

  String _placementText(int r) {
    switch (r) {
      case 1:
        return '1. Platz';
      case 2:
        return '2. Platz';
      case 3:
        return '3. Platz';
      default:
        return '$r. Platz';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(cardPadding),
      decoration: BoxDecoration(
        color: Brand.cardBg,
        borderRadius: BorderRadius.circular(isSmallScreen ? 14 : 18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          // Platzierungs-Badge
          Container(
            width: isSmallScreen ? 50 : 60,
            height: isSmallScreen ? 50 : 60,
            decoration: BoxDecoration(
              color: _medalColor(rank),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                '$rank',
                style: TextStyle(
                  color: rank <= 3 ? Colors.black : Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: rankSize,
                ),
              ),
            ),
          ),
          SizedBox(width: isSmallScreen ? 14 : 16),

          // Name und Platz
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _placementText(rank),
                  style: TextStyle(
                    color: Brand.textMedium,
                    fontSize: avgSize - 3,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  name,
                  style: TextStyle(
                    color: Brand.textDark,
                    fontSize: nameSize,
                    fontWeight: FontWeight.w800,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),

          // Average
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: isSmallScreen ? 12 : 14,
              vertical: isSmallScreen ? 8 : 10,
            ),
            decoration: BoxDecoration(
              color: Brand.primary.withOpacity(0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Brand.primary, width: 1.5),
            ),
            child: Column(
              children: [
                Text(
                  'Ø',
                  style: TextStyle(
                    color: Brand.primary,
                    fontSize: avgSize - 5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  average.toStringAsFixed(1),
                  style: TextStyle(
                    color: Brand.primary,
                    fontWeight: FontWeight.w900,
                    fontSize: avgSize,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
