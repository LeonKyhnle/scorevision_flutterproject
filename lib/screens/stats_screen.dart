import 'package:flutter/material.dart';
import 'package:scorevision_flutterproject/api/score_api.dart' as api;
import 'package:scorevision_flutterproject/screens/players_screen.dart' show Brand;

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  final _api = api.ScoreApi();
  bool _loading = true;

  List<api.PlayerEntry> _players = [];
  List<api.PlayerEntry> _shown = [];

  // Filter
  final _nameCtrl = TextEditingController();
  final _avgMinCtrl = TextEditingController();
  final _avgMaxCtrl = TextEditingController();
  DateTime? _from;
  DateTime? _to;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _avgMinCtrl.dispose();
    _avgMaxCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await _api.fetchPlayers(); // List<api.PlayerEntry>
      _players = data;
      _apply();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Fehler beim Laden: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _apply() {
    final q = _nameCtrl.text.trim().toLowerCase();
    final min = double.tryParse(_avgMinCtrl.text.trim());
    final max = double.tryParse(_avgMaxCtrl.text.trim());

    DateTime? parse(String s) => DateTime.tryParse(s);

    bool inRange(String iso) {
      final d = parse(iso);
      if (d == null) return true;
      if (_from != null && d.isBefore(DateTime(_from!.year, _from!.month, _from!.day))) {
        return false;
      }
      if (_to != null && d.isAfter(DateTime(_to!.year, _to!.month, _to!.day, 23, 59, 59))) {
        return false;
      }
      return true;
    }

    setState(() {
      _shown = _players.where((p) {
        final byName = q.isEmpty || p.name.toLowerCase().contains(q);
        final byMin = min == null || p.average >= min;
        final byMax = max == null || p.average <= max;
        final byDate = inRange(p.date);
        return byName && byMin && byMax && byDate;
      }).toList();
    });
  }

  Future<void> _pickFrom() async {
    final d = await showDatePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDate: _from ?? DateTime.now(),
    );
    if (d != null) {
      setState(() => _from = d);
      _apply();
    }
  }

  Future<void> _pickTo() async {
    final d = await showDatePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDate: _to ?? DateTime.now(),
    );
    if (d != null) {
      setState(() => _to = d);
      _apply();
    }
  }

  String _fmtDateDMY(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
  }

  String _fmt(DateTime? d) =>
      d == null ? '—' : '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  InputDecoration _inputDec(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: Colors.black54),
    filled: true,
    fillColor: Brand.fill,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Brand.border, width: 1),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Brand.border, width: 2),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: Brand.bg,
      appBar: Brand.appBarWithLogo(),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Container(
          width: double.infinity,
          padding: Brand.panelPad,
          decoration: Brand.panelDecoration,
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Statistiken',
                  style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 12),

              // 🔹 Filter-Panel (eine Zeile)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 400,
                        child: TextField(
                          controller: _nameCtrl,
                          onChanged: (_) => _apply(),
                          style: const TextStyle(fontSize: 13),
                          decoration: _inputDec('Name…'),
                        ),
                      ),
                      const SizedBox(width: 30),
                      SizedBox(
                        width: 120,
                        child: TextField(
                          controller: _avgMinCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => _apply(),
                          style: const TextStyle(fontSize: 13),
                          decoration: _inputDec('Avg ≥'),
                        ),
                      ),
                      const SizedBox(width: 30),
                      SizedBox(
                        width: 120,
                        child: TextField(
                          controller: _avgMaxCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => _apply(),
                          style: const TextStyle(fontSize: 13),
                          decoration: _inputDec('Avg ≤'),
                        ),
                      ),
                      const SizedBox(width: 24),
                      SizedBox(
                        width: 170,
                        child: _DateChip(
                          label: 'Von',
                          value: _fmt(_from),
                          onTap: _pickFrom,
                        ),
                      ),
                      const SizedBox(width: 24),
                      SizedBox(
                        width: 170,
                        child: _DateChip(
                          label: 'Bis',
                          value: _fmt(_to),
                          onTap: _pickTo,
                        ),
                      ),
                      const SizedBox(width: 30),
                      IconButton(
                        tooltip: 'Zurücksetzen',
                        padding: const EdgeInsets.all(4),
                        constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                        iconSize: 18,
                        onPressed: () {
                          _nameCtrl.clear();
                          _avgMinCtrl.clear();
                          _avgMaxCtrl.clear();
                          _from = null;
                          _to = null;
                          _apply();
                        },
                        icon: const Icon(Icons.delete_outline, color: Colors.white70),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 12),
              const Divider(color: Colors.white24),

              // Kopfzeile
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text('Name', style: TextStyle(color: Colors.white70, fontSize: 16)),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        'Average',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70, fontSize: 16),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        'Datum',
                        textAlign: TextAlign.right,
                        style: TextStyle(color: Colors.white70, fontSize: 16),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(color: Colors.white24),

              // Liste
              Expanded(
                child: _shown.isEmpty
                    ? const Center(
                  child: Text('Keine Daten gefunden', style: TextStyle(color: Colors.white70)),
                )
                    : ListView.separated(
                  itemCount: _shown.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    final p = _shown[i];
                    return Container(
                      decoration: BoxDecoration(
                        color: Colors.white10,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: Text(
                              p.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              p.average.toStringAsFixed(1),
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white, fontSize: 16),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: Text(
                              _fmtDateDMY(p.date),
                              textAlign: TextAlign.right,
                              style: const TextStyle(color: Colors.white70, fontSize: 15),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// 🔹 Kleiner Helfer für Datumsauswahl im Brand-Look
class _DateChip extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;
  const _DateChip({required this.label, required this.value, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: Brand.fill,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Brand.border, width: 1),
        ),
        child: Row(
          children: [
            Text(label, style: const TextStyle(color: Colors.black87)),
            const Spacer(),
            Text(value, style: const TextStyle(color: Colors.black54)),
            const SizedBox(width: 2),
            const Icon(Icons.calendar_today, size: 14, color: Colors.black54),
          ],
        ),
      ),
    );
  }
}
