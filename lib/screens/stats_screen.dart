import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:scorevision_flutterproject/api/score_api.dart' as api;
import 'package:scorevision_flutterproject/screens/players_screen.dart' show AvatarData;
import '../widgets/app_menu.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  final _api = api.ScoreApi();
  bool _loading = true;

  List<api.PlayerEntry> _players = [];
  Map<String, List<api.PlayerEntry>> _groupedPlayers = {};
  Map<String, int> _playerAvatars = {};
  List<String> _shownPlayerNames = [];
  final Set<String> _expandedPlayers = {};

  String _sortBy = 'score'; // 'score' = modus-abhängig, 'name', 'date'
  bool _sortAsc = false;
  int _displayedCount = 20;
  final _scrollController = ScrollController();
  bool _isLoadingMore = false;

  // Spielmodus-Filter – kein "Alle Modi", nur einzelne Modi
  String _selectedGameMode = '';
  List<String> _availableGameModes = [];

  @override
  void initState() {
    super.initState();
    _load();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  void _loadMore() {
    if (_isLoadingMore || _displayedCount >= _shownPlayerNames.length) return;
    setState(() => _isLoadingMore = true);
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) {
        setState(() {
          _displayedCount = (_displayedCount + 20).clamp(0, _shownPlayerNames.length);
          _isLoadingMore = false;
        });
      }
    });
  }

  Future<void> _load() async {
    try {
      final data = await _api.fetchPlayers();
      _players = data;
      _extractAvailableGameModes();
      _extractAvatars();
      _groupPlayersByName();
      _apply();
    } catch (e) {
      // Fehler wird ignoriert
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _extractAvailableGameModes() {
    final modes = <String>{};
    for (final player in _players) {
      final mode = player.gameMode;
      if (mode != null && mode.isNotEmpty) {
        modes.add(mode);
      }
    }
    // Sortierung: x01, shanghai, bestof9
    const order = ['x01', 'shanghai', 'bestof9'];
    _availableGameModes = modes.toList()..sort((a, b) {
      final ia = order.indexOf(a);
      final ib = order.indexOf(b);
      return (ia == -1 ? 99 : ia).compareTo(ib == -1 ? 99 : ib);
    });
    // Default: erster verfügbarer Modus
    if (_selectedGameMode.isEmpty && _availableGameModes.isNotEmpty) {
      _selectedGameMode = _availableGameModes.first;
    }
    // Falls aktueller Modus nicht mehr verfügbar
    if (!_availableGameModes.contains(_selectedGameMode) && _availableGameModes.isNotEmpty) {
      _selectedGameMode = _availableGameModes.first;
    }
  }

  void _groupPlayersByName() {
    _groupedPlayers.clear();

    final filteredPlayers = _players.where((p) => p.gameMode == _selectedGameMode).toList();

    for (final player in filteredPlayers) {
      if (!_groupedPlayers.containsKey(player.name)) {
        _groupedPlayers[player.name] = [];
      }
      _groupedPlayers[player.name]!.add(player);
    }

    for (final entries in _groupedPlayers.values) {
      entries.sort((a, b) => b.date.compareTo(a.date));
    }
  }

  void _extractAvatars() {
    _playerAvatars.clear();
    for (final player in _players) {
      if (!_playerAvatars.containsKey(player.name)) {
        _playerAvatars[player.name] = player.avatarIndex ?? 0;
      }
    }
  }

  void _apply() {
    if (!mounted) return;
    setState(() {
      _shownPlayerNames = _groupedPlayers.keys.toList();
      _sortPlayerNames(_groupedPlayers);
      _displayedCount = 20;
      _expandedPlayers.clear();
    });
  }

  void _sortPlayerNames(Map<String, List<api.PlayerEntry>> groups) {
    if (_sortBy == 'name') {
      _shownPlayerNames.sort((a, b) => _sortAsc ? a.compareTo(b) : b.compareTo(a));
    } else if (_sortBy == 'score') {
      _shownPlayerNames.sort((a, b) {
        final valA = _getPrimaryStatForPlayer(groups[a]!);
        final valB = _getPrimaryStatForPlayer(groups[b]!);
        return _sortAsc ? valA.compareTo(valB) : valB.compareTo(valA);
      });
    } else if (_sortBy == 'date') {
      _shownPlayerNames.sort((a, b) {
        final dateA = groups[a]!.first.date;
        final dateB = groups[b]!.first.date;
        return _sortAsc ? dateA.compareTo(dateB) : dateB.compareTo(dateA);
      });
    }
  }

  /// Effektiver Score für Shanghai/Best of 9: totalScore bevorzugt, Fallback auf average (Altdaten)
  static double _effectiveScore(api.PlayerEntry s) {
    return s.totalScore?.toDouble() ?? s.average ?? 0;
  }

  /// Gibt den primären Wert für Sortierung zurück (modus-abhängig)
  double _getPrimaryStatForPlayer(List<api.PlayerEntry> scores) {
    if (scores.isEmpty) return 0;

    if (_selectedGameMode == 'x01') {
      final avgs = scores.where((s) => s.average != null).map((s) => s.average!);
      if (avgs.isEmpty) return 0;
      return avgs.reduce((a, b) => a + b) / avgs.length;
    } else if (_selectedGameMode == 'shanghai') {
      final vals = scores.map(_effectiveScore).where((v) => v > 0);
      if (vals.isEmpty) return 0;
      return vals.reduce((a, b) => a > b ? a : b);
    } else if (_selectedGameMode == 'bestof9') {
      final vals = scores.map(_effectiveScore).where((v) => v > 0);
      if (vals.isEmpty) return 0;
      return vals.reduce((a, b) => a + b) / vals.length;
    }
    return 0;
  }

  /// Berechnet die Anzeige-Statistik für einen Spieler
  _DisplayStat _getDisplayStatForPlayer(List<api.PlayerEntry> scores) {
    if (scores.isEmpty) return _DisplayStat(value: 0, label: 'Ø', suffix: '');

    if (_selectedGameMode == 'x01') {
      final avgs = scores.where((s) => s.average != null).map((s) => s.average!);
      if (avgs.isEmpty) return _DisplayStat(value: 0, label: 'Ø', suffix: '');
      return _DisplayStat(value: avgs.reduce((a, b) => a + b) / avgs.length, label: 'Ø', suffix: '');
    } else if (_selectedGameMode == 'shanghai') {
      final vals = scores.map(_effectiveScore).toList();
      final shanghaiCount = scores.where((s) => s.shanghaiHit).length;
      if (vals.every((v) => v == 0)) return _DisplayStat(value: 0, label: '⬆', suffix: ' Pkt', shanghaiHits: shanghaiCount);
      final best = vals.reduce((a, b) => a > b ? a : b);
      return _DisplayStat(value: best, label: '⬆', suffix: ' Pkt', shanghaiHits: shanghaiCount);
    } else if (_selectedGameMode == 'bestof9') {
      final vals = scores.map(_effectiveScore).where((v) => v > 0).toList();
      if (vals.isEmpty) return _DisplayStat(value: 0, label: 'Ø', suffix: ' Pkt');
      return _DisplayStat(value: vals.reduce((a, b) => a + b) / vals.length, label: 'Ø', suffix: ' Pkt');
    }
    return _DisplayStat(value: 0, label: 'Ø', suffix: '');
  }

  void _toggleSort(String field) {
    setState(() {
      if (_sortBy == field) {
        _sortAsc = !_sortAsc;
      } else {
        _sortBy = field;
        _sortAsc = false;
      }
      _sortPlayerNames(_groupedPlayers);
    });
  }

  void _changeGameMode(String mode) {
    if (_selectedGameMode == mode) return;
    setState(() {
      _selectedGameMode = mode;
      _groupPlayersByName();
      _apply();
    });
  }

  String _getGameModeDisplayName(String mode) {
    if (mode == 'x01') return 'X01';
    if (mode == 'shanghai') return 'Shanghai';
    if (mode == 'bestof9') return 'Best of 9';
    return mode.toUpperCase();
  }

  IconData _getGameModeIcon(String mode) {
    if (mode == 'x01') return Icons.gps_fixed_rounded;
    if (mode == 'shanghai') return Icons.auto_awesome_rounded;
    if (mode == 'bestof9') return Icons.filter_9_plus_rounded;
    return Icons.sports_score_rounded;
  }

  /// Farbe für einen bestimmten Spielmodus
  static Color getGameModeColor(String? mode) {
    if (mode == 'x01') return const Color(0xFFF59E0B);     // Amber/Gold
    if (mode == 'shanghai') return const Color(0xFF10B981); // Emerald
    if (mode == 'bestof9') return const Color(0xFF8B5CF6);  // Purple
    if (mode == null || mode.isEmpty) return const Color(0xFF94A3B8);
    return const Color(0xFF6366F1);
  }

  /// Sortier-Label je nach Modus
  String _getSortScoreLabel() {
    if (_selectedGameMode == 'x01') return 'Durchschnitt';
    if (_selectedGameMode == 'shanghai') return 'Bestes Ergebnis';
    if (_selectedGameMode == 'bestof9') return 'Ø Punkte';
    return 'Wertung';
  }

  /// Berechnet Stats pro Spielmodus für einen Spieler
  Map<String, _ModeStats> _getModeStatsForPlayer(String playerName) {
    final allGames = _players.where((p) => p.name == playerName).toList();

    final modeMap = <String, _ModeStats>{};
    for (final game in allGames) {
      final mode = game.gameMode ?? 'x01';
      if (!modeMap.containsKey(mode)) {
        modeMap[mode] = _ModeStats(mode: mode, totalAvg: 0, totalScore: 0, count: 0, shanghaiHits: 0);
      }
      final prev = modeMap[mode]!;
      final effectiveScoreVal = _effectiveScore(game);
      modeMap[mode] = _ModeStats(
        mode: mode,
        totalAvg: prev.totalAvg + (game.average ?? 0),
        totalScore: prev.totalScore + effectiveScoreVal.round(),
        count: prev.count + 1,
        shanghaiHits: prev.shanghaiHits + (game.shanghaiHit ? 1 : 0),
      );
    }
    return modeMap;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final bgColor = theme.scaffoldBackgroundColor;
    final cardBg = colorScheme.surface;
    final textDark = colorScheme.onSurface;
    final textMedium = colorScheme.onSurface.withOpacity(0.7);
    final textLight = colorScheme.onSurface.withOpacity(0.5);
    final primary = colorScheme.primary;
    final secondary = colorScheme.secondary;
    final accent = colorScheme.tertiary;

    final mq = MediaQuery.of(context);
    final h = mq.size.height - mq.padding.top - mq.padding.bottom;
    final w = mq.size.width - mq.padding.left - mq.padding.right;

    final isLandscape = w > h;
    final isTouchDevice = kIsWeb && (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);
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
      return Scaffold(
        backgroundColor: bgColor,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: primary),
              const SizedBox(height: 16),
              Text('Lade Statistiken...', style: TextStyle(color: textMedium)),
            ],
          ),
        ),
      );
    }

    final hs = (h / 700).clamp(0.3, 2.0);
    final ws = (w / 450).clamp(0.3, 1.8);
    final s = (hs * 0.7 + ws * 0.3).clamp(0.3, 2.0);

    final pad = (18 * s).clamp(8.0, 42.0);
    final gap = (16 * s).clamp(6.0, 40.0);
    final iconSize = (24 * s).clamp(14.0, 50.0);
    final iconPad = (10 * s).clamp(5.0, 22.0);
    final titleSize = (22 * s).clamp(14.0, 46.0);
    final labelSize = (15 * s).clamp(10.0, 30.0);
    final radius = (18 * s).clamp(8.0, 38.0);
    final cardPad = (16 * s).clamp(10.0, 32.0);

    return Scaffold(
      backgroundColor: bgColor,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(pad, pad * 0.5, pad, pad),
          child: Column(
            children: [
              // Header
              Padding(
                padding: EdgeInsets.only(bottom: pad * 0.5),
                child: Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(iconPad),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Color(0xFF6366F1), Color(0xFF818CF8)]),
                        borderRadius: BorderRadius.circular(iconPad + 4),
                      ),
                      child: Icon(Icons.insights_rounded, color: Colors.white, size: iconSize),
                    ),
                    SizedBox(width: gap * 0.8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Statistiken', style: TextStyle(fontSize: titleSize, fontWeight: FontWeight.w800, color: textDark)),
                          Text('Rangliste & Fortschritt', style: TextStyle(fontSize: labelSize * 0.85, color: textMedium)),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: () => _showSortSheet(context, s, bgColor, cardBg, textDark, textMedium, textLight, primary, secondary, accent),
                      child: Container(
                        padding: EdgeInsets.all(iconPad * 0.8),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(iconPad + 2),
                          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 8, offset: const Offset(0, 2))],
                        ),
                        child: Icon(Icons.sort_rounded, color: textDark, size: iconSize),
                      ),
                    ),
                    SizedBox(width: gap * 0.5),
                    GestureDetector(
                      onTap: () => _showHelpDialog(context, s),
                      child: Container(
                        padding: EdgeInsets.all(iconPad * 0.8),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(iconPad + 2),
                          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 8, offset: const Offset(0, 2))],
                        ),
                        child: Icon(Icons.help_outline_rounded, color: textDark, size: iconSize),
                      ),
                    ),
                    SizedBox(width: gap * 0.5),
                    GestureDetector(
                      onTap: () => AppMenu.show(context, currentRoute: '/stats'),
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

              // Spielmodus-Filter
              if (_availableGameModes.isNotEmpty) ...[
                Container(
                  margin: EdgeInsets.only(bottom: gap * 0.8),
                  padding: EdgeInsets.symmetric(horizontal: cardPad * 0.6, vertical: cardPad * 0.5),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(radius),
                    boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 10, offset: const Offset(0, 3))],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: _availableGameModes.map((mode) => _buildGameModeChip(mode, s, textDark, textMedium, primary, cardBg, bgColor)).toList(),
                  ),
                ),
              ],

              // Content
              Expanded(
                child: Container(
                  padding: EdgeInsets.all(cardPad),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(radius),
                    boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 14, offset: const Offset(0, 5))],
                  ),
                  child: _shownPlayerNames.isEmpty
                      ? _buildEmptyState(iconSize, labelSize, textDark, textMedium, textLight)
                      : ListView.separated(
                    controller: _scrollController,
                    itemCount: _displayedCount.clamp(0, _shownPlayerNames.length) + (_isLoadingMore ? 1 : 0),
                    separatorBuilder: (_, __) => SizedBox(height: gap * 0.8),
                    itemBuilder: (context, i) {
                      if (i >= _shownPlayerNames.length) {
                        return Center(child: Padding(padding: EdgeInsets.all(cardPad), child: CircularProgressIndicator(color: primary, strokeWidth: 2)));
                      }
                      final playerName = _shownPlayerNames[i];
                      final scores = _groupedPlayers[playerName]!;
                      final avatarIndex = _playerAvatars[playerName] ?? (i % 12);
                      final isExpanded = _expandedPlayers.contains(playerName);
                      final displayStat = _getDisplayStatForPlayer(scores);
                      final modeStats = _getModeStatsForPlayer(playerName);

                      return _PlayerCard(
                        rank: i + 1,
                        playerName: playerName,
                        scores: scores,
                        avatarIndex: avatarIndex,
                        displayStat: displayStat,
                        isExpanded: isExpanded,
                        scale: s,
                        textDark: textDark,
                        textMedium: textMedium,
                        textLight: textLight,
                        primary: primary,
                        bgColor: bgColor,
                        cardBg: cardBg,
                        gameMode: _selectedGameMode,
                        modeStats: modeStats,
                        showModeBreakdown: false,
                        onTap: () {
                          setState(() {
                            if (isExpanded) {
                              _expandedPlayers.remove(playerName);
                            } else {
                              _expandedPlayers.add(playerName);
                            }
                          });
                        },
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGameModeChip(String mode, double s, Color textDark, Color textMedium, Color primary, Color cardBg, Color bgColor) {
    final isSelected = _selectedGameMode == mode;
    final pad = (12 * s).clamp(8.0, 20.0);
    final fontSize = (13 * s).clamp(10.0, 18.0);
    final iconSize = (18 * s).clamp(14.0, 24.0);

    final chipColor = getGameModeColor(mode);

    final count = _players.where((p) => p.gameMode == mode).length;

    return Padding(
      padding: EdgeInsets.only(right: pad * 0.6),
      child: GestureDetector(
        onTap: () => _changeGameMode(mode),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: EdgeInsets.symmetric(horizontal: pad, vertical: pad * 0.6),
          decoration: BoxDecoration(
            color: isSelected ? chipColor : cardBg,
            borderRadius: BorderRadius.circular(pad + 4),
            border: Border.all(
              color: isSelected ? chipColor : textMedium.withOpacity(0.2),
              width: isSelected ? 2 : 1.5,
            ),
            boxShadow: isSelected
                ? [BoxShadow(color: chipColor.withOpacity(0.3), blurRadius: 8, offset: const Offset(0, 2))]
                : [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 4, offset: const Offset(0, 1))],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(_getGameModeIcon(mode), size: iconSize, color: isSelected ? Colors.white : textDark),
              SizedBox(width: pad * 0.4),
              Text(
                _getGameModeDisplayName(mode),
                style: TextStyle(color: isSelected ? Colors.white : textDark, fontSize: fontSize, fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600),
              ),
              SizedBox(width: pad * 0.3),
              Container(
                padding: EdgeInsets.symmetric(horizontal: pad * 0.4, vertical: pad * 0.15),
                decoration: BoxDecoration(
                  color: isSelected ? Colors.white.withOpacity(0.25) : chipColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(pad * 0.5),
                ),
                child: Text('$count', style: TextStyle(color: isSelected ? Colors.white : chipColor, fontSize: fontSize * 0.8, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(double iconSize, double labelSize, Color textDark, Color textMedium, Color textLight) {
    final modeText = _selectedGameMode.isEmpty
        ? 'Noch keine Spiele'
        : 'Keine ${_getGameModeDisplayName(_selectedGameMode)}-Spiele';

    final subText = _selectedGameMode.isEmpty
        ? 'Spiele ein paar Runden um\ndeine Statistiken zu sehen'
        : 'Spiele eine Runde ${_getGameModeDisplayName(_selectedGameMode)}\num Statistiken zu sehen';

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: EdgeInsets.all(iconSize),
            decoration: BoxDecoration(color: textLight.withOpacity(0.1), shape: BoxShape.circle),
            child: Icon(
              _selectedGameMode.isEmpty ? Icons.emoji_events_outlined : _getGameModeIcon(_selectedGameMode),
              size: iconSize * 2,
              color: textLight,
            ),
          ),
          SizedBox(height: iconSize),
          Text(modeText, style: TextStyle(color: textDark, fontSize: labelSize * 1.2, fontWeight: FontWeight.w700)),
          SizedBox(height: iconSize * 0.3),
          Text(subText, textAlign: TextAlign.center, style: TextStyle(color: textMedium, fontSize: labelSize * 0.9)),
        ],
      ),
    );
  }

  void _showSortSheet(BuildContext context, double s, Color bgColor, Color cardBg, Color textDark, Color textMedium, Color textLight, Color primary, Color secondary, Color accent) {
    final pad = (20 * s).clamp(14.0, 28.0);
    final radius = (24 * s).clamp(16.0, 32.0);
    final iconSize = (24 * s).clamp(18.0, 32.0);
    final iconPad = (10 * s).clamp(6.0, 16.0);
    final titleSize = (18 * s).clamp(14.0, 24.0);
    final labelSize = (14 * s).clamp(11.0, 18.0);

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        margin: EdgeInsets.all(pad * 0.8),
        decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(radius)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(margin: EdgeInsets.only(top: pad * 0.6), width: 40, height: 4, decoration: BoxDecoration(color: textLight.withOpacity(0.3), borderRadius: BorderRadius.circular(2))),
            Padding(
              padding: EdgeInsets.all(pad),
              child: Row(
                children: [
                  Container(padding: EdgeInsets.all(iconPad), decoration: BoxDecoration(color: primary.withOpacity(0.1), borderRadius: BorderRadius.circular(iconPad + 2)), child: Icon(Icons.sort_rounded, color: primary, size: iconSize)),
                  SizedBox(width: iconPad + 4),
                  Text('Sortieren', style: TextStyle(color: textDark, fontSize: titleSize, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            Divider(height: 1, color: textLight.withOpacity(0.2)),
            Padding(
              padding: EdgeInsets.all(pad * 0.8),
              child: Column(
                children: [
                  _buildSortOption(Icons.show_chart_rounded, _getSortScoreLabel(), 'score', accent, iconSize, iconPad, labelSize, textDark, textLight, bgColor),
                  SizedBox(height: pad * 0.4),
                  _buildSortOption(Icons.sort_by_alpha_rounded, 'Name', 'name', primary, iconSize, iconPad, labelSize, textDark, textLight, bgColor),
                  SizedBox(height: pad * 0.4),
                  _buildSortOption(Icons.calendar_today_rounded, 'Datum', 'date', secondary, iconSize, iconPad, labelSize, textDark, textLight, bgColor),
                ],
              ),
            ),
            SizedBox(height: pad * 0.5),
          ],
        ),
      ),
    );
  }

  Widget _buildSortOption(IconData icon, String title, String field, Color color, double iconSize, double iconPad, double fontSize, Color textDark, Color textLight, Color bgColor) {
    final isActive = _sortBy == field;
    return GestureDetector(
      onTap: () {
        _toggleSort(field);
        Navigator.pop(context);
      },
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: iconPad * 1.2, vertical: iconPad),
        decoration: BoxDecoration(
          color: isActive ? color.withOpacity(0.1) : bgColor,
          borderRadius: BorderRadius.circular(iconPad + 4),
          border: Border.all(color: isActive ? color.withOpacity(0.3) : Colors.transparent, width: 1.5),
        ),
        child: Row(
          children: [
            Container(padding: EdgeInsets.all(iconPad * 0.8), decoration: BoxDecoration(color: color.withOpacity(0.15), borderRadius: BorderRadius.circular(iconPad)), child: Icon(icon, color: color, size: iconSize * 0.9)),
            SizedBox(width: iconPad + 4),
            Expanded(child: Text(title, style: TextStyle(color: textDark, fontSize: fontSize, fontWeight: FontWeight.w600))),
            if (isActive) ...[Icon(_sortAsc ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, color: color, size: iconSize * 0.8), const SizedBox(width: 4)],
            Icon(Icons.chevron_right_rounded, color: textLight, size: iconSize),
          ],
        ),
      ),
    );
  }

  // ---- Hilfe-Dialog ----
  void _showHelpDialog(BuildContext context, double s) {
    final theme = Theme.of(context);
    final pad = (20 * s).clamp(14.0, 28.0);
    final titleSize = (22 * s).clamp(16.0, 28.0);
    final bodySize = (14 * s).clamp(11.0, 18.0);
    final iconSize = (24 * s).clamp(18.0, 32.0);
    final radius = (20 * s).clamp(14.0, 28.0);
    const accentColor = Color(0xFF6366F1);

    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: theme.cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
        child: Container(
          constraints: BoxConstraints(maxWidth: 500, maxHeight: MediaQuery.of(context).size.height * 0.85),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: EdgeInsets.all(pad),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF6366F1), Color(0xFF818CF8)]),
                  borderRadius: BorderRadius.only(topLeft: Radius.circular(radius), topRight: Radius.circular(radius)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.help_rounded, color: Colors.white, size: iconSize),
                    SizedBox(width: pad * 0.6),
                    Expanded(child: Text('Statistiken – Hilfe', style: TextStyle(color: Colors.white, fontSize: titleSize, fontWeight: FontWeight.w800))),
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Icon(Icons.close_rounded, color: Colors.white70, size: iconSize),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(pad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _helpSection('Spielmodi', Icons.sports_score_rounded, accentColor, bodySize, pad, theme),
                      _helpItem(Icons.gps_fixed_rounded, 'X01', 'Klassisches Darts – zähle von 501/301 runter auf 0. Statistik zeigt den Ø Average (Punkte pro 3 Darts).', const Color(0xFFF59E0B), iconSize, bodySize, pad, theme),
                      SizedBox(height: pad * 0.6),
                      _helpItem(Icons.auto_awesome_rounded, 'Shanghai', '20 Runden – jede Runde zählt nur die aktuelle Zahl. Statistik zeigt das beste Ergebnis.', const Color(0xFF10B981), iconSize, bodySize, pad, theme),
                      SizedBox(height: pad * 0.6),
                      _helpItem(Icons.filter_9_plus_rounded, 'Best of 9', '3 Runden mit je 3 Darts (9 gesamt). Jeder Treffer zählt. Statistik zeigt Ø Punkte.', const Color(0xFF8B5CF6), iconSize, bodySize, pad, theme),
                      SizedBox(height: pad),
                      _helpSection('Anzeige', Icons.bar_chart_rounded, accentColor, bodySize, pad, theme),
                      _helpItem(Icons.leaderboard_rounded, 'Rangliste', 'Spieler werden nach Wertung sortiert. Top 3 erhalten Gold, Silber & Bronze.', accentColor, iconSize, bodySize, pad, theme),
                      SizedBox(height: pad * 0.6),
                      _helpItem(Icons.show_chart_rounded, 'Fortschritt', 'Der Chart zeigt den Verlauf deiner Ergebnisse über alle Spiele hinweg.', accentColor, iconSize, bodySize, pad, theme),
                      SizedBox(height: pad * 0.6),
                      _helpItem(Icons.sort_rounded, 'Sortierung', 'Tippe auf das Filter-Icon um nach Wertung, Name oder Datum zu sortieren.', accentColor, iconSize, bodySize, pad, theme),
                      SizedBox(height: pad * 0.6),
                      _helpItem(Icons.emoji_events_rounded, 'Shanghai ⭐', 'Ein Shanghai (Single + Double + Triple in einer Runde) wird mit Stern markiert.', const Color(0xFFEF4444), iconSize, bodySize, pad, theme),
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

  Widget _helpSection(String title, IconData icon, Color color, double bodySize, double pad, ThemeData theme) {
    return Padding(
      padding: EdgeInsets.only(bottom: pad * 0.6),
      child: Row(
        children: [
          Icon(icon, color: color, size: bodySize * 1.2),
          SizedBox(width: pad * 0.3),
          Text(title, style: TextStyle(color: theme.colorScheme.onSurface, fontSize: bodySize * 1.15, fontWeight: FontWeight.w800, letterSpacing: 0.3)),
        ],
      ),
    );
  }

  Widget _helpItem(IconData icon, String title, String text, Color color, double iconSize, double bodySize, double pad, ThemeData theme) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: EdgeInsets.all(pad * 0.35),
          decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
          child: Icon(icon, color: color, size: iconSize * 0.8),
        ),
        SizedBox(width: pad * 0.5),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(color: theme.colorScheme.onSurface, fontSize: bodySize * 1.05, fontWeight: FontWeight.w700)),
              const SizedBox(height: 3),
              Text(text, style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontSize: bodySize * 0.95, height: 1.4)),
            ],
          ),
        ),
      ],
    );
  }
}

