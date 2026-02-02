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

  String _sortBy = 'average';
  bool _sortAsc = false;
  int _displayedCount = 20;
  final _scrollController = ScrollController();
  bool _isLoadingMore = false;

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
      _groupPlayersByName();
      _extractAvatars();
      _apply();
    } catch (e) {
      // Fehler wird ignoriert
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _groupPlayersByName() {
    _groupedPlayers.clear();
    for (final player in _players) {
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
    });
  }

  void _sortPlayerNames(Map<String, List<api.PlayerEntry>> groups) {
    if (_sortBy == 'name') {
      _shownPlayerNames.sort((a, b) => _sortAsc ? a.compareTo(b) : b.compareTo(a));
    } else if (_sortBy == 'average') {
      _shownPlayerNames.sort((a, b) {
        final avgA = _getAverageForPlayer(groups[a]!);
        final avgB = _getAverageForPlayer(groups[b]!);
        return _sortAsc ? avgA.compareTo(avgB) : avgB.compareTo(avgA);
      });
    } else if (_sortBy == 'date') {
      _shownPlayerNames.sort((a, b) {
        final dateA = groups[a]!.first.date;
        final dateB = groups[b]!.first.date;
        return _sortAsc ? dateA.compareTo(dateB) : dateB.compareTo(dateA);
      });
    }
  }

  double _getAverageForPlayer(List<api.PlayerEntry> scores) {
    if (scores.isEmpty) return 0;
    final sum = scores.fold<double>(0, (sum, s) => sum + s.average);
    return sum / scores.length;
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
                        gradient: LinearGradient(colors: [accent, const Color(0xFF7A83F5)]),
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
                      final avgScore = _getAverageForPlayer(scores);

                      return _PlayerCard(
                        rank: i + 1,
                        playerName: playerName,
                        scores: scores,
                        avatarIndex: avatarIndex,
                        avgScore: avgScore,
                        isExpanded: isExpanded,
                        scale: s,
                        textDark: textDark,
                        textMedium: textMedium,
                        primary: primary,
                        bgColor: bgColor,
                        cardBg: cardBg,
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

  Widget _buildEmptyState(double iconSize, double labelSize, Color textDark, Color textMedium, Color textLight) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: EdgeInsets.all(iconSize),
            decoration: BoxDecoration(color: textLight.withOpacity(0.1), shape: BoxShape.circle),
            child: Icon(Icons.emoji_events_outlined, size: iconSize * 2, color: textLight),
          ),
          SizedBox(height: iconSize),
          Text('Noch keine Spiele', style: TextStyle(color: textDark, fontSize: labelSize * 1.2, fontWeight: FontWeight.w700)),
          SizedBox(height: iconSize * 0.3),
          Text('Spiele ein paar Runden um\ndeine Statistiken zu sehen', textAlign: TextAlign.center, style: TextStyle(color: textMedium, fontSize: labelSize * 0.9)),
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
                  _buildSortOption(Icons.show_chart_rounded, 'Durchschnitt', 'average', accent, iconSize, iconPad, labelSize, textDark, textLight, bgColor),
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
}

class _PlayerCard extends StatelessWidget {
  final int rank;
  final String playerName;
  final List<api.PlayerEntry> scores;
  final int avatarIndex;
  final double avgScore;
  final bool isExpanded;
  final double scale;
  final Color textDark;
  final Color textMedium;
  final Color primary;
  final Color bgColor;
  final Color cardBg;
  final VoidCallback onTap;

