import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:shared_preferences/shared_preferences.dart';

import '../api/score_api.dart' show ScoreApi, todayISO;
import '../main.dart';  // fuer globalWsClient
import '../widgets/app_menu.dart';  // NEU
import 'models.dart';

/// ---------------------------
/// Brand Design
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
  static const buttonColor1 = Color(0xFFDAAA47);
  static const buttonColor2 = Color(0xFFD39521);
}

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
    // 1. Roster-Daten für WebSocket vorbereiten
    final rosterData = players.map((p) => {
      'id': p.id,
      'name': p.name,
      'avatar_index': p.avatarIndex,
    }).toList();

    // 2. Roster an Server senden (damit der Server die Daten hat)
    await globalWsClient?.sendRoster(
      rosterData,
      startingScore: settings.points,
      checkout: settings.checkout,
      bestOfSets: settings.bestOfSets,
      legsPerSet: settings.legsPerSet,
    );

    // 3. Navigate mit args senden (damit andere Clients die Daten bekommen)
    globalWsClient?.sendNavigate('/game', {
      'settings': {
        'startingScore': settings.points,
        'checkout': settings.checkout,
        'bestOfSets': settings.bestOfSets,
        'legsPerSet': settings.legsPerSet,
      },
      'players': rosterData,
    });

    // 4. Lokal navigieren
    if (!mounted) return;
    Navigator.of(context).pushNamed('/game', arguments: {'settings': settings, 'players': players});
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final h = mq.size.height - mq.padding.top - mq.padding.bottom;
    final w = mq.size.width - mq.padding.left - mq.padding.right;

    // Handy im Querformat erkennen (Touch + Querformat + kleine Höhe)
    final isLandscape = w > h;
    final isTouchDevice = kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android);
    final isPhoneLandscape = isTouchDevice && isLandscape && h < 500;

    if (h < 250 || isPhoneLandscape) {
      return Scaffold(
        backgroundColor: Brand.bg,
        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.screen_rotation_rounded, size: 48, color: Brand.primary),
                const SizedBox(height: 16),
                Text('Bitte drehen', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Brand.textDark)),
                const SizedBox(height: 8),
                Text('Für eine bessere Ansicht', style: TextStyle(fontSize: 14, color: Brand.textMedium)),
              ],
            ),
          ),
        ),
      );
    }

    if (_loading) {
      return const Scaffold(backgroundColor: Brand.bg, body: Center(child: CircularProgressIndicator()));
    }

    // ============ EXTREME SCALES ============
    final hs = (h / 700).clamp(0.3, 2.0);
    final ws = (w / 450).clamp(0.3, 1.8);
    final s = (hs * 0.7 + ws * 0.3).clamp(0.3, 2.0);

    // ============ DEVICE CATEGORIES ============
    final isPhone = w < 600;
    final isTablet = w >= 600 && w < 1000;
    final isDesktop = w >= 1000;
    final isLandscapePhone = w >= 600 && w < 900 && h < 500;

    final pad = (18 * s).clamp(4.0, 42.0);
    final gap = (16 * s).clamp(3.0, 40.0);
    final iconSize = (24 * s).clamp(10.0, 50.0);
    final iconPad = (10 * s).clamp(3.0, 22.0);
    final titleSize = (22 * s).clamp(9.0, 46.0);
    final labelSize = (15 * s).clamp(7.0, 30.0);

    // Buttons: Handy größer, Desktop mehr Platz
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

    // Wide = nebeneinander bei Desktop/Laptop ODER Touch-Gerät im Querformat
    final isWide = isTouchDevice
        ? (isLandscape && h >= 400)    // Touch: nur Querformat nebeneinander
        : (w >= 900 && h >= 500);      // Desktop: normale Größen-Check

    return Scaffold(
      backgroundColor: Brand.bg,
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
                        gradient: const LinearGradient(colors: [Brand.primary, Brand.primaryLight]),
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
                          Text('Neues Spiel', style: TextStyle(fontSize: titleSize, fontWeight: FontWeight.w800, color: Brand.textDark)),
                          Text('Konfiguriere dein Dart-Spiel', style: TextStyle(fontSize: labelSize * 0.85, color: Brand.textMedium)),
                        ],
                      ),
                    ),
                    // ===== MENÜ BUTTON - JETZT MIT AppMenu =====
                    GestureDetector(
                      onTap: () => AppMenu.show(context, currentRoute: '/players'),
                      child: Container(
                        padding: EdgeInsets.all(iconPad * 0.8),
                        decoration: BoxDecoration(
                          color: Brand.cardBg,
                          borderRadius: BorderRadius.circular(iconPad + 2),
                          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 8, offset: const Offset(0, 2))],
                        ),
                        child: Icon(Icons.menu_rounded, color: Brand.textDark, size: iconSize),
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
                    Expanded(child: _buildModeCard(pad, radius, iconSize, iconPad, titleSize, labelSize, optionFont, optionH, optionV, optionGap, gap)),
                    SizedBox(width: gap),
                    Expanded(child: _buildPlayersCard(pad, radius, iconSize, iconPad, titleSize, labelSize, inputFont, inputH, inputV, inputGap, avatarSize)),
                  ],
                )
                    : _MobileCardPager(
                  modeCard: _buildModeCard(pad, radius, iconSize, iconPad, titleSize, labelSize, optionFont, optionH, optionV, optionGap, gap),
                  playersCard: _buildPlayersCard(pad, radius, iconSize, iconPad, titleSize, labelSize, inputFont, inputH, inputV, inputGap, avatarSize),
                  dotSize: (8 * s).clamp(6.0, 12.0),
                  dotGap: gap * 0.5,
                ),
              ),
              SizedBox(height: gap),
              SizedBox(
                width: double.infinity,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(radius),
                    gradient: _canStart ? const LinearGradient(colors: [Brand.primary, Brand.primaryLight]) : null,
                    color: _canStart ? null : Colors.grey.shade300,
                    boxShadow: _canStart ? [BoxShadow(color: Brand.primary.withOpacity(0.3), blurRadius: 14, offset: const Offset(0, 5))] : null,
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
  Widget _buildModeCard(double pad, double radius, double iconSize, double iconPad, double titleSize, double labelSize, double optionFont, double optionH, double optionV, double optionGap, double sectionGap) {
    return Container(
      padding: EdgeInsets.all(pad * 0.8),
      decoration: BoxDecoration(
        color: Brand.cardBg,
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
                decoration: BoxDecoration(gradient: const LinearGradient(colors: [Brand.buttonColor1, Brand.buttonColor2]), borderRadius: BorderRadius.circular(iconPad + 3)),
                child: Icon(Icons.settings_rounded, color: Colors.white, size: iconSize),
              ),
              SizedBox(width: iconPad + 2),
              Text('Spielmodus', style: TextStyle(color: Brand.textDark, fontSize: titleSize, fontWeight: FontWeight.w700)),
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
                      _buildOptionSection('Punktzahl', _pointOptions.map((p) => '$p').toList(), _pointOptions.indexOf(_points), (i) => setState(() => _points = _pointOptions[i]), labelSize, optionFont, optionH, optionV, optionGap),
                      _buildOptionSection('Checkout-Regel', _outOptions, _outOptions.indexOf(_outRule), (i) => setState(() => _outRule = _outOptions[i]), labelSize, optionFont, optionH, optionV, optionGap),
                      _buildOptionSection('Spielsätze (Best-of)', _setsOptions.map((s) => '$s').toList(), _setsOptions.indexOf(_bestOfSets), (i) => setState(() => _bestOfSets = _setsOptions[i]), labelSize, optionFont, optionH, optionV, optionGap),
                      _buildOptionSection('Legs pro Satz (Best-of)', _legsPerSetOptions.map((l) => '$l').toList(), _legsPerSetOptions.indexOf(_bestOfLegsPerSet), (i) => setState(() => _bestOfLegsPerSet = _legsPerSetOptions[i]), labelSize, optionFont, optionH, optionV, optionGap),
                    ],
                  );
                } else {
                  return SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildOptionSection('Punktzahl', _pointOptions.map((p) => '$p').toList(), _pointOptions.indexOf(_points), (i) => setState(() => _points = _pointOptions[i]), labelSize, optionFont, optionH, optionV, optionGap),
                        SizedBox(height: sectionGap * 0.5),
                        _buildOptionSection('Checkout-Regel', _outOptions, _outOptions.indexOf(_outRule), (i) => setState(() => _outRule = _outOptions[i]), labelSize, optionFont, optionH, optionV, optionGap),
                        SizedBox(height: sectionGap * 0.5),
                        _buildOptionSection('Spielsätze (Best-of)', _setsOptions.map((s) => '$s').toList(), _setsOptions.indexOf(_bestOfSets), (i) => setState(() => _bestOfSets = _setsOptions[i]), labelSize, optionFont, optionH, optionV, optionGap),
                        SizedBox(height: sectionGap * 0.5),
                        _buildOptionSection('Legs pro Satz (Best-of)', _legsPerSetOptions.map((l) => '$l').toList(), _legsPerSetOptions.indexOf(_bestOfLegsPerSet), (i) => setState(() => _bestOfLegsPerSet = _legsPerSetOptions[i]), labelSize, optionFont, optionH, optionV, optionGap),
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

  Widget _buildOptionSection(String label, List<String> options, int selected, Function(int) onSelect, double labelSize, double optionFont, double hPad, double vPad, double gap) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: TextStyle(color: Brand.textMedium, fontSize: labelSize, fontWeight: FontWeight.w600)),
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
                  gradient: sel ? const LinearGradient(colors: [Brand.buttonColor1, Brand.buttonColor2]) : null,
                  color: sel ? null : Brand.bg,
                  borderRadius: BorderRadius.circular(vPad + 4),
                  border: Border.all(color: sel ? Colors.transparent : Brand.textLight.withOpacity(0.3), width: 1.5),
                ),
                child: Text(e.value, style: TextStyle(color: sel ? Colors.white : Brand.textDark, fontSize: optionFont, fontWeight: FontWeight.w600)),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  // ============ PLAYERS CARD ============
  Widget _buildPlayersCard(double pad, double radius, double iconSize, double iconPad, double titleSize, double labelSize, double inputFont, double inputH, double inputV, double inputGap, double avatarSize) {
    final canAdd = _ctrls.length < _maxPlayers;
    return Container(
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(
        color: Brand.cardBg,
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
                    decoration: BoxDecoration(color: Brand.secondary, borderRadius: BorderRadius.circular(iconPad + 3)),
                    child: Icon(Icons.people_rounded, color: Colors.white, size: iconSize),
                  ),
                  SizedBox(width: iconPad + 4),
                  Text('Spieler', style: TextStyle(color: Brand.textDark, fontSize: titleSize, fontWeight: FontWeight.w700)),
                ],
              ),
              GestureDetector(
                onTap: canAdd ? _addPlayer : null,
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: iconPad + 2, vertical: iconPad * 0.6),
                  decoration: BoxDecoration(color: canAdd ? Brand.primary.withOpacity(0.1) : Colors.transparent, borderRadius: BorderRadius.circular(iconPad)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add, size: iconSize * 0.85, color: canAdd ? Brand.primary : Brand.textLight),
                      SizedBox(width: 4),
                      Text('Neu', style: TextStyle(color: canAdd ? Brand.primary : Brand.textLight, fontSize: labelSize, fontWeight: FontWeight.w600)),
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
                      child: _buildPlayerInput(i, inputFont, inputH, inputV, iconSize, avatarSize),
                    )),
                  );
                } else {
                  return SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.start,
                      children: List.generate(_ctrls.length, (i) => Padding(
                        padding: EdgeInsets.only(bottom: i < _ctrls.length - 1 ? inputGap : 0),
                        child: _buildPlayerInput(i, inputFont, inputH, inputV, iconSize, avatarSize),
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

  Widget _buildPlayerInput(int index, double fontSize, double padH, double padV, double iconSize, double avatarSize) {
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
            style: TextStyle(color: Brand.textDark, fontSize: fontSize, fontWeight: FontWeight.w500),
            decoration: InputDecoration(
              hintText: 'Spieler ${index + 1}',
              hintStyle: TextStyle(color: Brand.textLight, fontSize: fontSize),
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
              filled: true,
              fillColor: dup ? Colors.red.withOpacity(0.08) : Brand.bg,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(rad), borderSide: BorderSide.none),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(rad), borderSide: BorderSide(color: dup ? Colors.red.shade300 : Brand.textLight.withOpacity(0.2), width: 1.5)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(rad), borderSide: BorderSide(color: dup ? Colors.red : Brand.primary, width: 2)),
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
            child: Icon(Icons.close, size: iconSize * 0.8, color: _ctrls.length > 1 ? Colors.red.shade400 : Brand.textLight),
          ),
        ),
      ],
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
    final size = MediaQuery.of(context).size;
    final s = (size.width / 450).clamp(0.7, 1.2);
    final pad = (14 * s).clamp(10.0, 20.0);
    final avatarSize = (42 * s).clamp(32.0, 54.0);
    final titleSize = (18 * s).clamp(14.0, 22.0);
    final radius = (14 * s).clamp(10.0, 18.0);

    return Dialog(
      backgroundColor: Brand.cardBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
      child: Container(
        constraints: BoxConstraints(maxWidth: 320 * s),
        padding: EdgeInsets.all(pad),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(Icons.face, color: Brand.primary, size: titleSize * 1.1),
                SizedBox(width: pad * 0.5),
                Text('Avatar wählen', style: TextStyle(fontSize: titleSize, fontWeight: FontWeight.w700, color: Brand.textDark)),
                const Spacer(),
                GestureDetector(onTap: () => Navigator.pop(context), child: Icon(Icons.close, color: Brand.textMedium, size: titleSize)),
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

  const _MobileCardPager({required this.modeCard, required this.playersCard, required this.dotSize, required this.dotGap});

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
                decoration: BoxDecoration(color: isActive ? Brand.primary : Brand.textLight.withOpacity(0.3), borderRadius: BorderRadius.circular(widget.dotSize / 2)),
              ),
            );
          }),
        ),
      ],
    );
  }
}