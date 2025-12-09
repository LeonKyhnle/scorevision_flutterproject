import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/score_api.dart' show ScoreApi, todayISO;
import 'models.dart'; // << GameSettings und PlayerModel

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
  static const buttonColor1 = Color(0xFFDAAA47);      // Erste Farbe für Gradient
  static const buttonColor2 = Color(0xFFD39521);      // Zweite Farbe für Gradient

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
      padding: const EdgeInsets.only(top: 8.0, bottom: 8.0),
      child: Image.asset(
        'assets/images/logo.png',
        height: 100,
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
    // Responsive Variablen
    final screenHeight = MediaQuery.of(context).size.height;
    final isSmallScreen = screenHeight < 550;

    final titleSize = isSmallScreen ? 22.0 : 26.0;
    final subtitleSize = isSmallScreen ? 12.0 : 14.0;
    final cardPadding = isSmallScreen ? 14.0 : 32.0; // Noch größer für höhere Cards
    final sectionTitleSize = isSmallScreen ? 15.0 : 18.0;
    final labelSize = isSmallScreen ? 11.0 : 14.0;
    final buttonSize = isSmallScreen ? 14.0 : 16.0;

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
        toolbarHeight: isSmallScreen ? 70 : 80,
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
          children: [
            Container(
              padding: EdgeInsets.all(isSmallScreen ? 8 : 10),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Brand.primary, Brand.primaryLight],
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.track_changes,
                color: Colors.white,
                size: isSmallScreen ? 20 : 24,
              ),
            ),
            SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Neues Spiel',
                  style: TextStyle(
                    fontSize: isSmallScreen ? 22 : 26,
                    fontWeight: FontWeight.w800,
                    color: Brand.textDark,
                    letterSpacing: -0.5,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Konfiguriere dein Dart-Spiel',
                  style: TextStyle(
                    fontSize: isSmallScreen ? 12 : 14,
                    color: Brand.textMedium,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(
              Icons.help_outline_rounded,
              color: Brand.textMedium,
              size: isSmallScreen ? 20 : 24,
            ),
            onPressed: () => _showHelpDialog(context),
            tooltip: 'Hilfe',
          ),
          const SizedBox(width: 8),
        ],
      ),
      drawer: _buildNavigationDrawer(context, isSmallScreen),
      body: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(
          scrollbars: false,
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 900;
            return SingleChildScrollView(
              padding: EdgeInsets.only(
                left: isSmallScreen ? 12 : 16,
                right: isSmallScreen ? 12 : 16,
                bottom: isSmallScreen ? 12 : 16,
                top: 0, // Kein Top-Padding
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1200),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Content starts directly without extra spacing
                      isWide
                          ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _modeContent(cardPadding, sectionTitleSize, labelSize)),
                          const SizedBox(width: 20),
                          Expanded(child: _playersContent(cardPadding, sectionTitleSize, labelSize)),
                        ],
                      )
                          : Column(
                        children: [
                          _modeContent(cardPadding, sectionTitleSize, labelSize),
                          SizedBox(height: isSmallScreen ? 14 : 22), // Mehr Abstand zwischen Cards
                          _playersContent(cardPadding, sectionTitleSize, labelSize),
                        ],
                      ),

                      SizedBox(height: isSmallScreen ? 24 : 24), // Genau 24

                      // Success Banner
                      AnimatedOpacity(
                        opacity: _showSavedBanner ? 1 : 0,
                        duration: const Duration(milliseconds: 200),
                        child: _showSavedBanner
                            ? Container(
                          padding: EdgeInsets.all(isSmallScreen ? 10 : 12),
                          margin: EdgeInsets.only(bottom: isSmallScreen ? 10 : 14),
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
                            children: [
                              Icon(
                                Icons.check_circle,
                                color: Colors.white,
                                size: isSmallScreen ? 16 : 18,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Einstellungen gespeichert!',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: isSmallScreen ? 12 : 14,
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
                                padding: EdgeInsets.symmetric(
                                  vertical: isSmallScreen ? 12 : 14, // Flacher
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.play_arrow_rounded,
                                      size: isSmallScreen ? 20 : 22,
                                      color: _canStart ? Colors.white : Colors.grey.shade500,
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      'Spiel starten',
                                      style: TextStyle(
                                        color: _canStart ? Colors.white : Colors.grey.shade500,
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
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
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

  Widget _modeContent(double padding, double titleSize, double labelSize) {
    final screenHeight = MediaQuery.of(context).size.height;
    final isSmallScreen = screenHeight < 550;

    return Container(
      padding: EdgeInsets.all(padding),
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
                padding: EdgeInsets.all(isSmallScreen ? 6 : 8),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Brand.buttonColor1, Brand.buttonColor2],
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.settings_rounded,
                  color: Colors.white,
                  size: isSmallScreen ? 16 : 18,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Spielmodus',
                style: TextStyle(
                  color: Brand.textDark,
                  fontSize: titleSize,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          SizedBox(height: isSmallScreen ? 14 : 24), // Mehr Abstand

          _buildSection('Punktzahl', _pointOptions.map((p) => '$p').toList(),
              _pointOptions.indexOf(_points), (i) => setState(() => _points = _pointOptions[i]), labelSize),

          SizedBox(height: isSmallScreen ? 12 : 20), // Mehr Abstand

          _buildSection('Checkout-Regel', _outOptions, _outOptions.indexOf(_outRule),
                  (i) => setState(() => _outRule = _outOptions[i]), labelSize),

          Divider(height: isSmallScreen ? 20 : 34, color: Brand.textLight), // Mehr Abstand

          _buildSection('Spielsätze (Best-of)', _setsOptions.map((s) => '$s').toList(),
              _setsOptions.indexOf(_bestOfSets), (i) => setState(() => _bestOfSets = _setsOptions[i]), labelSize),

          SizedBox(height: isSmallScreen ? 12 : 20), // Mehr Abstand

          _buildSection('Legs pro Satz (Best-of)', _legsPerSetOptions.map((l) => '$l').toList(),
              _legsPerSetOptions.indexOf(_bestOfLegsPerSet),
                  (i) => setState(() => _bestOfLegsPerSet = _legsPerSetOptions[i]), labelSize),
        ],
      ),
    );
  }

  Widget _buildSection(String title, List<String> options, int selectedIndex, Function(int) onSelect, double labelSize) {
    final screenHeight = MediaQuery.of(context).size.height;
    final isSmallScreen = screenHeight < 550;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: Brand.textMedium,
            fontSize: labelSize,
            fontWeight: FontWeight.w600,
          ),
        ),
        SizedBox(height: isSmallScreen ? 6 : 12), // Mehr Abstand
        Wrap(
          spacing: isSmallScreen ? 6 : 10, // Mehr Abstand zwischen Buttons
          runSpacing: isSmallScreen ? 6 : 10,
          children: options.asMap().entries.map((entry) {
            final i = entry.key;
            final label = entry.value;
            final selected = i == selectedIndex;
            return InkWell(
              onTap: () => onSelect(i),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isSmallScreen ? 12 : 14,
                  vertical: isSmallScreen ? 6 : 8,
                ),
                decoration: BoxDecoration(
                  gradient: selected
                      ? LinearGradient(
                    colors: [Brand.buttonColor1, Brand.buttonColor2], // <- Hier werden die Button-Farben verwendet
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
                    fontSize: isSmallScreen ? 12 : 13,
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

  Widget _playersContent(double padding, double titleSize, double labelSize) {
    final screenHeight = MediaQuery.of(context).size.height;
    final isSmallScreen = screenHeight < 550;
    final canAdd = _ctrls.length < _maxPlayers;

    return Container(
      padding: EdgeInsets.all(padding),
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
                    padding: EdgeInsets.all(isSmallScreen ? 6 : 8),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Brand.secondary, Brand.secondary],
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.people_rounded,
                      color: Colors.white,
                      size: isSmallScreen ? 16 : 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Spieler',
                    style: TextStyle(
                      color: Brand.textDark,
                      fontSize: titleSize,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              TextButton.icon(
                onPressed: canAdd ? _addPlayer : null,
                icon: Icon(
                  Icons.add,
                  size: isSmallScreen ? 14 : 16,
                  color: canAdd ? Brand.primary : Brand.textLight,
                ),
                label: Text(
                  'Hinzufügen',
                  style: TextStyle(
                    color: canAdd ? Brand.primary : Brand.textLight,
                    fontWeight: FontWeight.w600,
                    fontSize: isSmallScreen ? 12 : 13,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: isSmallScreen ? 10 : 18), // Mehr Abstand
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _ctrls.length,
            separatorBuilder: (_, __) => SizedBox(height: isSmallScreen ? 8 : 16), // Mehr Abstand
            itemBuilder: (_, i) => Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctrls[i],
                    onChanged: (_) => setState(() {}),
                    style: TextStyle(
                      color: Brand.textDark,
                      fontSize: isSmallScreen ? 13 : 14,
                    ),
                    cursorColor: Brand.primary,
                    decoration: InputDecoration(
                      labelText: 'Spieler ${i + 1}',
                      labelStyle: TextStyle(fontSize: isSmallScreen ? 12 : 14),
                      hintText: 'z.B. Max',
                      hintStyle: TextStyle(
                        color: Brand.textLight,
                        fontSize: isSmallScreen ? 12 : 14,
                      ),
                      errorText: _isDuplicateIndex(i) ? 'Name bereits vergeben' : null,
                      errorStyle: TextStyle(fontSize: isSmallScreen ? 10 : 12),
                      filled: true,
                      fillColor: Brand.bg,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: isSmallScreen ? 12 : 14,
                        vertical: isSmallScreen ? 10 : 12,
                      ),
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
                    size: isSmallScreen ? 18 : 20,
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
    final screenHeight = MediaQuery.of(context).size.height;
    final isSmallScreen = screenHeight < 550;

    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Brand.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          constraints: BoxConstraints(
            maxWidth: 600,
            maxHeight: isSmallScreen ? 500 : 700,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                padding: EdgeInsets.all(isSmallScreen ? 16 : 24),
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
                    Icon(
                      Icons.help_rounded,
                      color: Colors.white,
                      size: isSmallScreen ? 24 : 28,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Spielanleitung',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: isSmallScreen ? 18 : 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        color: Colors.white,
                        size: isSmallScreen ? 20 : 24,
                      ),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),

              // Content
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(isSmallScreen ? 16 : 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildHelpSection(
                        icon: Icons.track_changes_rounded,
                        title: 'Punktzahl',
                        content: 'Wähle zwischen 301, 501, 701 oder 1001 Startpunkten. '
                            '501 ist der Standard für Turniere und bietet eine gute Balance '
                            'zwischen Spiellänge und Spannung.',
                        isSmallScreen: isSmallScreen,
                      ),
                      SizedBox(height: isSmallScreen ? 14 : 20),
                      _buildHelpSection(
                        icon: Icons.flag_rounded,
                        title: 'Checkout-Regeln',
                        content: '',
                        isSmallScreen: isSmallScreen,
                        children: [
                          _buildCheckoutRule('Single Out', 'Mit jedem Feld auschecken', isSmallScreen: isSmallScreen),
                          const SizedBox(height: 8),
                          _buildCheckoutRule('Double Out', 'Mit Doppel auschecken (Standard)', isDefault: true, isSmallScreen: isSmallScreen),
                          const SizedBox(height: 8),
                          _buildCheckoutRule('Master Out', 'Mit Doppel oder Triple auschecken', isSmallScreen: isSmallScreen),
                        ],
                      ),
                      SizedBox(height: isSmallScreen ? 14 : 20),
                      _buildHelpSection(
                        icon: Icons.emoji_events_rounded,
                        title: 'Sets & Legs',
                        content: 'Best-of 3 Sets bedeutet: Wer zuerst 2 Sets gewinnt, gewinnt das Spiel. '
                            'Ein Set besteht aus mehreren Legs. Best-of 3 Legs bedeutet: '
                            'Wer zuerst 2 Legs gewinnt, gewinnt das Set.',
                        isSmallScreen: isSmallScreen,
                      ),
                      SizedBox(height: isSmallScreen ? 14 : 20),
                      _buildHelpSection(
                        icon: Icons.lightbulb_outline_rounded,
                        title: 'Quick Start',
                        content: '',
                        isSmallScreen: isSmallScreen,
                        children: [
                          _buildQuickStartStep('1', 'Spielernamen eingeben', isSmallScreen),
                          _buildQuickStartStep('2', 'Spielmodus konfigurieren', isSmallScreen),
                          _buildQuickStartStep('3', 'Spiel starten und los geht\'s!', isSmallScreen),
                        ],
                      ),
                      SizedBox(height: isSmallScreen ? 14 : 20),
                      Container(
                        padding: EdgeInsets.all(isSmallScreen ? 12 : 16),
                        decoration: BoxDecoration(
                          color: Brand.accent.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Brand.accent.withOpacity(0.3)),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.tips_and_updates_rounded,
                              color: Brand.accent,
                              size: isSmallScreen ? 20 : 24,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Tipp: Ein 180er ist das Maximum pro Wurf (3x Triple 20)',
                                style: TextStyle(
                                  color: Brand.textDark,
                                  fontSize: isSmallScreen ? 11 : 13,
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
    required bool isSmallScreen,
    List<Widget>? children,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: EdgeInsets.all(isSmallScreen ? 6 : 8),
              decoration: BoxDecoration(
                color: Brand.primary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: Brand.primary, size: isSmallScreen ? 18 : 20),
            ),
            const SizedBox(width: 12),
            Text(
              title,
              style: TextStyle(
                color: Brand.textDark,
                fontSize: isSmallScreen ? 14 : 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        if (content.isNotEmpty) ...[
          SizedBox(height: isSmallScreen ? 8 : 10),
          Text(
            content,
            style: TextStyle(
              color: Brand.textMedium,
              fontSize: isSmallScreen ? 12 : 14,
              height: 1.5,
            ),
          ),
        ],
        if (children != null) ...[
          SizedBox(height: isSmallScreen ? 10 : 12),
          ...children,
        ],
      ],
    );
  }

  Widget _buildCheckoutRule(String name, String description, {bool isDefault = false, required bool isSmallScreen}) {
    return Container(
      padding: EdgeInsets.all(isSmallScreen ? 10 : 12),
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
              padding: EdgeInsets.symmetric(
                horizontal: isSmallScreen ? 6 : 8,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: Brand.secondary,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'Standard',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: isSmallScreen ? 9 : 10,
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
                  style: TextStyle(
                    color: Brand.textDark,
                    fontSize: isSmallScreen ? 12 : 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: TextStyle(
                    color: Brand.textMedium,
                    fontSize: isSmallScreen ? 11 : 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickStartStep(String number, String text, bool isSmallScreen) {
    return Padding(
      padding: EdgeInsets.only(bottom: isSmallScreen ? 8 : 10),
      child: Row(
        children: [
          Container(
            width: isSmallScreen ? 24 : 28,
            height: isSmallScreen ? 24 : 28,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Brand.primary, Brand.primaryLight],
              ),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                number,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: isSmallScreen ? 11 : 13,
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
                fontSize: isSmallScreen ? 12 : 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}