// ============================================================
// Hilfsobjekte
// ============================================================

class _DisplayStat {
  final double value;
  final String label;
  final String suffix;
  final int shanghaiHits;

  const _DisplayStat({required this.value, required this.label, this.suffix = '', this.shanghaiHits = 0});
}

class _ModeStats {
  final String mode;
  final double totalAvg;   // Summe der Averages (X01)
  final int totalScore;     // Summe der total_scores (Shanghai/Best of 9)
  final int count;
  final int shanghaiHits;

  const _ModeStats({required this.mode, required this.totalAvg, required this.totalScore, required this.count, this.shanghaiHits = 0});

  double get average => count > 0 ? totalAvg / count : 0;
  double get avgScore => count > 0 ? totalScore / count : 0;

  /// Gibt den passenden Anzeige-Wert zurück
  String get displayValue {
    if (mode == 'x01') return 'Ø ${average.toStringAsFixed(1)}';
    if (mode == 'shanghai') return '⬆ ${(count > 0 ? totalScore ~/ count : 0)} Pkt';
    return 'Ø ${avgScore.toStringAsFixed(0)} Pkt';
  }
}

// ============================================================
// Spieler-Karte
// ============================================================

class _PlayerCard extends StatelessWidget {
  final int rank;
  final String playerName;
  final List<api.PlayerEntry> scores;
  final int avatarIndex;
  final _DisplayStat displayStat;
  final bool isExpanded;
  final double scale;
  final Color textDark;
  final Color textMedium;
  final Color textLight;
  final Color primary;
  final Color bgColor;
  final Color cardBg;
  final String gameMode;
  final Map<String, _ModeStats> modeStats;
  final bool showModeBreakdown;
  final VoidCallback onTap;

