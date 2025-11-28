import 'package:flutter/material.dart';
import 'game_screen.dart' show GameSettings;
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
    final GameSettings? settings = args['settings'] as GameSettings?;

    // Sortiert nach Durchschnitt absteigend
    final sorted = List<Map<String, dynamic>>.from(
      results.cast<Map<String, dynamic>>(),
    )..sort(
          (a, b) =>
          ((b['avg'] ?? 0.0) as num).compareTo((a['avg'] ?? 0.0) as num),
    );

    return Scaffold(
      backgroundColor: Brand.bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        toolbarHeight: 80,
        centerTitle: true,
        title: Image.asset(
          'assets/images/logo.png',
          height: 80,
          fit: BoxFit.contain,
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Text(
              "Game Over",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Brand.textDark,
                fontWeight: FontWeight.w900,
                fontSize: 32,
              ),
            ),
            const SizedBox(height: 24),

            // Einstellungen (Mode Card)
            if (settings != null) ...[
              _ModeCard(settings: settings),
              const SizedBox(height: 20),
            ],

            // Rangliste
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: Brand.cardBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Brand.border, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(24),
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
                  separatorBuilder: (context, index) => Divider(
                    color: Brand.textLight.withOpacity(0.3),
                    height: 32,
                    thickness: 1,
                  ),
                  itemBuilder: (context, i) => _ResultRow(
                    rank: i + 1,
                    name: (sorted[i]['name'] as String?) ?? '-',
                    average: ((sorted[i]['avg'] ?? 0.0) as num).toDouble(),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 24),

            // Buttons: Menü & Neues Spiel
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.of(context)
                        .pushNamedAndRemoveUntil('/menu', (r) => false),
                    icon: const Icon(Icons.home, size: 22),
                    label: const Text(
                      "Menü",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                      backgroundColor: Brand.fill,
                      foregroundColor: Brand.textDark,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: const BorderSide(color: Brand.border, width: 2),
                      ),
                      elevation: 0,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.of(context)
                        .pushNamedAndRemoveUntil('/', (r) => false),
                    icon: const Icon(Icons.restart_alt, size: 22),
                    label: const Text(
                      "Neues Spiel",
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                      backgroundColor: Brand.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 2,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------
// ModeCard
// ---------------------------
class _ModeCard extends StatelessWidget {
  final GameSettings settings;
  const _ModeCard({required this.settings});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Brand.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Brand.border, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          _Chip(text: 'Punktzahl: ${settings.points}'),
          _Chip(text: 'Checkout: ${settings.checkout}'),
          _Chip(text: 'Legs/Satz: ${settings.legsPerSet}'),
          _Chip(text: 'Sätze (Best-of): ${settings.bestOfSets}'),
        ],
      ),
    );
  }
}

// ---------------------------
// Tabellarische Zeile
// ---------------------------
class _ResultRow extends StatelessWidget {
  final int rank;
  final String name;
  final double average;

  const _ResultRow({
    required this.rank,
    required this.name,
    required this.average,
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
        return Brand.fill; // Grau
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        // Rang (mit Medaille)
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: _medalColor(rank),
            shape: BoxShape.circle,
            border: Border.all(
              color: Brand.border,
              width: 2,
            ),
          ),
          child: Center(
            child: Text(
              '$rank',
              style: const TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.w900,
                fontSize: 20,
              ),
            ),
          ),
        ),
        const SizedBox(width: 20),

        // Name
        Expanded(
          child: Text(
            name,
            style: TextStyle(
              color: Brand.textDark,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),

        // Average
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: Brand.primary.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Brand.primary, width: 2),
          ),
          child: Text(
            'Ø ${average.toStringAsFixed(1)}',
            style: TextStyle(
              color: Brand.primary,
              fontWeight: FontWeight.w900,
              fontSize: 20,
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------
// Chip-Style
// ---------------------------
class _Chip extends StatelessWidget {
  final String text;
  const _Chip({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Brand.fill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Brand.border, width: 2),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: Brand.textDark,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}