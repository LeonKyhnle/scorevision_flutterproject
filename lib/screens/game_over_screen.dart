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
      appBar: Brand.appBarWithLogo(),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              "Game Over",
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 26,
              ),
            ),
            const SizedBox(height: 20),

            // Einstellungen (Mode Card)
            if (settings != null) ...[
              _ModeCard(settings: settings),
              const SizedBox(height: 20),
            ],

            // Rangliste
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: Brand.panelDecoration.copyWith(
                  border: Border.all(color: Colors.white24, width: 1),
                ),
                padding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: sorted.isEmpty
                    ? const Center(
                  child: Text(
                    'Keine Ergebnisse vorhanden',
                    style:
                    TextStyle(color: Colors.white70, fontSize: 18),
                  ),
                )
                    : LayoutBuilder(
                  builder: (context, constraints) {
                    final rows = sorted.length;
                    final rowHeight =
                    rows > 0 ? constraints.maxHeight / rows : 0.0;

                    return Column(
                      children: [
                        for (int i = 0; i < rows; i++) ...[
                          SizedBox(
                            height: rowHeight,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: _ResultRow(
                                rank: i + 1,
                                name:
                                (sorted[i]['name'] as String?) ?? '-',
                                average:
                                ((sorted[i]['avg'] ?? 0.0) as num)
                                    .toDouble(),
                              ),
                            ),
                          ),
                          if (i < rows - 1) const _IndentedDivider(),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ),

            const SizedBox(height: 20),

            // Buttons: Menü & Neues Spiel
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.of(context)
                        .pushNamedAndRemoveUntil('/menu', (r) => false),
                    icon: const Icon(Icons.home),
                    label: const Text("Menü"),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                      backgroundColor: Brand.fill,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.of(context)
                        .pushNamedAndRemoveUntil('/', (r) => false),
                    icon: const Icon(Icons.restart_alt),
                    label: const Text("Neues Spiel"),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                      backgroundColor: Brand.fill,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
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
      decoration: Brand.panelDecoration.copyWith(
        border: Border.all(color: Colors.white24, width: 1),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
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
// Divider mit Einrückung
// ---------------------------
class _IndentedDivider extends StatelessWidget {
  const _IndentedDivider({super.key});

  @override
  Widget build(BuildContext context) {
    // 40 (Avatar-Durchmesser) + 20 (Abstand) = 60
    return const Padding(
      padding: EdgeInsets.only(left: 60.0),
      child: Divider(
        color: Colors.white24,
        height: 1,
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
        return const Color(0xFF000000); // Schwarz
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        // Rang (mit Medaille)
        CircleAvatar(
          radius: 20,
          backgroundColor: _medalColor(rank),
          child: Text(
            '$rank',
            style: TextStyle(
              color: rank <= 3 ? Colors.black : Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 16,
            ),
          ),
        ),
        const SizedBox(width: 20),

        // Name
        Expanded(
          child: Text(
            name,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w600,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),

        // Average
        Text(
          'Ø ${average.toStringAsFixed(1)}',
          style: const TextStyle(
            color: Colors.white70,
            fontWeight: FontWeight.w700,
            fontSize: 18,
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Brand.fill,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Brand.border, width: 1),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.black,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
