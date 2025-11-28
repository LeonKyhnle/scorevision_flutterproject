import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/score_api.dart' show ScoreApi, todayISO;
import 'game_screen.dart' show GameSettings, PlayerModel;

/// ---------------------------
/// Modernes helles Design
/// ---------------------------
class Brand {
  static const bg = Color(0xFFF5F7FA);
  static const primary = Color(0xFF6366F1);
  static const primaryLight = Color(0xFF818CF8);
  static const secondary = Color(0xFF10B981);
  static const accent = Color(0xFFF59E0B);
  static const cardBg = Colors.white;
  static const textDark = Color(0xFF1F2937);
  static const textMedium = Color(0xFF6B7280);
  static const textLight = Color(0xFF9CA3AF);

  // Alte Konstanten für Rückwärtskompatibilität
  static const appBar = Color(0xFFCED5E4);
  static const fill = Color(0xFFE0E6ED);
  static const border = Colors.black;

  static const panelPad = EdgeInsets.all(16);
  static const panelRadius = BorderRadius.all(Radius.circular(16));
  static final panelDecoration = BoxDecoration(
    color: Colors.white70.withOpacity(0.10),
    borderRadius: panelRadius,
  );

  static PreferredSizeWidget appBarWithLogo() => AppBar(
    toolbarHeight: 100,
    backgroundColor: appBar,
    title: Padding(
      padding: const EdgeInsets.only(top: 12.0, bottom: 8.0),
      child: Image.asset(
        'assets/images/logo.png',
        height: 200,
        fit: BoxFit.contain,
      ),
    ),
  );
}

/// ---------------------------
/// PlayersScreen
/// ---------------------------
class PlayersScreen extends StatefulWidget {
  const PlayersScreen({super.key});
  @override
  State<PlayersScreen> createState() => _PlayersScreenState();
}

class _PlayersScreenState extends State<PlayersScreen> {
  static const int _maxPlayers = 4;

  final List<int> _pointOptions = const [301, 501, 701, 1001];
  int _points = 501;

  final List<String> _outOptions = const ['Single Out', 'Double Out', 'Master Out'];
  String _outRule = 'Double Out';

  final List<int> _setsOptions = const [1, 3, 5];
  int _bestOfSets = 1;

  final List<int> _legsPerSetOptions = const [3, 5, 7];
  int _bestOfLegsPerSet = 3;

  final List<TextEditingController> _ctrls = [];
  bool _loading = true;
  bool _showSavedBanner = false;

