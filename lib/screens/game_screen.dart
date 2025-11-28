import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/player_stats.dart';
import '../services/pi_client_base.dart';
import '../api/score_api.dart' show ScoreApi, todayISO;

class GameSettings {
  final int points;
  final String checkout;
  final int bestOfSets;
  final int legsPerSet;

  const GameSettings({
    required this.points,
    required this.checkout,
    required this.bestOfSets,
    required this.legsPerSet,
  });
}

class PlayerModel {
  final String id;
  final String name;

  const PlayerModel({required this.id, required this.name});
}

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
}

class GameScreen extends StatefulWidget {
  final GameSettings settings;
  final List<PlayerModel> players;
  final String? logoAsset;
  final PiClientBase client;
  final bool showDebugControls;

  const GameScreen({
    super.key,
    required this.settings,
    required this.players,
    this.logoAsset,
    required this.client,
    this.showDebugControls = false,
  });

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  int _activePlayer = 0;
  final Map<String, PlayerStats> _stats = {};
  final Map<String, List<String>> _displayThrows = {};
  final Map<String, int> _lastMirroredDarts = {};
  final Set<String> _finished = {};
  bool _finalized = false;
  late final PiClientBase _pi;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();

    for (final p in widget.players) {
      _stats[p.id] = PlayerStats(
        score: widget.settings.points,
        sum: 0,
        darts: 0,
        lastThree: const ['—', '—', '—'],
        active: false,
      );
      _displayThrows[p.id] = const ['—', '—', '—'];
      _lastMirroredDarts[p.id] = 0;
    }

    _pi = widget.client;

    _pi.onPlayerUpdate = (playerId, stats) {
      final prev = _stats[playerId];
      final wasActive = prev?.active ?? false;

      _stats[playerId] = stats;

      if (stats.score == 0) {
        _finished.add(playerId);
      }

      if (stats.active && !wasActive) {
        _lastMirroredDarts[playerId] = stats.darts;
        _displayThrows[playerId] = const ['—', '—', '—'];

        final idx = widget.players.indexWhere((p) => p.id == playerId);
        if (idx != -1) {
          _activePlayer = idx;
        }

        if (mounted) setState(() {});
        return;
      }

      final baseline = _lastMirroredDarts[playerId] ?? 0;
      if (stats.darts > baseline) {
        _displayThrows[playerId] = List<String>.from(stats.lastThree);
        _lastMirroredDarts[playerId] = stats.darts;
      }

      if (_allFinished()) {
        _finalizeGame();
      }

      if (mounted) setState(() {});
    };

