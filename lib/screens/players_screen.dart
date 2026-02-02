import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:shared_preferences/shared_preferences.dart';

import '../api/score_api.dart' show ScoreApi, todayISO;
import '../main.dart';  // fuer globalWsClient
import '../widgets/app_menu.dart';  // NEU
import 'models.dart';

/// ---------------------------
/// Avatar Data
/// ---------------------------
class PlayerAvatar {
  final IconData icon;
  final Color color;
  const PlayerAvatar(this.icon, this.color);
}

class AvatarData {
  static const List<PlayerAvatar> avatars = [
    // Gesichter
    PlayerAvatar(Icons.face, Color(0xFF6366F1)),
    PlayerAvatar(Icons.face_2, Color(0xFF10B981)),
    PlayerAvatar(Icons.face_3, Color(0xFFF59E0B)),
    PlayerAvatar(Icons.face_4, Color(0xFFEF4444)),
    PlayerAvatar(Icons.face_5, Color(0xFF8B5CF6)),
    PlayerAvatar(Icons.face_6, Color(0xFFEC4899)),
    // Icons
    PlayerAvatar(Icons.favorite, Color(0xFFE11D48)),
    PlayerAvatar(Icons.star, Color(0xFFF97316)),
    PlayerAvatar(Icons.bolt, Color(0xFF14B8A6)),
    PlayerAvatar(Icons.local_fire_department, Color(0xFF3B82F6)),
    PlayerAvatar(Icons.pets, Color(0xFF84CC16)),
    PlayerAvatar(Icons.sports_esports, Color(0xFFA855F7)),
  ];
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

  final List<String> _outOptions = const ['Single', 'Double', 'Master'];
  String _outRule = 'Double';

  final List<int> _setsOptions = const [1, 3, 5];
  int _bestOfSets = 1;

  final List<int> _legsPerSetOptions = const [3, 5, 7];
  int _bestOfLegsPerSet = 3;

  final List<TextEditingController> _ctrls = [];
  final List<int> _avatarIndices = [];
  bool _loading = true;

  final _api = ScoreApi();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList('players') ?? <String>[];
    final savedAvatars = prefs.getStringList('playerAvatars') ?? <String>[];
    final initial = (saved.isEmpty ? [''] : saved.take(_maxPlayers)).toList();

    for (int i = 0; i < initial.length; i++) {
      _ctrls.add(TextEditingController(text: initial[i]));
      if (i < savedAvatars.length) {
        _avatarIndices.add(int.tryParse(savedAvatars[i]) ?? i % 12);
      } else {
        _avatarIndices.add(i % 12);
      }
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

  void _addPlayer() {
    if (_ctrls.length < _maxPlayers) {
      setState(() {
        _ctrls.add(TextEditingController(text: ''));
        _avatarIndices.add(_ctrls.length % 12);
      });
    }
  }

  void _removePlayer(int index) {
    if (_ctrls.length > 1) {
      setState(() {
        _ctrls.removeAt(index).dispose();
        _avatarIndices.removeAt(index);
      });
    }
  }

  void _selectAvatar(int playerIndex) {
    showDialog(
      context: context,
      builder: (ctx) => _AvatarPickerDialog(
        currentIndex: _avatarIndices[playerIndex],
        onSelect: (avatarIndex) {
          setState(() => _avatarIndices[playerIndex] = avatarIndex);
          Navigator.pop(ctx);
        },
      ),
    );
  }

  bool get _hasDuplicates {
    final names = _ctrls.map((c) => c.text.trim().toLowerCase()).where((e) => e.isNotEmpty).toList();
    return names.length != names.toSet().length;
  }

  bool get _allFilled => _ctrls.isNotEmpty && _ctrls.every((c) => c.text.trim().isNotEmpty);
  bool get _canStart => _allFilled && !_hasDuplicates;

  bool _isDuplicateIndex(int i) {
    final n = _ctrls[i].text.trim().toLowerCase();
    if (n.isEmpty) return false;
    return _ctrls.where((c) => c.text.trim().toLowerCase() == n).length > 1;
  }

  /// Prüft ob Spieler bereits in der Datenbank existieren
  Future<List<Map<String, dynamic>>> _checkExistingPlayers(List<String> names, List<int> avatarIndices) async {
    final List<Map<String, dynamic>> existingPlayers = [];

    for (int i = 0; i < names.length; i++) {
      try {
        final existing = await _api.getPlayerByNameAndAvatar(names[i], avatarIndices[i]);
        if (existing != null) {
          existingPlayers.add({
            'index': i,
            'name': names[i],
            'avatarIndex': avatarIndices[i],
            'average': existing['average'] ?? 0.0,
            'gamesPlayed': existing['games_played'] ?? 0,
          });
        }
      } catch (_) {
        // Spieler existiert nicht oder Fehler - ignorieren
      }
    }

    return existingPlayers;
  }

  /// Zeigt Dialog für existierende Spieler an
  Future<bool> _showExistingPlayersDialog(List<Map<String, dynamic>> existingPlayers) async {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _ExistingPlayersDialog(
        existingPlayers: existingPlayers,
        isDark: isDark,
      ),
    );

    return result ?? false;
  }