  const _PlayerCard({
    required this.rank,
    required this.playerName,
    required this.scores,
    required this.avatarIndex,
    required this.displayStat,
    required this.isExpanded,
    required this.scale,
    required this.textDark,
    required this.textMedium,
    required this.textLight,
    required this.primary,
    required this.bgColor,
    required this.cardBg,
    required this.gameMode,
    required this.modeStats,
    required this.showModeBreakdown,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final avatar = AvatarData.avatars[avatarIndex.clamp(0, AvatarData.avatars.length - 1)];
    final isTop3 = rank <= 3;

    Color rankColor;
    IconData? rankIcon;
    if (rank == 1) {
      rankColor = const Color(0xFFFFD700);
      rankIcon = Icons.emoji_events_rounded;
    } else if (rank == 2) {
      rankColor = const Color(0xFFC0C0C0);
      rankIcon = Icons.emoji_events_rounded;
    } else if (rank == 3) {
      rankColor = const Color(0xFFCD7F32);
      rankIcon = Icons.emoji_events_rounded;
    } else {
      rankColor = primary;
      rankIcon = null;
    }

    final avatarSize = (52 * scale).clamp(36.0, 80.0);
    final pad = (14 * scale).clamp(10.0, 24.0);
    final fontSize = (15 * scale).clamp(11.0, 22.0);
    final smallFont = (12 * scale).clamp(9.0, 16.0);
    final radius = (14 * scale).clamp(10.0, 24.0);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: EdgeInsets.all(pad),
        decoration: BoxDecoration(
          color: isTop3 ? rankColor.withOpacity(0.06) : bgColor,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: isExpanded ? avatar.color.withOpacity(0.5) : (isTop3 ? rankColor.withOpacity(0.3) : textMedium.withOpacity(0.15)), width: isExpanded ? 2.5 : 1.5),
        ),
        child: Column(
          children: [
            // ── Hauptzeile ──
            Row(
              children: [
                Stack(
                  children: [
                    Container(
                      width: avatarSize,
                      height: avatarSize,
                      decoration: BoxDecoration(color: avatar.color.withOpacity(0.15), borderRadius: BorderRadius.circular(avatarSize * 0.3), border: Border.all(color: avatar.color, width: 2.5)),
                      child: Icon(avatar.icon, color: avatar.color, size: avatarSize * 0.55),
                    ),
                    Positioned(
                      right: -2,
                      top: -2,
                      child: Container(
                        width: avatarSize * 0.45,
                        height: avatarSize * 0.45,
                        decoration: BoxDecoration(color: rankColor, shape: BoxShape.circle, border: Border.all(color: cardBg, width: 2), boxShadow: [BoxShadow(color: rankColor.withOpacity(0.4), blurRadius: 4)]),
                        child: Center(
                          child: rankIcon != null
                              ? Icon(rankIcon, color: Colors.white, size: avatarSize * 0.25)
                              : Text('$rank', style: TextStyle(color: Colors.white, fontSize: avatarSize * 0.22, fontWeight: FontWeight.w900)),
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(width: pad),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(playerName, style: TextStyle(color: textDark, fontSize: fontSize, fontWeight: FontWeight.w800), overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.sports_score_rounded, size: smallFont, color: textMedium),
                          const SizedBox(width: 4),
                          Text('${scores.length} ${scores.length == 1 ? 'Spiel' : 'Spiele'}', style: TextStyle(color: textMedium, fontSize: smallFont, fontWeight: FontWeight.w600)),
                          if (gameMode.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            _GameModeBadge(mode: gameMode, scale: scale, small: true),
                          ],
                          // Shanghai-Hits anzeigen
                          if (gameMode == 'shanghai' && displayStat.shanghaiHits > 0) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: EdgeInsets.symmetric(horizontal: smallFont * 0.5, vertical: smallFont * 0.15),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEF4444).withOpacity(0.12),
                                borderRadius: BorderRadius.circular(smallFont * 0.4),
                                border: Border.all(color: const Color(0xFFEF4444).withOpacity(0.3), width: 1),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.auto_awesome_rounded, size: smallFont * 0.9, color: const Color(0xFFEF4444)),
                                  SizedBox(width: smallFont * 0.2),
                                  Text('${displayStat.shanghaiHits}× Shanghai', style: TextStyle(color: const Color(0xFFEF4444), fontSize: smallFont * 0.85, fontWeight: FontWeight.w700)),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                // Wertungs-Badge
                Container(
                  padding: EdgeInsets.symmetric(horizontal: pad * 0.8, vertical: pad * 0.5),
                  decoration: BoxDecoration(gradient: LinearGradient(colors: [avatar.color.withOpacity(0.15), avatar.color.withOpacity(0.08)]), borderRadius: BorderRadius.circular(radius * 0.6), border: Border.all(color: avatar.color.withOpacity(0.3), width: 1.5)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${displayStat.label} ', style: TextStyle(color: avatar.color, fontSize: smallFont, fontWeight: FontWeight.w700)),
                      Text(
                        displayStat.suffix.isNotEmpty
                            ? '${displayStat.value.toStringAsFixed(0)}${displayStat.suffix}'
                            : displayStat.value.toStringAsFixed(1),
                        style: TextStyle(color: avatar.color, fontSize: fontSize, fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: pad * 0.5),
                AnimatedRotation(turns: isExpanded ? 0.5 : 0, duration: const Duration(milliseconds: 300), child: Icon(Icons.expand_more_rounded, color: avatar.color, size: fontSize * 1.6)),
              ],
            ),

            // ── Erweiterte Ansicht ──
            if (isExpanded) ...[
              SizedBox(height: pad),
              Divider(color: avatar.color.withOpacity(0.2), height: 1),

              if (showModeBreakdown) ...[
                SizedBox(height: pad),
                _ModeBreakdownSection(
                  modeStats: modeStats,
                  scale: scale,
                  textDark: textDark,
                  textMedium: textMedium,
                  accentColor: avatar.color,
                ),
                SizedBox(height: pad * 0.5),
                Divider(color: avatar.color.withOpacity(0.2), height: 1),
              ],

              // Fortschritts-Chart
              SizedBox(height: pad),
              _ProgressChart(scores: scores, color: avatar.color, scale: scale, textDark: textDark, gameMode: gameMode),
              SizedBox(height: pad),
              Divider(color: avatar.color.withOpacity(0.2), height: 1),
              SizedBox(height: pad * 0.8),

              // Einzelne Spiel-Einträge
              ...scores.take(10).map((score) => _ScoreEntry(
                score: score,
                color: avatar.color,
                scale: scale,
                textDark: textDark,
                showGameMode: false,
              )),
              if (scores.length > 10) Padding(padding: EdgeInsets.only(top: pad * 0.5), child: Text('+ ${scores.length - 10} weitere Spiele', style: TextStyle(color: textMedium, fontSize: smallFont, fontStyle: FontStyle.italic))),
            ],
          ],
        ),
      ),
    );
  }
}

// ============================================================
// Spielmodus-Badge
// ============================================================

class _GameModeBadge extends StatelessWidget {
  final String? mode;
  final double scale;
  final bool small;

  const _GameModeBadge({required this.mode, required this.scale, this.small = false});

  @override
  Widget build(BuildContext context) {
    if (mode == null || mode!.isEmpty) return const SizedBox.shrink();

    final color = _StatsScreenState.getGameModeColor(mode);
    final fontSize = small ? (10 * scale).clamp(8.0, 14.0) : (11 * scale).clamp(9.0, 15.0);
    final hPad = small ? (6 * scale).clamp(4.0, 10.0) : (8 * scale).clamp(5.0, 12.0);
    final vPad = small ? (2 * scale).clamp(1.0, 5.0) : (3 * scale).clamp(2.0, 6.0);

    String label;
    if (mode == 'x01') {
      label = 'X01';
    } else if (mode == 'shanghai') {
      label = 'Shanghai';
    } else if (mode == 'bestof9') {
      label = 'Best of 9';
    } else {
      label = mode!.toUpperCase();
    }

    return Container(
      padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(hPad),
        border: Border.all(color: color.withOpacity(0.3), width: 1),
      ),
      child: Text(label, style: TextStyle(color: color, fontSize: fontSize, fontWeight: FontWeight.w700)),
    );
  }
}

// ============================================================
// Modus-Breakdown Sektion
// ============================================================

class _ModeBreakdownSection extends StatelessWidget {
  final Map<String, _ModeStats> modeStats;
  final double scale;
  final Color textDark;
  final Color textMedium;
  final Color accentColor;

  const _ModeBreakdownSection({
    required this.modeStats,
    required this.scale,
    required this.textDark,
    required this.textMedium,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final pad = (12 * scale).clamp(8.0, 20.0);
    final fontSize = (12 * scale).clamp(9.0, 16.0);
    final radius = (10 * scale).clamp(6.0, 16.0);

    final sorted = modeStats.entries.toList()..sort((a, b) => b.value.count.compareTo(a.value.count));

    return Container(
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(
        color: accentColor.withOpacity(0.04),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: accentColor.withOpacity(0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.pie_chart_rounded, color: accentColor, size: fontSize * 1.3),
              const SizedBox(width: 6),
              Text('Aufschlüsselung nach Modus', style: TextStyle(color: textDark, fontSize: fontSize, fontWeight: FontWeight.w700)),
            ],
          ),
          SizedBox(height: pad * 0.6),
          Wrap(
            spacing: pad * 0.6,
            runSpacing: pad * 0.5,
            children: sorted.map((entry) {
              final stats = entry.value;
              final modeColor = _StatsScreenState.getGameModeColor(stats.mode);

              return Container(
                padding: EdgeInsets.symmetric(horizontal: pad * 0.8, vertical: pad * 0.5),
                decoration: BoxDecoration(
                  color: modeColor.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(radius * 0.8),
                  border: Border.all(color: modeColor.withOpacity(0.25), width: 1.5),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(width: fontSize * 0.7, height: fontSize * 0.7, decoration: BoxDecoration(color: modeColor, shape: BoxShape.circle)),
                    SizedBox(width: pad * 0.4),
                    Text(_modeLabel(stats.mode), style: TextStyle(color: modeColor, fontSize: fontSize * 0.9, fontWeight: FontWeight.w700)),
                    SizedBox(width: pad * 0.3),
                    Text('${stats.count}×', style: TextStyle(color: textMedium, fontSize: fontSize * 0.85, fontWeight: FontWeight.w600)),
                    SizedBox(width: pad * 0.3),
                    Text(stats.displayValue, style: TextStyle(color: modeColor, fontSize: fontSize * 0.9, fontWeight: FontWeight.w800)),
                    // Shanghai-Hits
                    if (stats.mode == 'shanghai' && stats.shanghaiHits > 0) ...[
                      SizedBox(width: pad * 0.3),
                      Icon(Icons.auto_awesome_rounded, size: fontSize * 0.9, color: const Color(0xFFEF4444)),
                      SizedBox(width: pad * 0.15),
                      Text('${stats.shanghaiHits}×', style: TextStyle(color: const Color(0xFFEF4444), fontSize: fontSize * 0.85, fontWeight: FontWeight.w700)),
                    ],
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  String _modeLabel(String mode) {
    if (mode == 'x01') return 'X01';
    if (mode == 'shanghai') return 'Shanghai';
    if (mode == 'bestof9') return 'Best of 9';
    return mode.toUpperCase();
  }
}

// ============================================================
// Fortschritts-Chart
// ============================================================

class _ProgressChart extends StatefulWidget {
  final List<api.PlayerEntry> scores;
  final Color color;
  final double scale;
  final Color textDark;
  final String gameMode;

  const _ProgressChart({required this.scores, required this.color, required this.scale, required this.textDark, required this.gameMode});

  @override
  State<_ProgressChart> createState() => _ProgressChartState();
}

class _ProgressChartState extends State<_ProgressChart> {
  int? _hoveredIndex;

  /// Gibt den Chart-Wert für einen Score zurück (modus-abhängig)
  double _getChartValue(api.PlayerEntry score) {
    if (widget.gameMode == 'x01') return score.average ?? 0;
    if (widget.gameMode == 'shanghai' || widget.gameMode == 'bestof9') {
      // totalScore bevorzugt, Fallback auf average (Altdaten)
      return score.totalScore?.toDouble() ?? score.average ?? 0;
    }
    return score.average ?? (score.totalScore ?? 0).toDouble();
  }

  String _getChartLabel() {
    if (widget.gameMode == 'x01') return 'Fortschritt (Average)';
    if (widget.gameMode == 'shanghai') return 'Fortschritt (Punkte)';
    if (widget.gameMode == 'bestof9') return 'Fortschritt (Ø Punkte)';
    return 'Fortschritt';
  }

  @override
  Widget build(BuildContext context) {
    if (widget.scores.isEmpty) return const SizedBox.shrink();

    final sortedScores = List<api.PlayerEntry>.from(widget.scores)..sort((a, b) => a.date.compareTo(b.date));
    final values = sortedScores.map(_getChartValue).toList();
    final minScore = values.reduce((a, b) => a < b ? a : b);
    final maxScore = values.reduce((a, b) => a > b ? a : b);

    final pad = (12 * widget.scale).clamp(8.0, 20.0);
    final fontSize = (12 * widget.scale).clamp(9.0, 16.0);
    final chartHeight = (120 * widget.scale).clamp(80.0, 180.0);

    final isPointBased = widget.gameMode == 'shanghai' || widget.gameMode == 'bestof9';

    return Container(
      height: chartHeight,
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(color: widget.color.withOpacity(0.05), borderRadius: BorderRadius.circular(pad), border: Border.all(color: widget.color.withOpacity(0.2))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.show_chart_rounded, color: widget.color, size: fontSize * 1.3),
              const SizedBox(width: 6),
              Text(_getChartLabel(), style: TextStyle(color: widget.textDark, fontSize: fontSize, fontWeight: FontWeight.w700)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: widget.color.withOpacity(0.1), borderRadius: BorderRadius.circular(6)),
                child: Text(
                  isPointBased
                      ? '${minScore.toStringAsFixed(0)} – ${maxScore.toStringAsFixed(0)} Pkt'
                      : '${minScore.toStringAsFixed(0)} – ${maxScore.toStringAsFixed(0)}',
                  style: TextStyle(color: widget.color, fontSize: fontSize * 0.85, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          SizedBox(height: pad * 0.6),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final height = constraints.maxHeight;
                return MouseRegion(
                  onHover: (event) {
                    final pos = event.localPosition;
                    int? newIndex;
                    double minDist = double.infinity;
                    for (int i = 0; i < sortedScores.length; i++) {
                      final x = sortedScores.length == 1 ? width / 2 : (i / (sortedScores.length - 1)) * width;
                      final range = maxScore - minScore;
                      final effectiveRange = range > 0 ? range : 1;
                      final normalizedY = (values[i] - minScore) / effectiveRange;
                      final y = height - (normalizedY * height);
                      final dist = (Offset(x, y) - pos).distance;
                      if (dist < 20 && dist < minDist) {
                        minDist = dist;
                        newIndex = i;
                      }
                    }
                    if (newIndex != _hoveredIndex) setState(() => _hoveredIndex = newIndex);
                  },
                  onExit: (_) => setState(() => _hoveredIndex = null),
                  child: Stack(
                    children: [
                      CustomPaint(
                        painter: _ChartPainter(
                          scores: sortedScores,
                          values: values,
                          color: widget.color,
                          minScore: minScore,
                          maxScore: maxScore,
                          hoveredIndex: _hoveredIndex,
                        ),
                        size: Size(width, height),
                      ),
                      if (_hoveredIndex != null && _hoveredIndex! < sortedScores.length)
                        Positioned(
                          left: _getTooltipX(sortedScores.length, _hoveredIndex!, width),
                          top: 0,
                          child: _Tooltip(
                            score: sortedScores[_hoveredIndex!],
                            value: values[_hoveredIndex!],
                            color: widget.color,
                            scale: widget.scale,
                            gameMode: widget.gameMode,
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
    );
  }

  double _getTooltipX(int count, int index, double width) {
    final x = count == 1 ? width / 2 : (index / (count - 1)) * width;
    return (x - 50).clamp(0.0, width - 100);
  }
}

// ============================================================
// Tooltip
// ============================================================

class _Tooltip extends StatelessWidget {
  final api.PlayerEntry score;
  final double value;
  final Color color;
  final double scale;
  final String gameMode;

  const _Tooltip({required this.score, required this.value, required this.color, required this.scale, required this.gameMode});

  @override
  Widget build(BuildContext context) {
    final fontSize = (11 * scale).clamp(9.0, 14.0);
    final isPointBased = (score.gameMode == 'shanghai' || score.gameMode == 'bestof9');
    final valueText = isPointBased ? '${value.toStringAsFixed(0)} Pkt' : 'Ø ${value.toStringAsFixed(1)}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.2), blurRadius: 8, offset: const Offset(0, 2))]),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(score.date, style: TextStyle(color: Colors.white, fontSize: fontSize * 0.9, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(valueText, style: TextStyle(color: Colors.white, fontSize: fontSize, fontWeight: FontWeight.w900)),
          if (score.gameMode != null && score.gameMode!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(color: Colors.white.withOpacity(0.2), borderRadius: BorderRadius.circular(4)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_modeLabel(score.gameMode!), style: TextStyle(color: Colors.white, fontSize: fontSize * 0.8, fontWeight: FontWeight.w600)),
                  if (score.gameMode == 'shanghai' && score.shanghaiHit) ...[
                    SizedBox(width: fontSize * 0.3),
                    Icon(Icons.auto_awesome_rounded, size: fontSize * 0.8, color: Colors.yellowAccent),
                    if (score.shanghaiRound != null) ...[
                      SizedBox(width: fontSize * 0.2),
                      Text('auf ${score.shanghaiRound}', style: TextStyle(color: Colors.yellowAccent, fontSize: fontSize * 0.75, fontWeight: FontWeight.w700)),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _modeLabel(String mode) {
    if (mode == 'x01') return 'X01';
    if (mode == 'shanghai') return 'Shanghai';
    if (mode == 'bestof9') return 'Best of 9';
    return mode.toUpperCase();
  }
}

// ============================================================
// Chart-Painter
// ============================================================

class _ChartPainter extends CustomPainter {
  final List<api.PlayerEntry> scores;
  final List<double> values;
  final Color color;
  final double minScore;
  final double maxScore;
  final int? hoveredIndex;

  _ChartPainter({required this.scores, required this.values, required this.color, required this.minScore, required this.maxScore, this.hoveredIndex});

  @override
  void paint(Canvas canvas, Size size) {
    if (scores.isEmpty) return;

    final fillPath = Path();
    final linePath = Path();
    final range = maxScore - minScore;
    final effectiveRange = range > 0 ? range : 1;

    for (int i = 0; i < scores.length; i++) {
      final x = scores.length == 1 ? size.width / 2 : (i / (scores.length - 1)) * size.width;
      final normalizedY = (values[i] - minScore) / effectiveRange;
      final y = size.height - (normalizedY * size.height);
      if (i == 0) {
        fillPath.moveTo(x, y);
        linePath.moveTo(x, y);
      } else {
        fillPath.lineTo(x, y);
        linePath.lineTo(x, y);
      }
    }

    fillPath.lineTo(scores.length == 1 ? size.width / 2 : size.width, size.height);
    fillPath.lineTo(scores.length == 1 ? size.width / 2 : 0, size.height);
    fillPath.close();

    final fillPaint = Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [color.withOpacity(0.3), color.withOpacity(0.05)]).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(fillPath, fillPaint);

    final linePaint = Paint()..color = color..strokeWidth = 2.5..style = PaintingStyle.stroke..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    canvas.drawPath(linePath, linePaint);

    for (int i = 0; i < scores.length; i++) {
      final x = scores.length == 1 ? size.width / 2 : (i / (scores.length - 1)) * size.width;
      final normalizedY = (values[i] - minScore) / effectiveRange;
      final y = size.height - (normalizedY * size.height);
      final isHovered = hoveredIndex == i;
      final pointRadius = isHovered ? 7.0 : 4.5;

      final pointColor = _StatsScreenState.getGameModeColor(scores[i].gameMode);
      final useColor = (scores[i].gameMode != null && scores[i].gameMode!.isNotEmpty) ? pointColor : color;

      if (isHovered) {
        final ringPaint = Paint()..color = useColor.withOpacity(0.3)..style = PaintingStyle.fill;
        canvas.drawCircle(Offset(x, y), 12, ringPaint);
      }

      // Shanghai-Hit: Stern-Marker
      if (scores[i].shanghaiHit) {
        final starPaint = Paint()..color = const Color(0xFFEF4444).withOpacity(0.3)..style = PaintingStyle.fill;
        canvas.drawCircle(Offset(x, y), pointRadius + 4, starPaint);
      }

      final pointPaint = Paint()..color = useColor..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(x, y), pointRadius, pointPaint);

      final centerPaint = Paint()..color = Colors.white..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(x, y), pointRadius * 0.4, centerPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

// ============================================================
// Einzelner Spiel-Eintrag
// ============================================================

class _ScoreEntry extends StatelessWidget {
  final api.PlayerEntry score;
  final Color color;
  final double scale;
  final Color textDark;
  final bool showGameMode;

  const _ScoreEntry({
    required this.score,
    required this.color,
    required this.scale,
    required this.textDark,
    this.showGameMode = false,
  });

  @override
  Widget build(BuildContext context) {
    final pad = (10 * scale).clamp(6.0, 16.0);
    final fontSize = (13 * scale).clamp(10.0, 18.0);
    final radius = (10 * scale).clamp(6.0, 16.0);

    // Modus-spezifische Anzeige
    final isPointBased = (score.gameMode == 'shanghai' || score.gameMode == 'bestof9');
    // totalScore bevorzugt, Fallback auf average (Altdaten)
    final effectiveScore = isPointBased
        ? (score.totalScore?.toDouble() ?? score.average ?? 0)
        : (score.average ?? 0);
    final valueText = isPointBased
        ? '${effectiveScore.round()} Pkt'
        : 'Ø ${effectiveScore.toStringAsFixed(1)}';

    return Container(
      margin: EdgeInsets.only(bottom: pad * 0.6),
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(color: color.withOpacity(0.04), borderRadius: BorderRadius.circular(radius), border: Border.all(color: color.withOpacity(0.12))),
      child: Row(
        children: [
          Icon(Icons.calendar_today_rounded, size: fontSize, color: color.withOpacity(0.7)),
          SizedBox(width: pad * 0.8),
          Expanded(
            child: Row(
              children: [
                Flexible(child: Text(score.date, style: TextStyle(color: textDark, fontSize: fontSize, fontWeight: FontWeight.w600))),
                if (showGameMode && score.gameMode != null && score.gameMode!.isNotEmpty) ...[
                  SizedBox(width: pad * 0.5),
                  _GameModeBadge(mode: score.gameMode, scale: scale, small: true),
                ],
                // Shanghai-Hit Indikator mit Rundenzahl
                if (score.shanghaiHit) ...[
                  SizedBox(width: pad * 0.4),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: pad * 0.5, vertical: pad * 0.15),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withOpacity(0.12),
                      borderRadius: BorderRadius.circular(pad * 0.4),
                      border: Border.all(color: const Color(0xFFEF4444).withOpacity(0.3), width: 1),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.auto_awesome_rounded, size: fontSize * 0.8, color: const Color(0xFFEF4444)),
                        SizedBox(width: pad * 0.2),
                        Text(
                          score.shanghaiRound != null ? 'Shanghai auf ${score.shanghaiRound}' : 'Shanghai',
                          style: TextStyle(color: const Color(0xFFEF4444), fontSize: fontSize * 0.8, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          Container(
            padding: EdgeInsets.symmetric(horizontal: pad * 0.8, vertical: pad * 0.4),
            decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(radius * 0.6)),
            child: Text(valueText, style: TextStyle(color: color, fontSize: fontSize, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}