    _pi.connect();
    _pi.sendRoster(
      widget.players.map((p) => {'id': p.id, 'name': p.name}).toList(),
      startingScore: widget.settings.points,
    );
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _pi.dispose();
    super.dispose();
  }

  bool _allFinished() {
    for (final p in widget.players) {
      final s = _stats[p.id];
      if (s == null || s.score > 0) return false;
    }
    return true;
  }

  Future<void> _finalizeGame() async {
    if (_finalized) return;
    _finalized = true;

    try {
      final api = ScoreApi();
      final date = todayISO();
      for (final p in widget.players) {
        final s = _stats[p.id]!;
        await api.savePlayer(name: p.name, average: s.avg, date: date);
      }
    } catch (_) {}

    if (!mounted) return;

    final results = widget.players.map((p) {
      final s = _stats[p.id]!;
      return {
        'id': p.id,
        'name': p.name,
        'avg': s.avg,
        'sum': s.sum,
        'darts': s.darts,
        'score': s.score,
      };
    }).toList();

    Navigator.of(context).pushReplacementNamed(
      '/gameover',
      arguments: {
        'settings': widget.settings,
        'results': results,
      },
    );
  }

  void _manualNextPlayer() {
    _pi.sendNextPlayer();
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent) {
      if (event.logicalKey == LogicalKeyboardKey.keyM) {
        _manualNextPlayer();
        return true;
      }
    }
    return false;
  }

  Future<bool> _showExitWarning() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Brand.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.warning_rounded, color: Colors.red, size: 24),
            ),
            const SizedBox(width: 12),
            const Text(
              'Spiel beenden?',
              style: TextStyle(
                color: Brand.textDark,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        content: const Text(
          'Möchtest du das laufende Spiel wirklich beenden? Alle Fortschritte gehen verloren.',
          style: TextStyle(
            color: Brand.textMedium,
            fontSize: 15,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(
              'Abbrechen',
              style: TextStyle(
                color: Brand.textMedium,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Spiel beenden',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvoked: (bool didPop) async {
        if (didPop) return;
        final shouldExit = await _showExitWarning();
        if (shouldExit && mounted) {
          await _pi.dispose();
          Navigator.of(context).pop();
        }
      },
      child: KeyboardListener(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: Scaffold(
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
            title: Image.asset(
              widget.logoAsset ?? 'assets/images/logo.png',
              height: 60,
              fit: BoxFit.contain,
            ),
            actions: [
              if (widget.showDebugControls)
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Brand.accent.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Brand.accent, width: 2),
                  ),
                  child: Row(
                    children: const [
                      Icon(Icons.keyboard, color: Brand.accent, size: 16),
                      SizedBox(width: 6),
                      Text(
                        'Taste M = Taster',
                        style: TextStyle(
                          color: Brand.accent,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              IconButton(
                icon: const Icon(Icons.help_outline_rounded, color: Brand.textMedium, size: 24),
                onPressed: () => _showHelpDialog(context),
                tooltip: 'Hilfe',
              ),
              const SizedBox(width: 8),
            ],
          ),
          drawer: _buildNavigationDrawer(context),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1400),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Brand.primary.withOpacity(0.1),
                            Brand.primaryLight.withOpacity(0.05),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Brand.primary.withOpacity(0.2),
                          width: 2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Brand.primary.withOpacity(0.1),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [Brand.primary, Brand.primaryLight],
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Brand.primary.withOpacity(0.4),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: const Icon(Icons.sports_esports_rounded, color: Colors.white, size: 20),
                              ),
                              const SizedBox(width: 12),
                              const Text(
                                'Aktuelles Spiel',
                                style: TextStyle(
                                  color: Brand.textDark,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          GridView.count(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            crossAxisCount: 4,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                            childAspectRatio: 4.5,
                            children: [
                              _CoolSettingCard(
                                icon: Icons.flag_rounded,
                                label: 'Score',
                                value: '${widget.settings.points}',
                                color: Brand.primary,
                              ),
                              _CoolSettingCard(
                                icon: Icons.check_circle_outline,
                                label: 'Checkout',
                                value: widget.settings.checkout.replaceAll(' Out', ''),
                                color: Brand.secondary,
                              ),
                              _CoolSettingCard(
                                icon: Icons.emoji_events_outlined,
                                label: 'Sets',
                                value: 'Best-of ${widget.settings.bestOfSets}',
                                color: Brand.accent,
                              ),
                              _CoolSettingCard(
                                icon: Icons.sports_score_rounded,
                                label: 'Legs/Set',
                                value: '${widget.settings.legsPerSet}',
                                color: Color(0xFFEC4899),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    _PlayersFillArea(
                      settings: widget.settings,
                      players: widget.players,
                      activeIndex: _activePlayer,
                      stats: _stats,
                      displayThrows: _displayThrows,
                      client: _pi,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavigationDrawer(BuildContext context) {
    return Drawer(
      backgroundColor: Brand.cardBg,
      child: SafeArea(
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.all(16),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orange.withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.sports_esports, color: Colors.orange, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Spiel läuft...',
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
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Brand.primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.home_rounded, color: Brand.primary, size: 22),
              ),
              title: const Text('Start', style: TextStyle(fontWeight: FontWeight.w600)),
              onTap: () async {
                Navigator.pop(context);
                final shouldExit = await _showExitWarning();
                if (shouldExit && mounted) {
                  await _pi.dispose();
                  Navigator.of(context).pushNamedAndRemoveUntil('/start', (route) => false);
                }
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
              title: const Text('Neues Spiel', style: TextStyle(fontWeight: FontWeight.w600)),
              onTap: () async {
                Navigator.pop(context);
                final shouldExit = await _showExitWarning();
                if (shouldExit && mounted) {
                  await _pi.dispose();
                  Navigator.of(context).pushReplacementNamed('/players');
                }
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
              title: const Text('Statistiken', style: TextStyle(fontWeight: FontWeight.w600)),
              onTap: () async {
                Navigator.pop(context);
                final shouldExit = await _showExitWarning();
                if (shouldExit && mounted) {
                  await _pi.dispose();
                  Navigator.of(context).pushReplacementNamed('/stats');
                }
              },
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                '© ScoreVision – v1.0',
                style: TextStyle(color: Brand.textLight, fontSize: 11),
              ),
            ),
          ],
        ),
      ),
    );
  }void _showHelpDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Brand.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 500),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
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
                      'Spielhilfe',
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
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHelpItem(
                      icon: Icons.visibility_rounded,
                      title: 'Aktiver Spieler',
                      text: 'Der aktive Spieler wird mit grünem Rahmen und "Am Wurf" Badge angezeigt.',
                    ),
                    const SizedBox(height: 16),
                    _buildHelpItem(
                      icon: Icons.track_changes_rounded,
                      title: 'Würfe',
                      text: 'Die letzten 3 Würfe werden unten als farbige Badges angezeigt.',
                    ),
                    const SizedBox(height: 16),
                    _buildHelpItem(
                      icon: Icons.swap_horiz_rounded,
                      title: 'Spielerwechsel',
                      text: widget.showDebugControls
                          ? 'Drücke Taste "M" um zum nächsten Spieler zu wechseln.'
                          : 'Nach 3 Würfen drücke den Taster am Gerät zum Wechseln.',
                    ),
                    const SizedBox(height: 16),
                    _buildHelpItem(
                      icon: Icons.emoji_events_rounded,
                      title: 'Gewinner',
                      text: 'Das Spiel endet automatisch wenn ein Spieler genau 0 Punkte erreicht.',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHelpItem({required IconData icon, required String title, required String text}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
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
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(color: Brand.textDark, fontSize: 14, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(text, style: TextStyle(color: Brand.textMedium, fontSize: 13, height: 1.4)),
            ],
          ),
        ),
      ],
    );
  }
}

class _CoolSettingCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _CoolSettingCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: color.withOpacity(0.2),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.08),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: color.withOpacity(0.15),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(icon, color: color, size: 14),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: Brand.textMedium,
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  style: TextStyle(
                    color: Brand.textDark,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayersFillArea extends StatelessWidget {
  final GameSettings settings;
  final List<PlayerModel> players;
  final int activeIndex;
  final Map<String, PlayerStats> stats;
  final Map<String, List<String>> displayThrows;
  final PiClientBase client;

  const _PlayersFillArea({
    required this.settings,
    required this.players,
    required this.activeIndex,
    required this.stats,
    required this.displayThrows,
    required this.client,
  });

  @override
  Widget build(BuildContext context) {
    final n = players.length;

    if (n == 1) {
      final p = players[0];
      return _PlayerCard(
        playerId: p.id,
        name: p.name,
        settings: settings,
        highlight: true,
        stats: stats[p.id],
        throwsToShow: displayThrows[p.id] ?? const ['—', '—', '—'],
        client: client,
      );
    }

    if (n == 2) {
      final p0 = players[0];
      final p1 = players[1];
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _PlayerCard(
              playerId: p0.id,
              name: p0.name,
              settings: settings,
              highlight: activeIndex == 0,
              stats: stats[p0.id],
              throwsToShow: displayThrows[p0.id] ?? const ['—', '—', '—'],
              client: client,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: _PlayerCard(
              playerId: p1.id,
              name: p1.name,
              settings: settings,
              highlight: activeIndex == 1,
              stats: stats[p1.id],
              throwsToShow: displayThrows[p1.id] ?? const ['—', '—', '—'],
              client: client,
            ),
          ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 1100;
        final isMedium = constraints.maxWidth >= 750;
        final cross = n == 3 ? (isWide ? 3 : (isMedium ? 2 : 1)) : (isWide ? 4 : (isMedium ? 2 : 1));

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: n,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cross,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
            childAspectRatio: 0.85,
          ),
          itemBuilder: (_, i) {
            final p = players[i];
            return _PlayerCard(
              playerId: p.id,
              name: p.name,
              settings: settings,
              highlight: i == activeIndex,
              stats: stats[p.id],
              throwsToShow: displayThrows[p.id] ?? const ['—', '—', '—'],
              client: client,
            );
          },
        );
      },
    );
  }
}

void _showCorrectionDialog(BuildContext context, String playerId, String playerName, int throwIndex, String currentValue, PiClientBase client) {
  String multiplier = 'S'; // S, D, T
  String number = '';

  showDialog(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        return Dialog(
          backgroundColor: Brand.cardBg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 400),
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Brand.primary, Brand.primaryLight]),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.edit, color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Wurf korrigieren',
                            style: TextStyle(
                              color: Brand.textDark,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'Wurf ${throwIndex + 1}',
                            style: TextStyle(
                              color: Brand.textMedium,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Brand.textMedium),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Brand.bg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      Text(
                        'Aktuell: $currentValue',
                        style: TextStyle(
                          color: Brand.textMedium,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        number.isEmpty ? '—' : (number == '0' ? 'Miss' : (multiplier == 'S' ? number : '$multiplier$number')),
                        style: TextStyle(
                          color: Brand.textDark,
                          fontSize: 32,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Multiplikator',
                  style: TextStyle(
                    color: Brand.textMedium,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _MultiplierButton(
                      label: 'S',
                      isSelected: multiplier == 'S',
                      color: Brand.primary,
                      onTap: () => setState(() => multiplier = 'S'),
                    ),
                    _MultiplierButton(
                      label: 'D',
                      isSelected: multiplier == 'D',
                      color: Brand.secondary,
                      onTap: () => setState(() => multiplier = 'D'),
                    ),
                    _MultiplierButton(
                      label: 'T',
                      isSelected: multiplier == 'T',
                      color: Brand.accent,
                      onTap: () => setState(() => multiplier = 'T'),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const Text(
                  'Zahl',
                  style: TextStyle(
                    color: Brand.textMedium,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    _NumberButton(
                      number: 'Miss',
                      onTap: () => setState(() => number = '0'),
                    ),
                    for (int i = 1; i <= 20; i++)
                      _NumberButton(
                        number: i.toString(),
                        onTap: () => setState(() => number = i.toString()),
                      ),
                    _NumberButton(
                      number: '25',
                      onTap: () => setState(() => number = '25'),
                    ),
                    _NumberButton(
                      number: '50',
                      onTap: () => setState(() => number = '50'),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: () => Navigator.pop(context),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: const Text(
                          'Abbrechen',
                          style: TextStyle(
                            color: Brand.textMedium,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: number.isEmpty
                            ? null
                            : () async {
                          String correctedValue;
                          if (number == '0') {
                            correctedValue = '0';
                          } else if (multiplier == 'S') {
                            correctedValue = number;
                          } else {
                            correctedValue = '$multiplier$number';
                          }

                          // Sende die Korrektur an den Pi-Client
                          await client.sendCorrection(playerId, correctedValue);

                          Navigator.pop(context, correctedValue);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Brand.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: const Text(
                          'Bestätigen',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  ).then((result) {
    if (result != null) {
      print('Korrektur für $playerName, Wurf ${throwIndex + 1}: $result');
    }
  });
}

class _MultiplierButton extends StatelessWidget {
  final String label;
  final bool isSelected;
  final Color color;
  final VoidCallback onTap;

  const _MultiplierButton({
    required this.label,
    required this.isSelected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 70,
        height: 70,
        decoration: BoxDecoration(
          color: isSelected ? color : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: color,
            width: 2,
          ),
          boxShadow: isSelected
              ? [
            BoxShadow(
              color: color.withOpacity(0.4),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ]
              : [],
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: isSelected ? Colors.white : color,
              fontSize: 28,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ),
    );
  }
}

class _NumberButton extends StatelessWidget {
  final String number;
  final VoidCallback onTap;

  const _NumberButton({
    required this.number,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 50,
        height: 50,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: Brand.primary.withOpacity(0.3),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Center(
          child: Text(
            number,
            style: TextStyle(
              color: Brand.textDark,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayerCard extends StatelessWidget {
  final String playerId;
  final String name;
  final GameSettings settings;
  final bool highlight;
  final PlayerStats? stats;
  final List<String> throwsToShow;
  final PiClientBase client;

  const _PlayerCard({
    required this.playerId,
    required this.name,
    required this.settings,
    this.highlight = false,
    this.stats,
    required this.throwsToShow,
    required this.client,
  });

  @override
  Widget build(BuildContext context) {
    final s = stats;
    final scoreText = '${s?.score ?? settings.points}';
    final avgText = 'Ø ${(s?.avg ?? 0.0).toStringAsFixed(1)}';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Brand.cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: highlight ? Brand.secondary : Colors.transparent,
          width: 3,
        ),
        boxShadow: [
          BoxShadow(
            color: highlight ? Brand.secondary.withOpacity(0.3) : Colors.black.withOpacity(0.06),
            blurRadius: highlight ? 20 : 16,
            offset: Offset(0, highlight ? 8 : 6),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Brand.textDark, fontWeight: FontWeight.w700, fontSize: 20),
                ),
              ),
              if (highlight)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: Brand.secondary, borderRadius: BorderRadius.circular(8)),
                  child: const Text(
                    'Am Wurf',
                    style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Column(
            children: [
              Text(
                scoreText,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Brand.textDark,
                  fontWeight: FontWeight.w900,
                  fontSize: 72,
                  height: 1.0,
                  letterSpacing: -2,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: Brand.primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  avgText,
                  style: TextStyle(color: Brand.primary, fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Letzte Würfe',
                style: TextStyle(color: Brand.textMedium, fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.start,
                children: List.generate(3, (i) {
                  return Padding(
                    padding: EdgeInsets.only(right: i < 2 ? 8.0 : 0),
                    child: _ThrowBadge(
                      text: throwsToShow[i],
                      onTap: () => _showCorrectionDialog(context, playerId, name, i, throwsToShow[i], client),
                    ),
                  );
                }),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Brand.accent.withOpacity(0.8), Brand.accent],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Brand.accent.withOpacity(0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.emoji_events, color: Colors.white, size: 14),
                    const SizedBox(width: 6),
                    Text(
                      'Sets: 0',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Brand.primary.withOpacity(0.8), Brand.primary],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Brand.primary.withOpacity(0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.sports_score, color: Colors.white, size: 14),
                    const SizedBox(width: 6),
                    Text(
                      'Legs: 0',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ThrowBadge extends StatelessWidget {
  final String text;
  final VoidCallback? onTap;

  const _ThrowBadge({required this.text, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: text != '—' ? onTap : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Brand.primary, Brand.primaryLight]),
          borderRadius: BorderRadius.circular(10),
          boxShadow: [
            BoxShadow(color: Brand.primary.withOpacity(0.3), blurRadius: 8, offset: const Offset(0, 4)),
          ],
        ),
        child: Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14)),
      ),
    );
  }
}