  Future<void> _start() async {
    if (!_allFilled) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Bitte alle Spielernamen eingeben', textAlign: TextAlign.center),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.redAccent,
      ));
      return;
    }
    if (_hasDuplicates) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Namen dürfen nicht doppelt sein', textAlign: TextAlign.center),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.redAccent,
      ));
      return;
    }

    final names = _ctrls.map((c) => c.text.trim()).toList();

    // ========== PRÜFE AUF EXISTIERENDE SPIELER ==========
    final existingPlayers = await _checkExistingPlayers(names, _avatarIndices);

    if (existingPlayers.isNotEmpty && mounted) {
      final confirmed = await _showExistingPlayersDialog(existingPlayers);
      if (!confirmed) return;
    }

    // ========== SPEICHERN UND STARTEN ==========
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('players', names);
    await prefs.setStringList('playerAvatars', _avatarIndices.map((i) => i.toString()).toList());

    for (int i = 0; i < names.length; i++) {
      try {
        await _api.savePlayer(
          name: names[i],
          average: 0.0,
          date: todayISO(),
          avatarIndex: _avatarIndices[i],
        );
      } catch (_) {}
    }

    if (!mounted) return;

    final settings = GameSettings(
      points: _points,
      checkout: _outRule,
      bestOfSets: _bestOfSets,
      legsPerSet: _bestOfLegsPerSet,
    );

    final players = names.asMap().entries.map((e) {
      return PlayerModel(
        id: '${e.key + 1}',
        name: e.value,
        avatarIndex: _avatarIndices[e.key],
      );
    }).toList();

    // ========== SYNC FÜR ALLE CLIENTS ==========
    final rosterData = players.map((p) => {
      'id': p.id,
      'name': p.name,
      'avatar_index': p.avatarIndex,
    }).toList();

    await globalWsClient?.sendRoster(
      rosterData,
      startingScore: settings.points,
      checkout: settings.checkout,
      bestOfSets: settings.bestOfSets,
      legsPerSet: settings.legsPerSet,
    );

    globalWsClient?.sendNavigate('/game', {
      'settings': {
        'startingScore': settings.points,
        'checkout': settings.checkout,
        'bestOfSets': settings.bestOfSets,
        'legsPerSet': settings.legsPerSet,
      },
      'players': rosterData,
    });

    if (!mounted) return;
    Navigator.of(context).pushNamed('/game', arguments: {'settings': settings, 'players': players});
  }

  @override
  Widget build(BuildContext context) {
    // ============ THEME FARBEN ============
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final bgColor = theme.scaffoldBackgroundColor;
    final cardBg = colorScheme.surface;
    final textDark = colorScheme.onSurface;
    final textMedium = colorScheme.onSurface.withOpacity(0.7);
    final textLight = colorScheme.onSurface.withOpacity(0.5);
    final primary = colorScheme.primary;
    final primaryLight = colorScheme.primaryContainer;
    final secondary = colorScheme.secondary;

    // Akzentfarben bleiben fix
    const buttonColor1 = Color(0xFFDAAA47);
    const buttonColor2 = Color(0xFFD39521);

    final mq = MediaQuery.of(context);
    final h = mq.size.height - mq.padding.top - mq.padding.bottom;
    final w = mq.size.width - mq.padding.left - mq.padding.right;

    // Handy im Querformat erkennen
    final isLandscape = w > h;
    final isTouchDevice = kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android);
    final isPhoneLandscape = isTouchDevice && isLandscape && h < 500;

    if (h < 250 || isPhoneLandscape) {
      return Scaffold(
        backgroundColor: bgColor,
        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.screen_rotation_rounded, size: 48, color: primary),
                const SizedBox(height: 16),
                Text('Bitte drehen', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: textDark)),
                const SizedBox(height: 8),
                Text('Für eine bessere Ansicht', style: TextStyle(fontSize: 14, color: textMedium)),
              ],
            ),
          ),
        ),
      );
    }

    if (_loading) {
      return Scaffold(backgroundColor: bgColor, body: const Center(child: CircularProgressIndicator()));
    }

    // ============ EXTREME SCALES ============
    final hs = (h / 700).clamp(0.3, 2.0);
    final ws = (w / 450).clamp(0.3, 1.8);
    final s = (hs * 0.7 + ws * 0.3).clamp(0.3, 2.0);

    // ============ DEVICE CATEGORIES ============
    final isPhone = w < 600;
    final isLandscapePhone = w >= 600 && w < 900 && h < 500;

    final pad = (18 * s).clamp(4.0, 42.0);
    final gap = (16 * s).clamp(3.0, 40.0);
    final iconSize = (24 * s).clamp(10.0, 50.0);
    final iconPad = (10 * s).clamp(3.0, 22.0);
    final titleSize = (22 * s).clamp(9.0, 46.0);
    final labelSize = (15 * s).clamp(7.0, 30.0);

    final optionFont = (isPhone || isLandscapePhone) ? (16 * s).clamp(10.0, 28.0) : (15 * s).clamp(7.0, 30.0);
    final optionH = (isPhone || isLandscapePhone) ? (18 * ws).clamp(10.0, 34.0) : (18 * ws).clamp(6.0, 38.0);
    final optionV = (isPhone || isLandscapePhone) ? (14 * hs).clamp(8.0, 22.0) : (12 * hs).clamp(5.0, 24.0);
    final optionGap = (isPhone || isLandscapePhone) ? (10 * s).clamp(6.0, 20.0) : (12 * s).clamp(6.0, 24.0);

    final inputFont = (16 * s).clamp(8.0, 32.0);
    final inputH = (16 * ws).clamp(4.0, 38.0);
    final inputV = (14 * hs).clamp(3.0, 30.0);
    final inputGap = (14 * hs).clamp(3.0, 30.0);
    final btnPad = (16 * s).clamp(4.0, 34.0);
    final btnFont = (18 * s).clamp(8.0, 38.0);
    final btnIcon = (26 * s).clamp(10.0, 50.0);
    final radius = (18 * s).clamp(4.0, 38.0);
    final avatarSize = (44 * s).clamp(18.0, 80.0);

    final isWide = isTouchDevice
        ? (isLandscape && h >= 400)
        : (w >= 900 && h >= 500);

    return Scaffold(
      backgroundColor: bgColor,
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(pad, pad * 0.5, pad, pad),
          child: Column(
            children: [
              // ===== CUSTOM HEADER =====
              Padding(
                padding: EdgeInsets.only(bottom: pad * 0.5),
                child: Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(iconPad),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [primary, primaryLight]),
                        borderRadius: BorderRadius.circular(iconPad + 4),
                      ),
                      child: Icon(Icons.settings, color: Colors.white, size: iconSize),
                    ),
                    SizedBox(width: gap * 0.8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Neues Spiel', style: TextStyle(fontSize: titleSize, fontWeight: FontWeight.w800, color: textDark)),
                          Text('Konfiguriere dein Dart-Spiel', style: TextStyle(fontSize: labelSize * 0.85, color: textMedium)),
                        ],
                      ),
                    ),
                    // ===== MENÜ BUTTON =====
                    GestureDetector(
                      onTap: () => AppMenu.show(context, currentRoute: '/players'),
                      child: Container(
                        padding: EdgeInsets.all(iconPad * 0.8),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(iconPad + 2),
                          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 8, offset: const Offset(0, 2))],
                        ),
                        child: Icon(Icons.menu_rounded, color: textDark, size: iconSize),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: isWide
                    ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _buildModeCard(pad, radius, iconSize, iconPad, titleSize, labelSize, optionFont, optionH, optionV, optionGap, gap, cardBg, textDark, textMedium, textLight, bgColor, buttonColor1, buttonColor2)),
                    SizedBox(width: gap),
                    Expanded(child: _buildPlayersCard(pad, radius, iconSize, iconPad, titleSize, labelSize, inputFont, inputH, inputV, inputGap, avatarSize, cardBg, textDark, textMedium, textLight, bgColor, primary, secondary)),
                  ],
                )
                    : _MobileCardPager(
                  modeCard: _buildModeCard(pad, radius, iconSize, iconPad, titleSize, labelSize, optionFont, optionH, optionV, optionGap, gap, cardBg, textDark, textMedium, textLight, bgColor, buttonColor1, buttonColor2),
                  playersCard: _buildPlayersCard(pad, radius, iconSize, iconPad, titleSize, labelSize, inputFont, inputH, inputV, inputGap, avatarSize, cardBg, textDark, textMedium, textLight, bgColor, primary, secondary),
                  dotSize: (8 * s).clamp(6.0, 12.0),
                  dotGap: gap * 0.5,
                  primary: primary,
                  textLight: textLight,
                ),
              ),
              SizedBox(height: gap),
              SizedBox(
                width: double.infinity,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(radius),
                    gradient: _canStart ? LinearGradient(colors: [primary, primaryLight]) : null,
                    color: _canStart ? null : Colors.grey.shade300,
                    boxShadow: _canStart ? [BoxShadow(color: primary.withOpacity(0.3), blurRadius: 14, offset: const Offset(0, 5))] : null,
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: _canStart ? _start : null,
                      borderRadius: BorderRadius.circular(radius),
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: btnPad),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.play_arrow_rounded, size: btnIcon, color: _canStart ? Colors.white : Colors.grey.shade500),
                            SizedBox(width: gap * 0.5),
                            Text('Spiel starten', style: TextStyle(color: _canStart ? Colors.white : Colors.grey.shade500, fontSize: btnFont, fontWeight: FontWeight.w700)),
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
  }

  // ============ MODE CARD ============
  Widget _buildModeCard(double pad, double radius, double iconSize, double iconPad, double titleSize, double labelSize, double optionFont, double optionH, double optionV, double optionGap, double sectionGap, Color cardBg, Color textDark, Color textMedium, Color textLight, Color bgColor, Color buttonColor1, Color buttonColor2) {
    return Container(
      padding: EdgeInsets.all(pad * 0.8),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 14, offset: const Offset(0, 5))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(iconPad),
                decoration: BoxDecoration(gradient: LinearGradient(colors: [buttonColor1, buttonColor2]), borderRadius: BorderRadius.circular(iconPad + 3)),
                child: Icon(Icons.settings_rounded, color: Colors.white, size: iconSize),
              ),
              SizedBox(width: iconPad + 2),
              Text('Spielmodus', style: TextStyle(color: textDark, fontSize: titleSize, fontWeight: FontWeight.w700)),
            ],
          ),
          SizedBox(height: sectionGap * 0.4),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final hasEnoughSpace = constraints.maxHeight > 280;
                if (hasEnoughSpace) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _buildOptionSection('Punktzahl', _pointOptions.map((p) => '$p').toList(), _pointOptions.indexOf(_points), (i) => setState(() => _points = _pointOptions[i]), labelSize, optionFont, optionH, optionV, optionGap, textDark, textMedium, textLight, bgColor, buttonColor1, buttonColor2),
                      _buildOptionSection('Checkout-Regel', _outOptions, _outOptions.indexOf(_outRule), (i) => setState(() => _outRule = _outOptions[i]), labelSize, optionFont, optionH, optionV, optionGap, textDark, textMedium, textLight, bgColor, buttonColor1, buttonColor2),
                      _buildOptionSection('Spielsätze (Best-of)', _setsOptions.map((s) => '$s').toList(), _setsOptions.indexOf(_bestOfSets), (i) => setState(() => _bestOfSets = _setsOptions[i]), labelSize, optionFont, optionH, optionV, optionGap, textDark, textMedium, textLight, bgColor, buttonColor1, buttonColor2),
                      _buildOptionSection('Legs pro Satz (Best-of)', _legsPerSetOptions.map((l) => '$l').toList(), _legsPerSetOptions.indexOf(_bestOfLegsPerSet), (i) => setState(() => _bestOfLegsPerSet = _legsPerSetOptions[i]), labelSize, optionFont, optionH, optionV, optionGap, textDark, textMedium, textLight, bgColor, buttonColor1, buttonColor2),
                    ],
                  );
                } else {
                  return SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildOptionSection('Punktzahl', _pointOptions.map((p) => '$p').toList(), _pointOptions.indexOf(_points), (i) => setState(() => _points = _pointOptions[i]), labelSize, optionFont, optionH, optionV, optionGap, textDark, textMedium, textLight, bgColor, buttonColor1, buttonColor2),
                        SizedBox(height: sectionGap * 0.5),
                        _buildOptionSection('Checkout-Regel', _outOptions, _outOptions.indexOf(_outRule), (i) => setState(() => _outRule = _outOptions[i]), labelSize, optionFont, optionH, optionV, optionGap, textDark, textMedium, textLight, bgColor, buttonColor1, buttonColor2),
                        SizedBox(height: sectionGap * 0.5),
                        _buildOptionSection('Spielsätze (Best-of)', _setsOptions.map((s) => '$s').toList(), _setsOptions.indexOf(_bestOfSets), (i) => setState(() => _bestOfSets = _setsOptions[i]), labelSize, optionFont, optionH, optionV, optionGap, textDark, textMedium, textLight, bgColor, buttonColor1, buttonColor2),
                        SizedBox(height: sectionGap * 0.5),
                        _buildOptionSection('Legs pro Satz (Best-of)', _legsPerSetOptions.map((l) => '$l').toList(), _legsPerSetOptions.indexOf(_bestOfLegsPerSet), (i) => setState(() => _bestOfLegsPerSet = _legsPerSetOptions[i]), labelSize, optionFont, optionH, optionV, optionGap, textDark, textMedium, textLight, bgColor, buttonColor1, buttonColor2),
                      ],
                    ),
                  );
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOptionSection(String label, List<String> options, int selected, Function(int) onSelect, double labelSize, double optionFont, double hPad, double vPad, double gap, Color textDark, Color textMedium, Color textLight, Color bgColor, Color buttonColor1, Color buttonColor2) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: TextStyle(color: textMedium, fontSize: labelSize, fontWeight: FontWeight.w600)),
        SizedBox(height: gap * 0.4),
        Wrap(
          spacing: gap,
          runSpacing: gap * 0.5,
          children: options.asMap().entries.map((e) {
            final sel = e.key == selected;
            return GestureDetector(
              onTap: () => onSelect(e.key),
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
                decoration: BoxDecoration(
                  gradient: sel ? LinearGradient(colors: [buttonColor1, buttonColor2]) : null,
                  color: sel ? null : bgColor,
                  borderRadius: BorderRadius.circular(vPad + 4),
                  border: Border.all(color: sel ? Colors.transparent : textLight.withOpacity(0.3), width: 1.5),
                ),
                child: Text(e.value, style: TextStyle(color: sel ? Colors.white : textDark, fontSize: optionFont, fontWeight: FontWeight.w600)),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  // ============ PLAYERS CARD ============
  Widget _buildPlayersCard(double pad, double radius, double iconSize, double iconPad, double titleSize, double labelSize, double inputFont, double inputH, double inputV, double inputGap, double avatarSize, Color cardBg, Color textDark, Color textMedium, Color textLight, Color bgColor, Color primary, Color secondary) {
    final canAdd = _ctrls.length < _maxPlayers;
    return Container(
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 14, offset: const Offset(0, 5))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: EdgeInsets.all(iconPad),
                    decoration: BoxDecoration(color: secondary, borderRadius: BorderRadius.circular(iconPad + 3)),
                    child: Icon(Icons.people_rounded, color: Colors.white, size: iconSize),
                  ),
                  SizedBox(width: iconPad + 4),
                  Text('Spieler', style: TextStyle(color: textDark, fontSize: titleSize, fontWeight: FontWeight.w700)),
                ],
              ),
              GestureDetector(
                onTap: canAdd ? _addPlayer : null,
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: iconPad + 2, vertical: iconPad * 0.6),
                  decoration: BoxDecoration(color: canAdd ? primary.withOpacity(0.1) : Colors.transparent, borderRadius: BorderRadius.circular(iconPad)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add, size: iconSize * 0.85, color: canAdd ? primary : textLight),
                      const SizedBox(width: 4),
                      Text('Neu', style: TextStyle(color: canAdd ? primary : textLight, fontSize: labelSize, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: inputGap * 0.8),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final estimatedHeight = _ctrls.length * (avatarSize + inputGap);
                final hasEnoughSpace = constraints.maxHeight >= estimatedHeight;
                if (hasEnoughSpace) {
                  return Column(
                    mainAxisAlignment: MainAxisAlignment.start,
                    children: List.generate(_ctrls.length, (i) => Padding(
                      padding: EdgeInsets.only(bottom: i < _ctrls.length - 1 ? inputGap * 1.5 : 0),
                      child: _buildPlayerInput(i, inputFont, inputH, inputV, iconSize, avatarSize, textDark, textLight, bgColor, primary),
                    )),
                  );
                } else {
                  return SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.start,
                      children: List.generate(_ctrls.length, (i) => Padding(
                        padding: EdgeInsets.only(bottom: i < _ctrls.length - 1 ? inputGap : 0),
                        child: _buildPlayerInput(i, inputFont, inputH, inputV, iconSize, avatarSize, textDark, textLight, bgColor, primary),
                      )),
                    ),
                  );
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayerInput(int index, double fontSize, double padH, double padV, double iconSize, double avatarSize, Color textDark, Color textLight, Color bgColor, Color primary) {
    final dup = _isDuplicateIndex(index);
    final rad = (padV * 0.9).clamp(8.0, 16.0);
    final avatar = AvatarData.avatars[_avatarIndices[index]];

    return Row(
      children: [
        GestureDetector(
          onTap: () => _selectAvatar(index),
          child: Container(
            width: avatarSize,
            height: avatarSize,
            decoration: BoxDecoration(
              color: avatar.color.withOpacity(0.15),
              borderRadius: BorderRadius.circular(avatarSize * 0.3),
              border: Border.all(color: avatar.color, width: 2),
            ),
            child: Icon(avatar.icon, color: avatar.color, size: avatarSize * 0.55),
          ),
        ),
        SizedBox(width: padH * 0.8),
        Expanded(
          child: TextField(
            controller: _ctrls[index],
            onChanged: (_) => setState(() {}),
            autocorrect: false,
            enableSuggestions: true,
            keyboardType: TextInputType.name,
            textInputAction: index < _ctrls.length - 1 ? TextInputAction.next : TextInputAction.done,
            style: TextStyle(color: textDark, fontSize: fontSize, fontWeight: FontWeight.w500),
            decoration: InputDecoration(
              hintText: 'Spieler ${index + 1}',
              hintStyle: TextStyle(color: textLight, fontSize: fontSize),
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
              filled: true,
              fillColor: dup ? Colors.red.withOpacity(0.08) : bgColor,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(rad), borderSide: BorderSide.none),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(rad), borderSide: BorderSide(color: dup ? Colors.red.shade300 : textLight.withOpacity(0.2), width: 1.5)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(rad), borderSide: BorderSide(color: dup ? Colors.red : primary, width: 2)),
            ),
          ),
        ),
        SizedBox(width: padH * 0.5),
        GestureDetector(
          onTap: _ctrls.length > 1 ? () => _removePlayer(index) : null,
          child: Container(
            padding: EdgeInsets.all(padH * 0.4),
            decoration: BoxDecoration(
              color: _ctrls.length > 1 ? Colors.red.withOpacity(0.1) : Colors.transparent,
              borderRadius: BorderRadius.circular(rad * 0.8),
            ),
            child: Icon(Icons.close, size: iconSize * 0.8, color: _ctrls.length > 1 ? Colors.red.shade400 : textLight),
          ),
        ),
      ],
    );
  }
}