  final _api = ScoreApi();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList('players') ?? <String>[];
    final initial = (saved.isEmpty ? [''] : saved.take(_maxPlayers)).toList();
    for (final n in initial) {
      _ctrls.add(TextEditingController(text: n));
    }
    setState(() => _loading = false);
  }

  @override
  void dispose() {
    for (final c in _ctrls) {
      c.dispose();
    }
    super.dispose();
  }

  void _setCount(int n) {
    final int target = n.clamp(1, _maxPlayers);
    setState(() {
      while (_ctrls.length > target) {
        _ctrls.removeLast().dispose();
      }
      while (_ctrls.length < target) {
        _ctrls.add(TextEditingController(text: ''));
      }
    });
  }

  void _addPlayer() {
    if (_ctrls.length < _maxPlayers) _setCount(_ctrls.length + 1);
  }

  List<String> _normalizedNames() =>
      _ctrls.map((c) => c.text.trim().toLowerCase()).toList();

  bool get _hasDuplicates {
    final names = _normalizedNames().where((e) => e.isNotEmpty).toList();
    return names.length != names.toSet().length;
  }

  bool get _allFilled =>
      _ctrls.isNotEmpty && _ctrls.every((c) => c.text.trim().isNotEmpty);

  bool get _canStart => _allFilled && !_hasDuplicates;

  Future<void> _start() async {
    if (!_allFilled) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Bitte alle Spielernamen eingeben', textAlign: TextAlign.center),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.redAccent,
        duration: Duration(seconds: 2),
      ));
      return;
    }
    if (_hasDuplicates) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Namen dürfen nicht doppelt sein', textAlign: TextAlign.center),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.redAccent,
        duration: Duration(seconds: 2),
      ));
      return;
    }

    final names = _ctrls.map((c) => c.text.trim()).toList();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('players', names);

    if (mounted) setState(() => _showSavedBanner = true);
    await Future.delayed(const Duration(milliseconds: 300));
    if (mounted) setState(() => _showSavedBanner = false);

    final failures = <String>[];
    for (final n in names) {
      try {
        await _api.savePlayer(name: n, average: 0.0, date: todayISO());
      } catch (_) {
        failures.add(n);
      }
    }

    if (!mounted) return;

    if (failures.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Nicht gespeichert: ${failures.join(', ')}'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.orange,
        duration: const Duration(seconds: 3),
      ));
    }

    final settings = GameSettings(
      points: _points,
      checkout: _outRule,
      bestOfSets: _bestOfSets,
      legsPerSet: _bestOfLegsPerSet,
    );

    final players = names.take(_maxPlayers).toList().asMap().entries.map((e) {
      return PlayerModel(id: '${e.key + 1}', name: e.value);
    }).toList();

    Navigator.of(context).pushNamed(
      '/game',
      arguments: {
        'settings': settings,
        'players': players,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: Brand.bg,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: Brand.bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        toolbarHeight: 64,
        centerTitle: false,
        leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.menu_rounded, color: Brand.textDark, size: 26),
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
        title: Row(
          children: [
            Image.asset(
              'assets/images/logo.png',
              height: 80,
              fit: BoxFit.contain,
            ),
            const SizedBox(width: 10),
            Text(
              'ScoreVision',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: Brand.textDark,
                letterSpacing: -0.3,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.help_outline_rounded, color: Brand.textMedium, size: 24),
            onPressed: () => _showHelpDialog(context),
            tooltip: 'Hilfe',
          ),
          const SizedBox(width: 8),
        ],
      ),
      drawer: _buildNavigationDrawer(context),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 900;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1200),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Titel - kompakter
                    Text(
                      'Neues Spiel',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: Brand.textDark,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Konfiguriere dein Dart-Spiel',
                      style: TextStyle(
                        fontSize: 14,
                        color: Brand.textMedium,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Content
                    isWide
                        ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: _modeContent()),
                        const SizedBox(width: 20),
                        Expanded(child: _playersContent()),
                      ],
                    )
                        : Column(
                      children: [
                        _modeContent(),
                        const SizedBox(height: 20),
                        _playersContent(),
                      ],
                    ),

                    const SizedBox(height: 20),

                    // Success Banner
                    AnimatedOpacity(
                      opacity: _showSavedBanner ? 1 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: _showSavedBanner
                          ? Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: Brand.secondary,
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: Brand.secondary.withOpacity(0.3),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: const [
                            Icon(Icons.check_circle, color: Colors.white, size: 18),
                            SizedBox(width: 8),
                            Text(
                              'Einstellungen gespeichert!',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      )
                          : const SizedBox.shrink(),
                    ),

                    // Start Button - volle Breite
                    Container(
                      constraints: const BoxConstraints(maxWidth: 600),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          gradient: _canStart
                              ? const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Brand.primary, Brand.primaryLight],
                          )
                              : null,
                          color: _canStart ? null : Colors.grey.shade300,
                          boxShadow: _canStart
                              ? [
                            BoxShadow(
                              color: Brand.primary.withOpacity(0.35),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ]
                              : null,
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: _canStart ? _start : null,
                            borderRadius: BorderRadius.circular(14),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.play_arrow_rounded,
                                    size: 22,
                                    color: _canStart ? Colors.white : Colors.grey.shade500,
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    'Spiel starten',
                                    style: TextStyle(
                                      color: _canStart ? Colors.white : Colors.grey.shade500,
                                      fontSize: 16,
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
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildNavigationDrawer(BuildContext context) {
    return Drawer(
      backgroundColor: Brand.cardBg,
      child: SafeArea(
        child: Column(
          children: [
            // Header mit Logo
            Container(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Image.asset(
                    'assets/images/logo.png',
                    height: 60,
                    fit: BoxFit.contain,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'ScoreVision',
                    style: TextStyle(
                      fontSize: 20,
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
                child: const Icon(Icons.home_rounded, color: Brand.primary, size: 22),
              ),
              title: const Text(
                'Start',
                style: TextStyle(fontWeight: FontWeight.w600),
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
                child: const Icon(Icons.play_arrow_rounded, color: Brand.secondary, size: 22),
              ),
              title: const Text(
                'Neues Spiel',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              onTap: () {
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Brand.accent.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.insights_rounded, color: Brand.accent, size: 22),
              ),
              title: const Text(
                'Statistiken',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              onTap: () {
                Navigator.pop(context);
                Navigator.pushNamed(context, '/stats');
              },
            ),
            const Spacer(),

            // Footer
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                '© ScoreVision – v1.0',
                style: TextStyle(
                  color: Brand.textLight,
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modeContent() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Brand.cardBg,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Brand.primary, Brand.primaryLight],
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.settings_rounded, color: Colors.white, size: 18),
              ),
              const SizedBox(width: 10),
              const Text(
                'Spielmodus',
                style: TextStyle(
                  color: Brand.textDark,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          _buildSection('Punktzahl', _pointOptions.map((p) => '$p').toList(),
              _pointOptions.indexOf(_points), (i) => setState(() => _points = _pointOptions[i])),

          const SizedBox(height: 16),

          _buildSection('Checkout-Regel', _outOptions, _outOptions.indexOf(_outRule),
                  (i) => setState(() => _outRule = _outOptions[i])),

          const Divider(height: 24, color: Brand.textLight),

          _buildSection('Spielsätze (Best-of)', _setsOptions.map((s) => '$s').toList(),
              _setsOptions.indexOf(_bestOfSets), (i) => setState(() => _bestOfSets = _setsOptions[i])),

          const SizedBox(height: 16),

          _buildSection('Legs pro Satz (Best-of)', _legsPerSetOptions.map((l) => '$l').toList(),
              _legsPerSetOptions.indexOf(_bestOfLegsPerSet),
                  (i) => setState(() => _bestOfLegsPerSet = _legsPerSetOptions[i])),
        ],
      ),
    );
  }

  Widget _buildSection(String title, List<String> options, int selectedIndex, Function(int) onSelect) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: Brand.textMedium,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: options.asMap().entries.map((entry) {
            final i = entry.key;
            final label = entry.value;
            final selected = i == selectedIndex;
            return InkWell(
              onTap: () => onSelect(i),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  gradient: selected
                      ? const LinearGradient(
                    colors: [Brand.primary, Brand.primaryLight],
                  )
                      : null,
                  color: selected ? null : Brand.bg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: selected ? Colors.transparent : Brand.textLight.withOpacity(0.3),
                    width: 1.5,
                  ),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    color: selected ? Colors.white : Brand.textDark,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _playersContent() {
    final canAdd = _ctrls.length < _maxPlayers;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Brand.cardBg,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Brand.secondary, Brand.secondary],
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.people_rounded, color: Colors.white, size: 18),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'Spieler',
                    style: TextStyle(
                      color: Brand.textDark,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              TextButton.icon(
                onPressed: canAdd ? _addPlayer : null,
                icon: Icon(Icons.add, size: 16, color: canAdd ? Brand.primary : Brand.textLight),
                label: Text(
                  'Hinzufügen',
                  style: TextStyle(
                    color: canAdd ? Brand.primary : Brand.textLight,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _ctrls.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) => Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctrls[i],
                    onChanged: (_) => setState(() {}),
                    style: const TextStyle(color: Brand.textDark, fontSize: 14),
                    cursorColor: Brand.primary,
                    decoration: InputDecoration(
                      labelText: 'Spieler ${i + 1}',
                      hintText: 'z.B. Max',
                      hintStyle: TextStyle(color: Brand.textLight),
                      errorText: _isDuplicateIndex(i) ? 'Name bereits vergeben' : null,
                      filled: true,
                      fillColor: Brand.bg,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Brand.textLight.withOpacity(0.2)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Brand.primary, width: 2),
                      ),
                      errorBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Colors.red, width: 2),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Entfernen',
                  onPressed: _ctrls.length > 1
                      ? () => setState(() => _ctrls.removeAt(i).dispose())
                      : null,
                  icon: Icon(
                    Icons.delete_outline,
                    color: _ctrls.length > 1 ? Colors.red.shade400 : Brand.textLight,
                    size: 20,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  bool _isDuplicateIndex(int i) {
    final n = _ctrls[i].text.trim().toLowerCase();
    if (n.isEmpty) return false;
    int count = 0;
    for (final c in _ctrls) {
      if (c.text.trim().toLowerCase() == n) count++;
    }
    return count > 1;
  }

  void _showHelpDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Brand.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 600, maxHeight: 700),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Brand.primary, Brand.primaryLight],
                  ),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(20),
                    topRight: Radius.circular(20),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.help_rounded, color: Colors.white, size: 28),
                    const SizedBox(width: 12),
                    const Text(
                      'Spielanleitung',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),

              // Content
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildHelpSection(
                        icon: Icons.track_changes_rounded,
                        title: 'Punktzahl',
                        content: 'Wähle zwischen 301, 501, 701 oder 1001 Startpunkten. '
                            '501 ist der Standard für Turniere und bietet eine gute Balance '
                            'zwischen Spiellänge und Spannung.',
                      ),
                      const SizedBox(height: 20),
                      _buildHelpSection(
                        icon: Icons.flag_rounded,
                        title: 'Checkout-Regeln',
                        content: '',
                        children: [
                          _buildCheckoutRule('Single Out', 'Mit jedem Feld auschecken'),
                          const SizedBox(height: 8),
                          _buildCheckoutRule('Double Out', 'Mit Doppel auschecken (Standard)', isDefault: true),
                          const SizedBox(height: 8),
                          _buildCheckoutRule('Master Out', 'Mit Doppel oder Triple auschecken'),
                        ],
                      ),
                      const SizedBox(height: 20),
                      _buildHelpSection(
                        icon: Icons.emoji_events_rounded,
                        title: 'Sets & Legs',
                        content: 'Best-of 3 Sets bedeutet: Wer zuerst 2 Sets gewinnt, gewinnt das Spiel. '
                            'Ein Set besteht aus mehreren Legs. Best-of 3 Legs bedeutet: '
                            'Wer zuerst 2 Legs gewinnt, gewinnt das Set.',
                      ),
                      const SizedBox(height: 20),
                      _buildHelpSection(
                        icon: Icons.lightbulb_outline_rounded,
                        title: 'Quick Start',
                        content: '',
                        children: [
                          _buildQuickStartStep('1', 'Spielernamen eingeben'),
                          _buildQuickStartStep('2', 'Spielmodus konfigurieren'),
                          _buildQuickStartStep('3', 'Spiel starten und los geht\'s!'),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Brand.accent.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Brand.accent.withOpacity(0.3)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.tips_and_updates_rounded, color: Brand.accent, size: 24),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Tipp: Ein 180er ist das Maximum pro Wurf (3x Triple 20)',
                                style: TextStyle(
                                  color: Brand.textDark,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHelpSection({
    required IconData icon,
    required String title,
    required String content,
    List<Widget>? children,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Brand.primary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: Brand.primary, size: 20),
            ),
            const SizedBox(width: 12),
            Text(
              title,
              style: const TextStyle(
                color: Brand.textDark,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        if (content.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            content,
            style: TextStyle(
              color: Brand.textMedium,
              fontSize: 14,
              height: 1.5,
            ),
          ),
        ],
        if (children != null) ...[
          const SizedBox(height: 12),
          ...children,
        ],
      ],
    );
  }

  Widget _buildCheckoutRule(String name, String description, {bool isDefault = false}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDefault ? Brand.secondary.withOpacity(0.1) : Brand.bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDefault ? Brand.secondary.withOpacity(0.3) : Brand.textLight.withOpacity(0.2),
        ),
      ),
      child: Row(
        children: [
          if (isDefault)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Brand.secondary,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                'Standard',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          if (isDefault) const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    color: Brand.textDark,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: TextStyle(
                    color: Brand.textMedium,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickStartStep(String number, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Brand.primary, Brand.primaryLight],
              ),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                number,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: Brand.textDark,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}