  const _PlayerCard({
    required this.rank,
    required this.playerName,
    required this.scores,
    required this.avatarIndex,
    required this.avgScore,
    required this.isExpanded,
    required this.scale,
    required this.textDark,
    required this.textMedium,
    required this.primary,
    required this.bgColor,
    required this.cardBg,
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
                        ],
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: pad * 0.8, vertical: pad * 0.5),
                  decoration: BoxDecoration(gradient: LinearGradient(colors: [avatar.color.withOpacity(0.15), avatar.color.withOpacity(0.08)]), borderRadius: BorderRadius.circular(radius * 0.6), border: Border.all(color: avatar.color.withOpacity(0.3), width: 1.5)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Ø ', style: TextStyle(color: avatar.color, fontSize: smallFont, fontWeight: FontWeight.w700)),
                      Text(avgScore.toStringAsFixed(1), style: TextStyle(color: avatar.color, fontSize: fontSize, fontWeight: FontWeight.w900)),
                    ],
                  ),
                ),
                SizedBox(width: pad * 0.5),
                AnimatedRotation(turns: isExpanded ? 0.5 : 0, duration: const Duration(milliseconds: 300), child: Icon(Icons.expand_more_rounded, color: avatar.color, size: fontSize * 1.6)),
              ],
            ),
            if (isExpanded) ...[
              SizedBox(height: pad),
              Divider(color: avatar.color.withOpacity(0.2), height: 1),
              SizedBox(height: pad),
              _ProgressChart(scores: scores, color: avatar.color, scale: scale, textDark: textDark),
              SizedBox(height: pad),
              Divider(color: avatar.color.withOpacity(0.2), height: 1),
              SizedBox(height: pad * 0.8),
              ...scores.take(10).map((score) => _ScoreEntry(score: score, color: avatar.color, scale: scale, textDark: textDark)),
              if (scores.length > 10) Padding(padding: EdgeInsets.only(top: pad * 0.5), child: Text('+ ${scores.length - 10} weitere Spiele', style: TextStyle(color: textMedium, fontSize: smallFont, fontStyle: FontStyle.italic))),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProgressChart extends StatefulWidget {
  final List<api.PlayerEntry> scores;
  final Color color;
  final double scale;
  final Color textDark;

  const _ProgressChart({required this.scores, required this.color, required this.scale, required this.textDark});

  @override
  State<_ProgressChart> createState() => _ProgressChartState();
}

class _ProgressChartState extends State<_ProgressChart> {
  int? _hoveredIndex;

  @override
  Widget build(BuildContext context) {
    if (widget.scores.isEmpty) return const SizedBox.shrink();

    final sortedScores = List<api.PlayerEntry>.from(widget.scores)..sort((a, b) => a.date.compareTo(b.date));
    final minScore = sortedScores.map((s) => s.average).reduce((a, b) => a < b ? a : b);
    final maxScore = sortedScores.map((s) => s.average).reduce((a, b) => a > b ? a : b);

    final pad = (12 * widget.scale).clamp(8.0, 20.0);
    final fontSize = (12 * widget.scale).clamp(9.0, 16.0);
    final chartHeight = (120 * widget.scale).clamp(80.0, 180.0);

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
              Text('Fortschritt', style: TextStyle(color: widget.textDark, fontSize: fontSize, fontWeight: FontWeight.w700)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: widget.color.withOpacity(0.1), borderRadius: BorderRadius.circular(6)),
                child: Text('${minScore.toStringAsFixed(0)} – ${maxScore.toStringAsFixed(0)}', style: TextStyle(color: widget.color, fontSize: fontSize * 0.85, fontWeight: FontWeight.w600)),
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
                      final normalizedY = (sortedScores[i].average - minScore) / effectiveRange;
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
                      CustomPaint(painter: _ChartPainter(scores: sortedScores, color: widget.color, minScore: minScore, maxScore: maxScore, hoveredIndex: _hoveredIndex), size: Size(width, height)),
                      if (_hoveredIndex != null && _hoveredIndex! < sortedScores.length)
                        Positioned(
                          left: _getTooltipX(sortedScores.length, _hoveredIndex!, width),
                          top: 0,
                          child: _Tooltip(date: sortedScores[_hoveredIndex!].date, average: sortedScores[_hoveredIndex!].average, color: widget.color, scale: widget.scale),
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

class _Tooltip extends StatelessWidget {
  final String date;
  final double average;
  final Color color;
  final double scale;

  const _Tooltip({required this.date, required this.average, required this.color, required this.scale});

  @override
  Widget build(BuildContext context) {
    final fontSize = (11 * scale).clamp(9.0, 14.0);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8), boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.2), blurRadius: 8, offset: const Offset(0, 2))]),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(date, style: TextStyle(color: Colors.white, fontSize: fontSize * 0.9, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text('Ø ${average.toStringAsFixed(1)}', style: TextStyle(color: Colors.white, fontSize: fontSize, fontWeight: FontWeight.w900)),
        ],
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  final List<api.PlayerEntry> scores;
  final Color color;
  final double minScore;
  final double maxScore;
  final int? hoveredIndex;

  _ChartPainter({required this.scores, required this.color, required this.minScore, required this.maxScore, this.hoveredIndex});

  @override
  void paint(Canvas canvas, Size size) {
    if (scores.isEmpty) return;

    final fillPath = Path();
    final linePath = Path();
    final range = maxScore - minScore;
    final effectiveRange = range > 0 ? range : 1;

    for (int i = 0; i < scores.length; i++) {
      final x = scores.length == 1 ? size.width / 2 : (i / (scores.length - 1)) * size.width;
      final normalizedY = (scores[i].average - minScore) / effectiveRange;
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
      final normalizedY = (scores[i].average - minScore) / effectiveRange;
      final y = size.height - (normalizedY * size.height);
      final isHovered = hoveredIndex == i;
      final pointRadius = isHovered ? 7.0 : 4.5;

      if (isHovered) {
        final ringPaint = Paint()..color = color.withOpacity(0.3)..style = PaintingStyle.fill;
        canvas.drawCircle(Offset(x, y), 12, ringPaint);
      }

      final pointPaint = Paint()..color = color..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(x, y), pointRadius, pointPaint);

      final centerPaint = Paint()..color = Colors.white..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(x, y), pointRadius * 0.4, centerPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _ScoreEntry extends StatelessWidget {
  final api.PlayerEntry score;
  final Color color;
  final double scale;
  final Color textDark;

  const _ScoreEntry({required this.score, required this.color, required this.scale, required this.textDark});

  @override
  Widget build(BuildContext context) {
    final pad = (10 * scale).clamp(6.0, 16.0);
    final fontSize = (13 * scale).clamp(10.0, 18.0);
    final radius = (10 * scale).clamp(6.0, 16.0);

    return Container(
      margin: EdgeInsets.only(bottom: pad * 0.6),
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(color: color.withOpacity(0.04), borderRadius: BorderRadius.circular(radius), border: Border.all(color: color.withOpacity(0.12))),
      child: Row(
        children: [
          Icon(Icons.calendar_today_rounded, size: fontSize, color: color.withOpacity(0.7)),
          SizedBox(width: pad * 0.8),
          Expanded(child: Text(score.date, style: TextStyle(color: textDark, fontSize: fontSize, fontWeight: FontWeight.w600))),
          Container(
            padding: EdgeInsets.symmetric(horizontal: pad * 0.8, vertical: pad * 0.4),
            decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(radius * 0.6)),
            child: Text('Ø ${score.average.toStringAsFixed(1)}', style: TextStyle(color: color, fontSize: fontSize, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}