// ============ EXISTING PLAYERS DIALOG ============
class _ExistingPlayersDialog extends StatelessWidget {
  final List<Map<String, dynamic>> existingPlayers;
  final bool isDark;

  const _ExistingPlayersDialog({
    required this.existingPlayers,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cardBg = isDark ? const Color(0xFF1E2433) : theme.colorScheme.surface;
    final textDark = theme.colorScheme.onSurface;
    final textMedium = theme.colorScheme.onSurface.withOpacity(0.7);
    final primary = theme.colorScheme.primary;
    final secondary = theme.colorScheme.secondary;

    final size = MediaQuery.of(context).size;
    final s = (size.width / 450).clamp(0.7, 1.3);
    final pad = (20 * s).clamp(14.0, 28.0);
    final titleSize = (20 * s).clamp(16.0, 26.0);
    final bodySize = (14 * s).clamp(12.0, 18.0);
    final iconSize = (24 * s).clamp(18.0, 32.0);
    final avatarSize = (40 * s).clamp(32.0, 52.0);
    final radius = (20 * s).clamp(14.0, 28.0);

    final isSingle = existingPlayers.length == 1;
    final playerText = isSingle ? 'Spieler existiert bereits' : 'Spieler existieren bereits';

    return Dialog(
      backgroundColor: cardBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
      child: Container(
        constraints: BoxConstraints(maxWidth: 420 * s),
        padding: EdgeInsets.all(pad),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Container(
                  padding: EdgeInsets.all(pad * 0.5),
                  decoration: BoxDecoration(
                    color: secondary.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.person_search_rounded, color: secondary, size: iconSize),
                ),
                SizedBox(width: pad * 0.6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        playerText,
                        style: TextStyle(
                          color: textDark,
                          fontSize: titleSize,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Statistiken werden fortgeführt',
                        style: TextStyle(
                          color: textMedium,
                          fontSize: bodySize * 0.9,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            SizedBox(height: pad),

            // Player List
            Container(
              constraints: BoxConstraints(maxHeight: size.height * 0.4),
              child: SingleChildScrollView(
                child: Column(
                  children: existingPlayers.map((player) {
                    final avatarIndex = (player['avatarIndex'] as int).clamp(0, AvatarData.avatars.length - 1);
                    final avatar = AvatarData.avatars[avatarIndex];
                    final average = (player['average'] as num?)?.toDouble() ?? 0.0;
                    final gamesPlayed = player['gamesPlayed'] as int? ?? 0;

                    return Container(
                      margin: EdgeInsets.only(bottom: pad * 0.5),
                      padding: EdgeInsets.all(pad * 0.7),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white.withOpacity(0.05) : Colors.grey.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark ? Colors.white.withOpacity(0.1) : Colors.grey.withOpacity(0.15),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          // Avatar
                          Container(
                            width: avatarSize,
                            height: avatarSize,
                            decoration: BoxDecoration(
                              color: avatar.color.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(avatarSize * 0.3),
                              border: Border.all(color: avatar.color, width: 2),
                            ),
                            child: Icon(avatar.icon, color: avatar.color, size: avatarSize * 0.5),
                          ),
                          SizedBox(width: pad * 0.6),
                          // Name & Stats
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  player['name'] as String,
                                  style: TextStyle(
                                    color: textDark,
                                    fontSize: bodySize * 1.1,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Row(
                                  children: [
                                    _StatBadge(
                                      icon: Icons.analytics_outlined,
                                      label: 'Ø ${average.toStringAsFixed(1)}',
                                      color: primary,
                                      size: bodySize * 0.85,
                                    ),
                                    SizedBox(width: pad * 0.4),
                                    _StatBadge(
                                      icon: Icons.sports_score_outlined,
                                      label: '$gamesPlayed Spiele',
                                      color: secondary,
                                      size: bodySize * 0.85,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          // Check Icon
                          Icon(
                            Icons.check_circle,
                            color: secondary,
                            size: iconSize * 0.9,
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),

            SizedBox(height: pad * 0.5),

            // Info Text
            Container(
              padding: EdgeInsets.all(pad * 0.6),
              decoration: BoxDecoration(
                color: primary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: primary.withOpacity(0.2), width: 1),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: primary, size: iconSize * 0.8),
                  SizedBox(width: pad * 0.4),
                  Expanded(
                    child: Text(
                      'Der neue Average wird zu den bestehenden Statistiken hinzugefügt.',
                      style: TextStyle(
                        color: primary,
                        fontSize: bodySize * 0.9,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            SizedBox(height: pad),

            // Buttons
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.symmetric(vertical: pad * 0.7),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: textMedium.withOpacity(0.3), width: 1.5),
                      ),
                    ),
                    child: Text(
                      'Abbrechen',
                      style: TextStyle(
                        color: textMedium,
                        fontSize: bodySize,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                SizedBox(width: pad * 0.5),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: secondary,
                      foregroundColor: Colors.white,
                      padding: EdgeInsets.symmetric(vertical: pad * 0.7),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 0,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.play_arrow_rounded, size: iconSize * 0.9),
                        SizedBox(width: pad * 0.3),
                        Text(
                          'Weiterspielen',
                          style: TextStyle(
                            fontSize: bodySize,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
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

// ============ STAT BADGE ============
class _StatBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final double size;

  const _StatBadge({
    required this.icon,
    required this.label,
    required this.color,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: size * 0.6, vertical: size * 0.25),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: size * 1.1),
          SizedBox(width: size * 0.3),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: size,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ============ AVATAR PICKER DIALOG ============
class _AvatarPickerDialog extends StatelessWidget {
  final int currentIndex;
  final Function(int) onSelect;

  const _AvatarPickerDialog({required this.currentIndex, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1E2433) : theme.colorScheme.surface;
    final textDark = theme.colorScheme.onSurface;
    final textMedium = theme.colorScheme.onSurface.withOpacity(0.7);
    final primary = theme.colorScheme.primary;

    final size = MediaQuery.of(context).size;
    final s = (size.width / 450).clamp(0.7, 1.2);
    final pad = (14 * s).clamp(10.0, 20.0);
    final avatarSize = (42 * s).clamp(32.0, 54.0);
    final titleSize = (18 * s).clamp(14.0, 22.0);
    final radius = (14 * s).clamp(10.0, 18.0);

    return Dialog(
      backgroundColor: cardBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
      child: Container(
        constraints: BoxConstraints(maxWidth: 320 * s),
        padding: EdgeInsets.all(pad),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(Icons.face, color: primary, size: titleSize * 1.1),
                SizedBox(width: pad * 0.5),
                Text('Avatar wählen', style: TextStyle(fontSize: titleSize, fontWeight: FontWeight.w700, color: textDark)),
                const Spacer(),
                GestureDetector(onTap: () => Navigator.pop(context), child: Icon(Icons.close, color: textMedium, size: titleSize)),
              ],
            ),
            SizedBox(height: pad),
            Wrap(
              spacing: pad * 0.5,
              runSpacing: pad * 0.5,
              children: List.generate(AvatarData.avatars.length, (i) {
                final avatar = AvatarData.avatars[i];
                final isSelected = i == currentIndex;
                return GestureDetector(
                  onTap: () => onSelect(i),
                  child: Container(
                    width: avatarSize,
                    height: avatarSize,
                    decoration: BoxDecoration(
                      color: avatar.color.withOpacity(isSelected ? 0.25 : 0.1),
                      borderRadius: BorderRadius.circular(avatarSize * 0.25),
                      border: Border.all(color: isSelected ? avatar.color : Colors.transparent, width: 2.5),
                    ),
                    child: Icon(avatar.icon, color: avatar.color, size: avatarSize * 0.5),
                  ),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}

// ============ MOBILE CARD PAGER ============
class _MobileCardPager extends StatefulWidget {
  final Widget modeCard;
  final Widget playersCard;
  final double dotSize;
  final double dotGap;
  final Color primary;
  final Color textLight;

  const _MobileCardPager({
    required this.modeCard,
    required this.playersCard,
    required this.dotSize,
    required this.dotGap,
    required this.primary,
    required this.textLight,
  });

  @override
  State<_MobileCardPager> createState() => _MobileCardPagerState();
}

class _MobileCardPagerState extends State<_MobileCardPager> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: PageView(
            controller: _pageController,
            onPageChanged: (index) => setState(() => _currentPage = index),
            children: [widget.modeCard, widget.playersCard],
          ),
        ),
        SizedBox(height: widget.dotGap),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(2, (index) {
            final isActive = index == _currentPage;
            return GestureDetector(
              onTap: () => _pageController.animateToPage(index, duration: const Duration(milliseconds: 300), curve: Curves.easeInOut),
              child: Container(
                margin: EdgeInsets.symmetric(horizontal: widget.dotGap * 0.5),
                width: isActive ? widget.dotSize * 2.5 : widget.dotSize,
                height: widget.dotSize,
                decoration: BoxDecoration(
                  color: isActive ? widget.primary : widget.textLight.withOpacity(0.3),
                  borderRadius: BorderRadius.circular(widget.dotSize / 2),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}