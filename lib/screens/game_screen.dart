import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;

import '../models/player_stats.dart';
import '../services/pi_client_base.dart';
import '../api/score_api.dart' show ScoreApi, todayISO;
import '../widgets/app_menu.dart';  // NEU: Zentrales Menü
import 'models.dart';

class Brand {
  // Statische Akzentfarben - bleiben in beiden Modi gleich
  static const primary = Color(0xFF6366F1);
  static const primaryLight = Color(0xFF818CF8);
  static const secondary = Color(0xFF10B981);
  static const accent = Color(0xFFF59E0B);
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

class GameScreen extends StatefulWidget {
  final GameSettings settings;
  final List<PlayerModel> players;
  final String? logoAsset;
  final PiClientBase client;
  final bool showDebugControls;
  final String gameMode; // 'x01', 'shanghai', 'bestof9'

  const GameScreen({
    super.key,
    required this.settings,
    required this.players,
    this.logoAsset,
    required this.client,
    this.showDebugControls = false,
    this.gameMode = 'x01',
  });

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  int _activePlayer = 0;
  final Map<String, PlayerStats> _stats = {};
  final Map<String, List<String>> _displayThrows = {};
  final Map<String, int> _lastMirroredDarts = {};
  final Map<String, int> _setsWon = {};
  final Map<String, int> _legsWon = {};

  bool _finalized = false;
  late final PiClientBase _pi;
  final FocusNode _focusNode = FocusNode();

  // FIX: Debounce für Updates
  DateTime _lastUpdate = DateTime.now();

  // FIX: Bust-Dialog tracken, wird vom Server geschlossen (Spielerwechsel)
  bool _bustDialogOpen = false;

  // ========== RUNDEN-TRACKING (Shanghai / Best of 9) ==========
  int _currentRound = 1;
  int get _maxRounds => widget.gameMode == 'shanghai' ? 20 : widget.gameMode == 'bestof9' ? 3 : 0;
  bool get _isRoundMode => widget.gameMode == 'shanghai' || widget.gameMode == 'bestof9';
  int _lastActivePlayer = -1;
  int _activationCount = 0;

  // Shanghai-spezifisch: SDT-Tracking pro Spieler/Runde
  final Map<String, Set<String>> _shanghaiHits = {};

  // Modus-Farben
  Color get _modeColor1 => widget.gameMode == 'shanghai'
      ? const Color(0xFF10B981)
      : widget.gameMode == 'bestof9'
      ? const Color(0xFF8B5CF6)
      : Brand.primary;
  Color get _modeColor2 => widget.gameMode == 'shanghai'
      ? const Color(0xFF059669)
      : widget.gameMode == 'bestof9'
      ? const Color(0xFF7C3AED)
      : Brand.primaryLight;
  String get _modeLabel => widget.gameMode == 'shanghai'
      ? 'Shanghai'
      : widget.gameMode == 'bestof9'
      ? 'Best of 9'
      : 'X01';

  bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void initState() {
    super.initState();

    final startScore = widget.gameMode == 'x01' ? widget.settings.points : 0;

    for (final p in widget.players) {
      _stats[p.id] = PlayerStats(
        score: startScore,
        sum: 0,
        darts: 0,
        lastThree: const ['--', '--', '--'],
        active: false,
      );
      _displayThrows[p.id] = ['--', '--', '--'];
      _lastMirroredDarts[p.id] = 0;
      _setsWon[p.id] = 0;
      _legsWon[p.id] = 0;
      if (widget.gameMode == 'shanghai') {
        _shanghaiHits[p.id] = {};
      }
    }

    _pi = widget.client;

    _pi.onPlayerUpdate = (playerId, stats) {
      if (!mounted) return;

      final prev = _stats[playerId];
      final wasActive = prev?.active ?? false;
      final activeChanged = stats.active != wasActive;

      if (!activeChanged) {
        final now = DateTime.now();
        if (now.difference(_lastUpdate).inMilliseconds < 50) return;
        _lastUpdate = now;
      }

      final hasChanged = prev == null ||
          prev.score != stats.score ||
          prev.active != stats.active ||
          prev.darts != stats.darts ||
          !_listEquals(prev.lastThree, stats.lastThree);

      if (!hasChanged) return;

      _stats[playerId] = stats;

      if (stats.active && !wasActive) {
        // Bust-Dialog automatisch schliessen bei Spielerwechsel
        if (_bustDialogOpen && mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
          _bustDialogOpen = false;
        }

        _lastMirroredDarts[playerId] = stats.darts;
        _displayThrows[playerId] = List<String>.from(stats.lastThree);
        final idx = widget.players.indexWhere((p) => p.id == playerId);
        if (idx != -1) {
          if (_isRoundMode && idx == 0) {
            _activationCount++;
            final newRound = _activationCount;

            if (widget.gameMode == 'bestof9' && newRound > _maxRounds) {
              _triggerRoundBasedGameOver();
              return;
            }

            if (newRound != _currentRound && newRound <= _maxRounds) {
              _currentRound = newRound;
              if (widget.gameMode == 'shanghai') {
                for (final p in widget.players) {
                  _shanghaiHits[p.id] = {};
                }
              }
            }
          }
          _lastActivePlayer = idx;
          _activePlayer = idx;
        }
      } else {
        final baseline = _lastMirroredDarts[playerId] ?? 0;
        if (stats.darts >= baseline) {
          _displayThrows[playerId] = List<String>.from(stats.lastThree);
          _lastMirroredDarts[playerId] = stats.darts;
        }

        if (widget.gameMode == 'shanghai' && stats.active) {
          _updateShanghaiHits(playerId, stats.lastThree);
        }
      }

      setState(() {});
    };

    _pi.onBust = (playerId) {
      if (!mounted) return;
      final playerName = _getPlayerName(playerId);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showBustDialog(playerName);
      });
    };

    _pi.onLegWon = (playerId, legsWon, legsNeeded) {
      if (!mounted) return;
      _legsWon[playerId] = legsWon;
      // NICHT hier Würfe löschen - erst nach Bestätigung!
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showLegWonConfirmation(playerId, legsWon, legsNeeded);
      });
    };

    _pi.onSetWon = (playerId, setsWon, setsNeeded) {
      if (!mounted) return;
      _setsWon[playerId] = setsWon;
      // legsWon erst nach Bestätigung zurücksetzen!
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showSetWonConfirmation(playerId, setsWon, setsNeeded);
      });
    };

    _pi.onGameOver = (results) {
      if (!mounted) return;
      _finalizeGame(results);
    };

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _pi.connect();
      _pi.sendRoster(
        widget.players.map((p) => {'id': p.id, 'name': p.name}).toList(),
        startingScore: startScore,
        checkout: widget.gameMode == 'x01' ? widget.settings.checkout : widget.gameMode == 'shanghai' ? 'Shanghai' : 'Best of 9',
        bestOfSets: widget.gameMode == 'x01' ? widget.settings.bestOfSets : 1,
        legsPerSet: widget.gameMode == 'x01' ? widget.settings.legsPerSet : 1,
      );
    });
  }

  void _updateShanghaiHits(String playerId, List<String> lastThree) {
    final targetNum = _currentRound;
    final hits = _shanghaiHits[playerId] ?? {};

    for (final t in lastThree) {
      if (t == '--' || t == 'Miss' || t == '0') continue;
      final upper = t.toUpperCase().trim();
      if (upper == 'S$targetNum' || upper == '$targetNum') hits.add('S');
      if (upper == 'D$targetNum') hits.add('D');
      if (upper == 'T$targetNum') hits.add('T');
    }
    _shanghaiHits[playerId] = hits;
  }

  bool _hasShanghaiWin(String playerId) {
    final hits = _shanghaiHits[playerId] ?? {};
    return hits.contains('S') && hits.contains('D') && hits.contains('T');
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _pi.onPlayerUpdate = null;
    _pi.onBust = null;
    _pi.onLegWon = null;
    _pi.onSetWon = null;
    _pi.onGameOver = null;
    _pi.onConnectionStatusChange = null;

    if (widget.showDebugControls) {
      _pi.dispose();
    }

    super.dispose();
  }

  String _getPlayerName(String playerId) {
    return widget.players.firstWhere((p) => p.id == playerId, orElse: () => PlayerModel(id: playerId, name: 'Unknown')).name;
  }

  // ========== BUST DIALOG (wird vom Server geschlossen) ==========
  void _showBustDialog(String playerName) {
    final theme = Theme.of(context);
    _bustDialogOpen = true;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: theme.cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 320),
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [Colors.red.shade600, Colors.red.shade800]),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.close, size: 60, color: Colors.white),
              ),
              const SizedBox(height: 24),
              Text('ÜBERWORFEN!', style: TextStyle(color: Colors.red.shade700, fontSize: 28, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              Text(playerName, style: TextStyle(color: theme.colorScheme.onSurface, fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(12)),
                child: Text('Zug beendet', style: TextStyle(color: Colors.red.shade700, fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      ),
    ).then((_) {
      _bustDialogOpen = false;
    });
    // Kein Delay - Dialog wird vom Server geschlossen (Spielerwechsel/Darts entfernt)
  }

  // ========== LEG WON: Erst Bestätigung, dann 2s Feier ==========
  void _showLegWonConfirmation(String playerId, int legsWon, int legsNeeded) {
    final playerName = _getPlayerName(playerId);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final lastThrows = List<String>.from(_displayThrows[playerId] ?? ['--', '--', '--']);
    final outerContext = context; // fuer Korrektur-Dialog nach Pop

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => Dialog(
        backgroundColor: theme.cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 320),
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Brand.secondary.withOpacity(0.15), shape: BoxShape.circle),
                child: Icon(Icons.check_circle_outline_rounded, size: 40, color: Brand.secondary),
              ),
              const SizedBox(height: 14),
              Text('Leg gewonnen?', style: TextStyle(color: theme.colorScheme.onSurface, fontSize: 21, fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              Text(playerName, style: TextStyle(color: Brand.primary, fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withOpacity(0.08) : const Color(0xFFF5F7FA),
                  borderRadius: BorderRadius.circular(12),
                  border: isDark ? Border.all(color: Colors.white.withOpacity(0.1), width: 1) : null,
                ),
                child: Column(
                  children: [
                    Text('Antippen zum Korrigieren', style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.45), fontSize: 10, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(3, (i) {
                        final t = lastThrows[i];
                        final isActive = t != '--';
                        return GestureDetector(
                          onTap: isActive ? () {
                            Navigator.pop(dialogCtx, null);
                            _showCorrectionDialog(outerContext, playerId, playerName, i, t, _pi, 1.0);
                          } : null,
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: isDark ? Colors.white.withOpacity(0.1) : Colors.white,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: isActive ? Brand.primary.withOpacity(0.4) : Colors.grey.withOpacity(0.2), width: 1.5),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(t, style: TextStyle(color: isActive ? theme.colorScheme.onSurface : theme.colorScheme.onSurface.withOpacity(0.3), fontSize: 15, fontWeight: FontWeight.w700)),
                                if (isActive) Icon(Icons.edit_rounded, size: 10, color: Brand.primary.withOpacity(0.5)),
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text('Stimmen die erkannten Würfe?', style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontSize: 12, fontWeight: FontWeight.w500), textAlign: TextAlign.center),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.pop(dialogCtx, true),
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Bestätigen', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Brand.secondary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ).then((confirmed) async {
      if (confirmed == true && mounted) {
        _showLegWonCelebration(playerId, playerName, legsWon, legsNeeded);
      }
    });
  }

  void _showLegWonCelebration(String playerId, String playerName, int legsWon, int legsNeeded) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: theme.cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(colors: [Brand.secondary, Color(0xFF059669)]),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.emoji_events, size: 60, color: Colors.white),
              ),
              const SizedBox(height: 24),
              Text('Leg gewonnen!', style: TextStyle(color: theme.colorScheme.onSurface, fontSize: 28, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              Text(playerName, style: TextStyle(color: Brand.primary, fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withOpacity(0.1) : const Color(0xFFF5F7FA),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.sports_score, color: Brand.primary, size: 24),
                    const SizedBox(width: 8),
                    Text('Legs: $legsWon / $legsNeeded', style: TextStyle(color: theme.colorScheme.onSurface, fontSize: 20, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text('Nächstes Leg startet...', style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontSize: 14, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
    Future.delayed(const Duration(seconds: 2), () async {
      if (mounted && Navigator.canPop(context)) {
        Navigator.of(context).pop();
        // Jetzt erst Würfe löschen (nach Bestätigung)
        for (final p in widget.players) {
          _displayThrows[p.id] = ['--', '--', '--'];
        }
        setState(() {});
        await _pi.sendLegConfirmed(playerId);
      }
    });
  }

  // ========== SET WON: Erst Bestätigung, dann 2s Feier ==========
  void _showSetWonConfirmation(String playerId, int setsWon, int setsNeeded) {
    final playerName = _getPlayerName(playerId);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final lastThrows = List<String>.from(_displayThrows[playerId] ?? ['--', '--', '--']);
    final outerContext = context;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => Dialog(
        backgroundColor: theme.cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 320),
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Brand.accent.withOpacity(0.15), shape: BoxShape.circle),
                child: Icon(Icons.check_circle_outline_rounded, size: 40, color: Brand.accent),
              ),
              const SizedBox(height: 14),
              Text('Set gewonnen?', style: TextStyle(color: theme.colorScheme.onSurface, fontSize: 21, fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              Text(playerName, style: TextStyle(color: Brand.primary, fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withOpacity(0.08) : const Color(0xFFF5F7FA),
                  borderRadius: BorderRadius.circular(12),
                  border: isDark ? Border.all(color: Colors.white.withOpacity(0.1), width: 1) : null,
                ),
                child: Column(
                  children: [
                    Text('Antippen zum Korrigieren', style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.45), fontSize: 10, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(3, (i) {
                        final t = lastThrows[i];
                        final isActive = t != '--';
                        return GestureDetector(
                          onTap: isActive ? () {
                            Navigator.pop(dialogCtx, null);
                            _showCorrectionDialog(outerContext, playerId, playerName, i, t, _pi, 1.0);
                          } : null,
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: isDark ? Colors.white.withOpacity(0.1) : Colors.white,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: isActive ? Brand.accent.withOpacity(0.4) : Colors.grey.withOpacity(0.2), width: 1.5),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(t, style: TextStyle(color: isActive ? theme.colorScheme.onSurface : theme.colorScheme.onSurface.withOpacity(0.3), fontSize: 15, fontWeight: FontWeight.w700)),
                                if (isActive) Icon(Icons.edit_rounded, size: 10, color: Brand.accent.withOpacity(0.5)),
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text('Stimmen die erkannten Würfe?', style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontSize: 12, fontWeight: FontWeight.w500), textAlign: TextAlign.center),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.pop(dialogCtx, true),
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Bestätigen', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Brand.accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ).then((confirmed) async {
      if (confirmed == true && mounted) {
        _showSetWonCelebration(playerId, playerName, setsWon, setsNeeded);
      }
    });
  }

  void _showSetWonCelebration(String playerId, String playerName, int setsWon, int setsNeeded) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: theme.cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(colors: [Brand.accent, Color(0xFFD97706)]),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.emoji_events, size: 60, color: Colors.white),
              ),
              const SizedBox(height: 24),
              Text('Set gewonnen!', style: TextStyle(color: theme.colorScheme.onSurface, fontSize: 28, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              Text(playerName, style: TextStyle(color: Brand.primary, fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withOpacity(0.1) : const Color(0xFFF5F7FA),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.emoji_events, color: Brand.accent, size: 24),
                    const SizedBox(width: 8),
                    Text('Sets: $setsWon / $setsNeeded', style: TextStyle(color: theme.colorScheme.onSurface, fontSize: 20, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text('Nächstes Set startet...', style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontSize: 14, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
    Future.delayed(const Duration(seconds: 2), () async {
      if (mounted && Navigator.canPop(context)) {
        Navigator.of(context).pop();
        // Jetzt erst Würfe löschen und Legs zurücksetzen (nach Bestätigung)
        for (final p in widget.players) {
          _displayThrows[p.id] = ['--', '--', '--'];
        }
        _legsWon[playerId] = 0;
        setState(() {});
        await _pi.sendSetConfirmed(playerId);
      }
    });
  }

  /// Beendet das Spiel nach Ablauf aller Runden (Best of 9)
  void _triggerRoundBasedGameOver() {
    final results = <Map<String, dynamic>>[];
    for (final p in widget.players) {
      final st = _stats[p.id];
      results.add({
        'id': p.id,
        'name': p.name,
        'score': st?.score ?? 0,
        'sum': st?.sum ?? 0,
        'avg': st?.avg ?? 0.0,
      });
    }

    results.sort((a, b) => ((b['score'] as num?) ?? 0).compareTo((a['score'] as num?) ?? 0));
    for (int i = 0; i < results.length; i++) {
      results[i]['rank'] = i + 1;
    }

    _finalizeGame(results);
  }

  Future<void> _finalizeGame(List<Map<String, dynamic>> results) async {
    if (_finalized) return;
    _finalized = true;

    // Shanghai-Sofortsieg? -> Zeige kurzen Feier-Dialog
    final shanghaiWinner = results.where((r) => r['shanghaiWin'] == true).toList();
    if (shanghaiWinner.isNotEmpty && mounted) {
      final winnerName = shanghaiWinner.first['name'] as String;
      _showShanghaiWinDialog(winnerName);
      await Future.delayed(const Duration(seconds: 3));
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    }

    try {
      final api = ScoreApi();
      final date = todayISO();

      for (final result in results) {
        final id = result['id'] as String?;
        final player = id != null
            ? widget.players.where((p) => p.id == id).firstOrNull
            : null;
        final name = result['name'] as String;
        final avatarIndex = player?.avatarIndex ?? 0;

        if (widget.gameMode == 'x01') {
          await api.saveX01Game(
            name: name,
            avatarIndex: avatarIndex,
            average: (result['avg'] as num).toDouble(),
            date: date,
          );
        } else if (widget.gameMode == 'shanghai') {
          final totalScore = (result['score'] as num?)?.toInt()
              ?? (result['sum'] as num?)?.toInt()
              ?? (result['avg'] as num?)?.round()
              ?? 0;
          final shanghaiHit = result['shanghaiWin'] == true;
          final shanghaiRound = shanghaiHit ? (result['shanghaiRound'] as int?) ?? _currentRound : null;
          await api.saveShanghaiGame(
            name: name,
            avatarIndex: avatarIndex,
            totalScore: totalScore,
            shanghaiHit: shanghaiHit,
            shanghaiRound: shanghaiRound,
            date: date,
          );
        } else if (widget.gameMode == 'bestof9') {
          final totalScore = (result['score'] as num?)?.toInt()
              ?? (result['sum'] as num?)?.toInt()
              ?? (result['avg'] as num?)?.round()
              ?? 0;
          await api.saveBestOf9Game(
            name: name,
            avatarIndex: avatarIndex,
            totalScore: totalScore,
            date: date,
          );
        }
      }
    } catch (_) {}

    if (!mounted) return;
    // avatarIndex zu jedem Result hinzufügen
    for (final result in results) {
      final id = result['id'] as String?;
      if (id != null) {
        final player = widget.players.where((p) => p.id == id).firstOrNull;
        if (player != null) {
          result['avatarIndex'] = player.avatarIndex;
        }
      }
    }
    // Direkt zum Game-Over navigieren
    Navigator.of(context).pushReplacementNamed('/gameover', arguments: {
      'settings': widget.settings,
      'results': results,
      'gameMode': widget.gameMode,
    });
  }

  void _showShanghaiWinDialog(String winnerName) {
    final theme = Theme.of(context);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: theme.cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(colors: [Color(0xFF10B981), Color(0xFF059669)]),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.auto_awesome, size: 60, color: Colors.white),
              ),
              const SizedBox(height: 24),
              Text('SHANGHAI!', style: TextStyle(color: const Color(0xFF10B981), fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: 2)),
              const SizedBox(height: 8),
              Text('Sofortsieg!', style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.7), fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: 16),
              Text(winnerName, style: TextStyle(color: theme.colorScheme.onSurface, fontSize: 28, fontWeight: FontWeight.w800)),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.gps_fixed_rounded, color: Color(0xFF10B981), size: 24),
                    const SizedBox(width: 8),
                    Text('S + D + T', style: TextStyle(color: const Color(0xFF10B981), fontSize: 20, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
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

  Future<bool> _showExitWarning(double s) async {
    final theme = Theme.of(context);
    final pad = (20 * s).clamp(14.0, 28.0);
    final titleSize = (20 * s).clamp(16.0, 26.0);
    final bodySize = (15 * s).clamp(12.0, 20.0);
    final iconSize = (24 * s).clamp(18.0, 32.0);
    final radius = (20 * s).clamp(14.0, 28.0);

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: theme.cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
        title: Row(
          children: [
            Container(
              padding: EdgeInsets.all(pad * 0.4),
              decoration: BoxDecoration(color: Colors.red.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
              child: Icon(Icons.warning_rounded, color: Colors.red, size: iconSize),
            ),
            SizedBox(width: pad * 0.6),
            Text('Spiel beenden?', style: TextStyle(color: theme.colorScheme.onSurface, fontSize: titleSize, fontWeight: FontWeight.w800)),
          ],
        ),
        content: Text(
          'Möchtest du das laufende Spiel wirklich beenden? Alle Fortschritte gehen verloren.',
          style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontSize: bodySize, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Abbrechen', style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontWeight: FontWeight.w600, fontSize: bodySize)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              padding: EdgeInsets.symmetric(horizontal: pad, vertical: pad * 0.6),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('Spiel beenden', style: TextStyle(fontWeight: FontWeight.w700, fontSize: bodySize)),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  void _openMenu(double s) {
    AppMenu.show(
      context,
      currentRoute: widget.gameMode == 'x01' ? '/game' : '/${widget.gameMode}',
      onNavigateAway: () async {
        final shouldExit = await _showExitWarning(s);
        if (shouldExit && mounted) {
          _pi.onPlayerUpdate = null;
          _pi.onBust = null;
          _pi.onLegWon = null;
          _pi.onSetWon = null;
          _pi.onGameOver = null;

          if (widget.showDebugControls) {
            await _pi.dispose();
          }

          if (mounted) {
            Navigator.of(context).pushNamedAndRemoveUntil('/start', (route) => false);
          }
        }
      },
    );
  }

  void _showHelpDialog(BuildContext context, double s) {
    final theme = Theme.of(context);
    final pad = (20 * s).clamp(14.0, 28.0);
    final titleSize = (22 * s).clamp(16.0, 28.0);
    final bodySize = (14 * s).clamp(11.0, 18.0);
    final iconSize = (24 * s).clamp(18.0, 32.0);
    final radius = (20 * s).clamp(14.0, 28.0);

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
                  gradient: LinearGradient(colors: [_modeColor1, _modeColor2]),
                  borderRadius: BorderRadius.only(topLeft: Radius.circular(radius), topRight: Radius.circular(radius)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.help_rounded, color: Colors.white, size: iconSize),
                    SizedBox(width: pad * 0.6),
                    Expanded(child: Text('Spielhilfe - $_modeLabel', style: TextStyle(color: Colors.white, fontSize: titleSize, fontWeight: FontWeight.w800))),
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
                    children: _buildHelpItems(iconSize, bodySize, pad, theme),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildHelpItems(double iconSize, double bodySize, double pad, ThemeData theme) {
    if (widget.gameMode == 'shanghai') {
      return [
        _buildHelpItem(Icons.repeat_rounded, '20 Runden', 'In Runde 1 zählt nur die 1, in Runde 2 die 2, usw. bis Runde 20.', iconSize, bodySize, pad, theme),
        SizedBox(height: pad * 0.8),
        _buildHelpItem(Icons.calculate_rounded, 'Punkte', 'Single x1, Double x2, Triple x3 - multipliziert mit der Rundenzahl.', iconSize, bodySize, pad, theme),
        SizedBox(height: pad * 0.8),
        _buildHelpItem(Icons.emoji_events_rounded, 'Shanghai!', 'Wer in einer Runde Single + Double + Triple der Rundenzahl trifft, gewinnt sofort!', iconSize, bodySize, pad, theme),
        SizedBox(height: pad * 0.8),
        _buildHelpItem(Icons.leaderboard_rounded, 'Gewinner', 'Nach 20 Runden gewinnt der Spieler mit den meisten Punkten.', iconSize, bodySize, pad, theme),
      ];
    } else if (widget.gameMode == 'bestof9') {
      return [
        _buildHelpItem(Icons.sports_score_rounded, '3 Runden x 3 Darts', '3 Runden mit je 3 Darts - insgesamt 9 Darts pro Spieler.', iconSize, bodySize, pad, theme),
        SizedBox(height: pad * 0.8),
        _buildHelpItem(Icons.ads_click_rounded, 'Alle Felder zählen', 'Jeder Treffer auf dem Board bringt Punkte - wirf auf deine Lieblingsfelder.', iconSize, bodySize, pad, theme),
        SizedBox(height: pad * 0.8),
        _buildHelpItem(Icons.trending_up_rounded, 'Punkte sammeln', 'Versuche in jeder Runde so viele Punkte wie möglich zu sammeln.', iconSize, bodySize, pad, theme),
        SizedBox(height: pad * 0.8),
        _buildHelpItem(Icons.emoji_events_rounded, 'Gewinner', 'Nach 9 Darts gewinnt der Spieler mit den meisten Punkten.', iconSize, bodySize, pad, theme),
      ];
    }
    return [
      _buildHelpItem(Icons.visibility_rounded, 'Aktiver Spieler', 'Der aktive Spieler wird mit grünem Rahmen und "Am Wurf" Badge angezeigt.', iconSize, bodySize, pad, theme),
      SizedBox(height: pad * 0.8),
      _buildHelpItem(Icons.track_changes_rounded, 'Würfe', 'Die letzten 3 Würfe werden unten als farbige Badges angezeigt. Klicke auf einen Wurf um ihn zu korrigieren.', iconSize, bodySize, pad, theme),
      SizedBox(height: pad * 0.8),
      _buildHelpItem(Icons.swap_horiz_rounded, 'Spielerwechsel', widget.showDebugControls ? 'Drücke Taste "M" um zum nächsten Spieler zu wechseln.' : 'Nach 3 Würfen drücke den Taster am Gerät zum Wechseln.', iconSize, bodySize, pad, theme),
      SizedBox(height: pad * 0.8),
      _buildHelpItem(Icons.emoji_events_rounded, 'Gewinner', 'Das Spiel endet automatisch wenn ein Spieler genau 0 Punkte erreicht.', iconSize, bodySize, pad, theme),
    ];
  }

  Widget _buildHelpItem(IconData icon, String title, String text, double iconSize, double bodySize, double pad, ThemeData theme) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: EdgeInsets.all(pad * 0.4),
          decoration: BoxDecoration(color: _modeColor1.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, color: _modeColor1, size: iconSize * 0.85),
        ),
        SizedBox(width: pad * 0.6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(color: theme.colorScheme.onSurface, fontSize: bodySize * 1.1, fontWeight: FontWeight.w700)),
              SizedBox(height: 4),
              Text(text, style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontSize: bodySize, height: 1.4)),
            ],
          ),
        ),
      ],
    );
  }

  // ========== SETTINGS BAR pro Modus ==========
  Widget _buildSettingsBar({
    required double pad, required double gap, required double radius,
    required double settingIconSize, required double settingLabelSize,
    required double settingValueSize, required bool isDark,
  }) {
    if (widget.gameMode == 'shanghai') {
      return Row(
        children: [
          Expanded(child: _SettingChipColored(icon: Icons.auto_awesome_rounded, label: 'Modus', value: 'Shanghai', color: _modeColor1, iconSize: settingIconSize, labelSize: settingLabelSize, valueSize: settingValueSize, pad: pad)),
          SizedBox(width: gap * 0.4),
          Expanded(child: _SettingChipColored(icon: Icons.repeat_rounded, label: 'Runde', value: '$_currentRound / $_maxRounds', color: const Color(0xFF3B82F6), iconSize: settingIconSize, labelSize: settingLabelSize, valueSize: settingValueSize, pad: pad)),
          SizedBox(width: gap * 0.4),
          Expanded(child: _SettingChipColored(icon: Icons.gps_fixed_rounded, label: 'Ziel', value: '$_currentRound', color: const Color(0xFFEF4444), iconSize: settingIconSize, labelSize: settingLabelSize, valueSize: settingValueSize, pad: pad)),
          SizedBox(width: gap * 0.4),
          Expanded(child: _SettingChipColored(icon: Icons.calculate_rounded, label: 'Felder', value: 'S$_currentRound - D$_currentRound - T$_currentRound', color: Brand.accent, iconSize: settingIconSize, labelSize: settingLabelSize, valueSize: settingValueSize, pad: pad)),
        ],
      );
    } else if (widget.gameMode == 'bestof9') {
      return Row(
        children: [
          Expanded(child: _SettingChipColored(icon: Icons.filter_9_plus_rounded, label: 'Modus', value: 'Best of 9', color: _modeColor1, iconSize: settingIconSize, labelSize: settingLabelSize, valueSize: settingValueSize, pad: pad)),
          SizedBox(width: gap * 0.4),
          Expanded(child: _SettingChipColored(icon: Icons.repeat_rounded, label: 'Runde', value: '$_currentRound / $_maxRounds', color: const Color(0xFF3B82F6), iconSize: settingIconSize, labelSize: settingLabelSize, valueSize: settingValueSize, pad: pad)),
          SizedBox(width: gap * 0.4),
          Expanded(child: _SettingChipColored(icon: Icons.ads_click_rounded, label: 'Darts', value: '9 gesamt', color: Brand.secondary, iconSize: settingIconSize, labelSize: settingLabelSize, valueSize: settingValueSize, pad: pad)),
          SizedBox(width: gap * 0.4),
          Expanded(child: _SettingChipColored(icon: Icons.trending_up_rounded, label: 'Ziel', value: 'Max Punkte', color: Brand.accent, iconSize: settingIconSize, labelSize: settingLabelSize, valueSize: settingValueSize, pad: pad)),
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: _SettingChipColored(icon: Icons.flag_rounded, label: 'Score', value: '${widget.settings.points}', color: Brand.primary, iconSize: settingIconSize, labelSize: settingLabelSize, valueSize: settingValueSize, pad: pad)),
        SizedBox(width: gap * 0.4),
        Expanded(child: _SettingChipColored(icon: Icons.check_circle_outline, label: 'Checkout', value: widget.settings.checkout.replaceAll(' Out', ''), color: Brand.secondary, iconSize: settingIconSize, labelSize: settingLabelSize, valueSize: settingValueSize, pad: pad)),
        SizedBox(width: gap * 0.4),
        Expanded(child: _SettingChipColored(icon: Icons.emoji_events_outlined, label: 'Sets', value: 'Best-of ${widget.settings.bestOfSets}', color: Brand.accent, iconSize: settingIconSize, labelSize: settingLabelSize, valueSize: settingValueSize, pad: pad)),
        SizedBox(width: gap * 0.4),
        Expanded(child: _SettingChipColored(icon: Icons.sports_score_rounded, label: 'Legs', value: '${widget.settings.legsPerSet}', color: Color(0xFFEC4899), iconSize: settingIconSize, labelSize: settingLabelSize, valueSize: settingValueSize, pad: pad)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final mq = MediaQuery.of(context);
    final h = mq.size.height - mq.padding.top - mq.padding.bottom;
    final w = mq.size.width - mq.padding.left - mq.padding.right;

    final isLandscape = w > h;
    final isTouchDevice = kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android);
    final isPhoneLandscape = isTouchDevice && isLandscape && h < 500;

    if (h < 250 || isPhoneLandscape) {
      return Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.screen_rotation_rounded, size: 48, color: _modeColor1),
                const SizedBox(height: 16),
                Text('Bitte drehen', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: theme.colorScheme.onSurface)),
                const SizedBox(height: 8),
                Text('Für eine bessere Ansicht', style: TextStyle(fontSize: 14, color: theme.colorScheme.onSurface.withOpacity(0.6))),
              ],
            ),
          ),
        ),
      );
    }

    final hs = (h / 700).clamp(0.3, 2.0);
    final ws = (w / 450).clamp(0.3, 1.8);
    final s = (hs * 0.7 + ws * 0.3).clamp(0.3, 2.0);

    final isPhone = w < 600;
    final isTablet = w >= 600 && w < 1000;
    final isDesktop = w >= 1000;

    final phoneScale = isPhone ? 0.65 : 1.0;
    final desktopHeightScale = isDesktop ? (h / 900).clamp(0.7, 1.2) : 1.0;

    final pad = (18 * s * phoneScale).clamp(4.0, 42.0);
    final gap = (16 * s * phoneScale).clamp(3.0, 40.0);
    final iconSize = (24 * s * phoneScale).clamp(10.0, 50.0);
    final iconPad = (10 * s * phoneScale).clamp(3.0, 22.0);
    final titleSize = (22 * s * phoneScale).clamp(9.0, 46.0);
    final labelSize = (15 * s * phoneScale).clamp(7.0, 30.0);
    final radius = (18 * s * phoneScale).clamp(4.0, 38.0);

    final scoreSize = isPhone ? (95 * s).clamp(75.0, 110.0) : isTablet ? (95 * s).clamp(80.0, 120.0) : (85 * s * desktopHeightScale).clamp(55.0, 110.0);
    final nameSize = isPhone ? (26 * s).clamp(20.0, 32.0) : isDesktop ? (20 * s * desktopHeightScale).clamp(14.0, 28.0) : (20 * s).clamp(16.0, 28.0);
    final avgSize = isPhone ? (22 * s).clamp(18.0, 28.0) : isTablet ? (24 * s).clamp(20.0, 32.0) : (32 * s * desktopHeightScale).clamp(22.0, 42.0);
    final throwSize = isPhone ? (14 * s).clamp(11.0, 17.0) : isDesktop ? (12 * s * desktopHeightScale).clamp(9.0, 15.0) : (12 * s).clamp(10.0, 15.0);
    final badgeSize = isPhone ? (13 * s).clamp(11.0, 16.0) : isDesktop ? (12 * s * desktopHeightScale).clamp(9.0, 16.0) : (12 * s).clamp(10.0, 16.0);

    final settingIconSize = isPhone ? (10 * s).clamp(8.0, 14.0) : (16 * s).clamp(12.0, 22.0);
    final settingLabelSize = isPhone ? (7 * s).clamp(6.0, 9.0) : (10 * s).clamp(8.0, 14.0);
    final settingValueSize = isPhone ? (8 * s).clamp(7.0, 11.0) : (13 * s).clamp(10.0, 18.0);

    final isWide = (isDesktop || (isTablet && isLandscape)) && h >= 400;

    final headerIcon = widget.gameMode == 'shanghai' ? Icons.auto_awesome_rounded : widget.gameMode == 'bestof9' ? Icons.filter_9_plus_rounded : Icons.sports_esports;
    final headerTitle = _modeLabel;
    final headerSubtitle = widget.gameMode == 'shanghai'
        ? 'Runde $_currentRound - Ziel: $_currentRound'
        : widget.gameMode == 'bestof9'
        ? 'Runde $_currentRound von $_maxRounds  -  9 Darts gesamt'
        : 'Spiele mit deinen Freunden';

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, dynamic result) async {
        if (didPop) return;
        final shouldExit = await _showExitWarning(s);
        if (shouldExit && mounted) {
          _pi.onPlayerUpdate = null;
          _pi.onBust = null;
          _pi.onLegWon = null;
          _pi.onSetWon = null;
          _pi.onGameOver = null;

          if (widget.showDebugControls) {
            await _pi.dispose();
          }

          if (mounted) {
            Navigator.of(context).pop();
          }
        }
      },
      child: KeyboardListener(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: Scaffold(
          backgroundColor: theme.scaffoldBackgroundColor,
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
                            gradient: LinearGradient(colors: [_modeColor1, _modeColor2]),
                            borderRadius: BorderRadius.circular(iconPad + 4),
                          ),
                          child: Icon(headerIcon, color: Colors.white, size: iconSize),
                        ),
                        SizedBox(width: gap * 0.8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(headerTitle, style: TextStyle(fontSize: titleSize, fontWeight: FontWeight.w800, color: theme.colorScheme.onSurface)),
                              if (widget.gameMode == 'shanghai')
                                RichText(
                                  text: TextSpan(
                                    style: TextStyle(fontSize: labelSize * 0.85, color: theme.colorScheme.onSurface.withOpacity(0.6)),
                                    children: [
                                      TextSpan(text: 'Runde $_currentRound  -  Wirf auf die '),
                                      TextSpan(text: '$_currentRound'),
                                    ],
                                  ),
                                )
                              else
                                Text(headerSubtitle, style: TextStyle(fontSize: labelSize * 0.85, color: theme.colorScheme.onSurface.withOpacity(0.6))),
                            ],
                          ),
                        ),
                        GestureDetector(
                          onTap: () => _showHelpDialog(context, s),
                          child: Container(
                            padding: EdgeInsets.all(iconPad * 0.8),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF2A3444) : theme.cardColor,
                              borderRadius: BorderRadius.circular(iconPad + 2),
                              border: isDark ? Border.all(color: Colors.white.withOpacity(0.1), width: 1) : null,
                              boxShadow: isDark ? [] : [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 8, offset: const Offset(0, 2))],
                            ),
                            child: Icon(Icons.help_outline_rounded, color: theme.colorScheme.onSurface, size: iconSize),
                          ),
                        ),
                        SizedBox(width: gap * 0.4),
                        GestureDetector(
                          onTap: () => _openMenu(s),
                          child: Container(
                            padding: EdgeInsets.all(iconPad * 0.8),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF2A3444) : theme.cardColor,
                              borderRadius: BorderRadius.circular(iconPad + 2),
                              border: isDark ? Border.all(color: Colors.white.withOpacity(0.1), width: 1) : null,
                              boxShadow: isDark ? [] : [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 8, offset: const Offset(0, 2))],
                            ),
                            child: Icon(Icons.menu_rounded, color: theme.colorScheme.onSurface, size: iconSize),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // ===== SETTINGS BAR =====
                  Container(
                    padding: EdgeInsets.all(pad * 0.5),
                    margin: EdgeInsets.only(bottom: gap),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E2433) : Colors.white.withOpacity(0.5),
                      borderRadius: BorderRadius.circular(radius),
                      border: Border.all(color: isDark ? Colors.white.withOpacity(0.08) : Colors.white.withOpacity(0.8), width: 1),
                    ),
                    child: _buildSettingsBar(
                      pad: pad, gap: gap, radius: radius,
                      settingIconSize: settingIconSize, settingLabelSize: settingLabelSize,
                      settingValueSize: settingValueSize, isDark: isDark,
                    ),
                  ),

                  // ===== PLAYER CARDS =====
                  Expanded(
                    child: _buildPlayerCards(
                      isWide: isWide, isDesktop: isDesktop, s: s,
                      pad: pad, gap: gap, radius: radius,
                      scoreSize: scoreSize, nameSize: nameSize, avgSize: avgSize,
                      throwSize: throwSize, badgeSize: badgeSize,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlayerCards({
    required bool isWide, required bool isDesktop, required double s,
    required double pad, required double gap, required double radius,
    required double scoreSize, required double nameSize, required double avgSize,
    required double throwSize, required double badgeSize,
  }) {
    final n = widget.players.length;
    final scoreLabel = widget.gameMode == 'x01' ? null : 'Punkte';
    final showSetsLegs = widget.gameMode == 'x01';
    final showAverage = widget.gameMode == 'x01' || widget.gameMode == 'bestof9';

    if (n == 1) {
      final p = widget.players[0];
      return _PlayerCard(
        playerId: p.id, name: p.name, avatarIndex: p.avatarIndex, settings: widget.settings,
        highlight: true, stats: _stats[p.id], throwsToShow: _displayThrows[p.id] ?? ['--', '--', '--'],
        client: _pi, setsWon: _setsWon[p.id] ?? 0, legsWon: _legsWon[p.id] ?? 0,
        isDesktop: isDesktop, s: s, pad: pad, radius: radius,
        scoreSize: scoreSize, nameSize: nameSize, avgSize: avgSize, throwSize: throwSize, badgeSize: badgeSize,
        onDoubleTap: _manualNextPlayer,
        gameMode: widget.gameMode, modeColor: _modeColor1, scoreLabel: scoreLabel, showSetsLegs: showSetsLegs, showAverage: showAverage,
      );
    }

    if (n == 2) {
      if (isWide) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _PlayerCard(playerId: widget.players[0].id, name: widget.players[0].name, avatarIndex: widget.players[0].avatarIndex, settings: widget.settings, highlight: _activePlayer == 0, stats: _stats[widget.players[0].id], throwsToShow: _displayThrows[widget.players[0].id] ?? ['--', '--', '--'], client: _pi, setsWon: _setsWon[widget.players[0].id] ?? 0, legsWon: _legsWon[widget.players[0].id] ?? 0, isDesktop: isDesktop, s: s, pad: pad, radius: radius, scoreSize: scoreSize, nameSize: nameSize, avgSize: avgSize, throwSize: throwSize, badgeSize: badgeSize, onDoubleTap: _manualNextPlayer, gameMode: widget.gameMode, modeColor: _modeColor1, scoreLabel: scoreLabel, showSetsLegs: showSetsLegs, showAverage: showAverage)),
            SizedBox(width: gap),
            Expanded(child: _PlayerCard(playerId: widget.players[1].id, name: widget.players[1].name, avatarIndex: widget.players[1].avatarIndex, settings: widget.settings, highlight: _activePlayer == 1, stats: _stats[widget.players[1].id], throwsToShow: _displayThrows[widget.players[1].id] ?? ['--', '--', '--'], client: _pi, setsWon: _setsWon[widget.players[1].id] ?? 0, legsWon: _legsWon[widget.players[1].id] ?? 0, isDesktop: isDesktop, s: s, pad: pad, radius: radius, scoreSize: scoreSize, nameSize: nameSize, avgSize: avgSize, throwSize: throwSize, badgeSize: badgeSize, onDoubleTap: _manualNextPlayer, gameMode: widget.gameMode, modeColor: _modeColor1, scoreLabel: scoreLabel, showSetsLegs: showSetsLegs, showAverage: showAverage)),
          ],
        );
      } else {
        return _MobilePlayerPager(players: widget.players, activePlayer: _activePlayer, stats: _stats, displayThrows: _displayThrows, setsWon: _setsWon, legsWon: _legsWon, settings: widget.settings, client: _pi, isDesktop: isDesktop, s: s, pad: pad, gap: gap, radius: radius, scoreSize: scoreSize, nameSize: nameSize, avgSize: avgSize, throwSize: throwSize, badgeSize: badgeSize, onDoubleTap: _manualNextPlayer, gameMode: widget.gameMode, modeColor: _modeColor1, scoreLabel: scoreLabel, showSetsLegs: showSetsLegs, showAverage: showAverage);
      }
    }

    if (isWide) {
      return _WidePlayerPager(players: widget.players, activePlayer: _activePlayer, stats: _stats, displayThrows: _displayThrows, setsWon: _setsWon, legsWon: _legsWon, settings: widget.settings, client: _pi, isDesktop: isDesktop, s: s, pad: pad, gap: gap, radius: radius, scoreSize: scoreSize, nameSize: nameSize, avgSize: avgSize, throwSize: throwSize, badgeSize: badgeSize, onDoubleTap: _manualNextPlayer, gameMode: widget.gameMode, modeColor: _modeColor1, scoreLabel: scoreLabel, showSetsLegs: showSetsLegs, showAverage: showAverage);
    } else {
      return _MobilePlayerPager(players: widget.players, activePlayer: _activePlayer, stats: _stats, displayThrows: _displayThrows, setsWon: _setsWon, legsWon: _legsWon, settings: widget.settings, client: _pi, isDesktop: isDesktop, s: s, pad: pad, gap: gap, radius: radius, scoreSize: scoreSize, nameSize: nameSize, avgSize: avgSize, throwSize: throwSize, badgeSize: badgeSize, onDoubleTap: _manualNextPlayer, gameMode: widget.gameMode, modeColor: _modeColor1, scoreLabel: scoreLabel, showSetsLegs: showSetsLegs, showAverage: showAverage);
    }
  }
}

// ============ SETTING CHIP COLORED =============
class _SettingChipColored extends StatelessWidget {
  final IconData icon; final String label; final String value; final Color color;
  final double iconSize; final double labelSize; final double valueSize; final double pad;
  const _SettingChipColored({required this.icon, required this.label, required this.value, required this.color, required this.iconSize, required this.labelSize, required this.valueSize, required this.pad});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: pad * 0.4, vertical: pad * 0.3),
      decoration: BoxDecoration(color: color.withOpacity(0.15), borderRadius: BorderRadius.circular(10), border: Border.all(color: color.withOpacity(0.3), width: 1.5)),
      child: Row(children: [
        Container(padding: EdgeInsets.all(pad * 0.2), decoration: BoxDecoration(color: color.withOpacity(0.25), borderRadius: BorderRadius.circular(6)), child: Icon(icon, color: color, size: iconSize)),
        SizedBox(width: pad * 0.3),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: TextStyle(color: color.withOpacity(0.8), fontSize: labelSize, fontWeight: FontWeight.w600)),
          Text(value, style: TextStyle(color: color, fontSize: valueSize, fontWeight: FontWeight.w800), maxLines: 1, overflow: TextOverflow.ellipsis),
        ])),
      ]),
    );
  }
}

// ============ WIDE PLAYER PAGER (2 Karten pro Seite) ============
class _WidePlayerPager extends StatefulWidget {
  final List<PlayerModel> players; final int activePlayer; final Map<String, PlayerStats> stats;
  final Map<String, List<String>> displayThrows; final Map<String, int> setsWon; final Map<String, int> legsWon;
  final GameSettings settings; final PiClientBase client; final bool isDesktop;
  final double s, pad, gap, radius, scoreSize, nameSize, avgSize, throwSize, badgeSize;
  final VoidCallback? onDoubleTap; final String gameMode; final Color modeColor;
  final String? scoreLabel; final bool showSetsLegs; final bool showAverage;
  const _WidePlayerPager({required this.players, required this.activePlayer, required this.stats, required this.displayThrows, required this.setsWon, required this.legsWon, required this.settings, required this.client, required this.isDesktop, required this.s, required this.pad, required this.gap, required this.radius, required this.scoreSize, required this.nameSize, required this.avgSize, required this.throwSize, required this.badgeSize, this.onDoubleTap, required this.gameMode, required this.modeColor, this.scoreLabel, required this.showSetsLegs, this.showAverage = true});
  @override State<_WidePlayerPager> createState() => _WidePlayerPagerState();
}

class _WidePlayerPagerState extends State<_WidePlayerPager> {
  late PageController _pageController; int _currentPage = 0;
  int get _pageCount => (widget.players.length / 2).ceil();
  int get _activePlayerPage => widget.activePlayer ~/ 2;

  @override void initState() { super.initState(); _currentPage = _activePlayerPage; _pageController = PageController(initialPage: _currentPage); }
  @override void didUpdateWidget(_WidePlayerPager oldWidget) { super.didUpdateWidget(oldWidget); if (widget.activePlayer != oldWidget.activePlayer) { final targetPage = _activePlayerPage; if (targetPage != _currentPage) { _pageController.animateToPage(targetPage, duration: const Duration(milliseconds: 300), curve: Curves.easeInOut); } } }
  @override void dispose() { _pageController.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(children: [
      Expanded(child: PageView.builder(controller: _pageController, onPageChanged: (index) => setState(() => _currentPage = index), itemCount: _pageCount, itemBuilder: (context, pageIndex) {
        final fi = pageIndex * 2; final si = fi + 1; final has2 = si < widget.players.length;
        final p1 = widget.players[fi]; final p2 = has2 ? widget.players[si] : null;
        return Padding(padding: EdgeInsets.symmetric(horizontal: widget.gap * 0.2), child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: _PlayerCard(playerId: p1.id, name: p1.name, avatarIndex: p1.avatarIndex, settings: widget.settings, highlight: fi == widget.activePlayer, stats: widget.stats[p1.id], throwsToShow: widget.displayThrows[p1.id] ?? ['--', '--', '--'], client: widget.client, setsWon: widget.setsWon[p1.id] ?? 0, legsWon: widget.legsWon[p1.id] ?? 0, isDesktop: widget.isDesktop, s: widget.s, pad: widget.pad, radius: widget.radius, scoreSize: widget.scoreSize, nameSize: widget.nameSize, avgSize: widget.avgSize, throwSize: widget.throwSize, badgeSize: widget.badgeSize, onDoubleTap: widget.onDoubleTap, gameMode: widget.gameMode, modeColor: widget.modeColor, scoreLabel: widget.scoreLabel, showSetsLegs: widget.showSetsLegs, showAverage: widget.showAverage)),
          if (p2 != null) ...[SizedBox(width: widget.gap), Expanded(child: _PlayerCard(playerId: p2.id, name: p2.name, avatarIndex: p2.avatarIndex, settings: widget.settings, highlight: si == widget.activePlayer, stats: widget.stats[p2.id], throwsToShow: widget.displayThrows[p2.id] ?? ['--', '--', '--'], client: widget.client, setsWon: widget.setsWon[p2.id] ?? 0, legsWon: widget.legsWon[p2.id] ?? 0, isDesktop: widget.isDesktop, s: widget.s, pad: widget.pad, radius: widget.radius, scoreSize: widget.scoreSize, nameSize: widget.nameSize, avgSize: widget.avgSize, throwSize: widget.throwSize, badgeSize: widget.badgeSize, onDoubleTap: widget.onDoubleTap, gameMode: widget.gameMode, modeColor: widget.modeColor, scoreLabel: widget.scoreLabel, showSetsLegs: widget.showSetsLegs, showAverage: widget.showAverage))]
          else ...[SizedBox(width: widget.gap), Expanded(child: Container())],
        ]));
      })),
      SizedBox(height: widget.gap * 0.5),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: List.generate(_pageCount, (index) {
        final isActive = index == _currentPage; final hasAP = index == _activePlayerPage;
        return GestureDetector(onTap: () => _pageController.animateToPage(index, duration: const Duration(milliseconds: 300), curve: Curves.easeInOut), child: Container(margin: EdgeInsets.symmetric(horizontal: widget.gap * 0.25), width: isActive ? widget.gap * 1.5 : widget.gap * 0.5, height: widget.gap * 0.5, decoration: BoxDecoration(color: hasAP ? Brand.secondary : (isActive ? Brand.primary : theme.colorScheme.onSurface.withOpacity(0.2)), borderRadius: BorderRadius.circular(widget.gap * 0.25))));
      })),
    ]);
  }
}

// ============ MOBILE PLAYER PAGER ============
class _MobilePlayerPager extends StatefulWidget {
  final List<PlayerModel> players; final int activePlayer; final Map<String, PlayerStats> stats;
  final Map<String, List<String>> displayThrows; final Map<String, int> setsWon; final Map<String, int> legsWon;
  final GameSettings settings; final PiClientBase client; final bool isDesktop;
  final double s, pad, gap, radius, scoreSize, nameSize, avgSize, throwSize, badgeSize;
  final VoidCallback? onDoubleTap; final String gameMode; final Color modeColor;
  final String? scoreLabel; final bool showSetsLegs; final bool showAverage;
  const _MobilePlayerPager({required this.players, required this.activePlayer, required this.stats, required this.displayThrows, required this.setsWon, required this.legsWon, required this.settings, required this.client, required this.isDesktop, required this.s, required this.pad, required this.gap, required this.radius, required this.scoreSize, required this.nameSize, required this.avgSize, required this.throwSize, required this.badgeSize, this.onDoubleTap, required this.gameMode, required this.modeColor, this.scoreLabel, required this.showSetsLegs, this.showAverage = true});
  @override State<_MobilePlayerPager> createState() => _MobilePlayerPagerState();
}

class _MobilePlayerPagerState extends State<_MobilePlayerPager> {
  late PageController _pageController; int _currentPage = 0;
  @override void initState() { super.initState(); _currentPage = widget.activePlayer; _pageController = PageController(initialPage: _currentPage); }
  @override void didUpdateWidget(_MobilePlayerPager oldWidget) { super.didUpdateWidget(oldWidget); if (widget.activePlayer != oldWidget.activePlayer) { _pageController.animateToPage(widget.activePlayer, duration: const Duration(milliseconds: 300), curve: Curves.easeInOut); } }
  @override void dispose() { _pageController.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(children: [
      Expanded(child: PageView.builder(controller: _pageController, onPageChanged: (index) => setState(() => _currentPage = index), itemCount: widget.players.length, itemBuilder: (context, index) {
        final p = widget.players[index];
        return Padding(padding: EdgeInsets.symmetric(horizontal: widget.gap * 0.2), child: _PlayerCard(playerId: p.id, name: p.name, avatarIndex: p.avatarIndex, settings: widget.settings, highlight: index == widget.activePlayer, stats: widget.stats[p.id], throwsToShow: widget.displayThrows[p.id] ?? ['--', '--', '--'], client: widget.client, setsWon: widget.setsWon[p.id] ?? 0, legsWon: widget.legsWon[p.id] ?? 0, isDesktop: widget.isDesktop, s: widget.s, pad: widget.pad, radius: widget.radius, scoreSize: widget.scoreSize, nameSize: widget.nameSize, avgSize: widget.avgSize, throwSize: widget.throwSize, badgeSize: widget.badgeSize, onDoubleTap: widget.onDoubleTap, gameMode: widget.gameMode, modeColor: widget.modeColor, scoreLabel: widget.scoreLabel, showSetsLegs: widget.showSetsLegs, showAverage: widget.showAverage));
      })),
      SizedBox(height: widget.gap * 0.5),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: List.generate(widget.players.length, (index) {
        final isActive = index == _currentPage; final isAP = index == widget.activePlayer;
        return GestureDetector(onTap: () => _pageController.animateToPage(index, duration: const Duration(milliseconds: 300), curve: Curves.easeInOut), child: Container(margin: EdgeInsets.symmetric(horizontal: widget.gap * 0.25), width: isActive ? widget.gap * 1.5 : widget.gap * 0.5, height: widget.gap * 0.5, decoration: BoxDecoration(color: isAP ? Brand.secondary : (isActive ? Brand.primary : theme.colorScheme.onSurface.withOpacity(0.2)), borderRadius: BorderRadius.circular(widget.gap * 0.25))));
      })),
    ]);
  }
}

// ============ PLAYER CARD ============
class _PlayerCard extends StatelessWidget {
  final String playerId; final String name; final int? avatarIndex; final GameSettings settings;
  final bool highlight; final PlayerStats? stats; final List<String> throwsToShow; final PiClientBase client;
  final int setsWon; final int legsWon; final bool isDesktop;
  final double s, pad, radius, scoreSize, nameSize, avgSize, throwSize, badgeSize;
  final VoidCallback? onDoubleTap; final String gameMode; final Color modeColor;
  final String? scoreLabel; final bool showSetsLegs; final bool showAverage;
  const _PlayerCard({required this.playerId, required this.name, this.avatarIndex, required this.settings, this.highlight = false, this.stats, required this.throwsToShow, required this.client, this.setsWon = 0, this.legsWon = 0, required this.isDesktop, required this.s, required this.pad, required this.radius, required this.scoreSize, required this.nameSize, required this.avgSize, required this.throwSize, required this.badgeSize, this.onDoubleTap, this.gameMode = 'x01', this.modeColor = Brand.primary, this.scoreLabel, this.showSetsLegs = true, this.showAverage = true});

  int _calculateThrowValue(String throwStr) {
    if (throwStr == '--' || throwStr == 'Miss' || throwStr == '0') return 0;
    String cleaned = throwStr.toUpperCase().trim();
    int multiplier = 1;
    if (cleaned.startsWith('T')) { multiplier = 3; cleaned = cleaned.substring(1); }
    else if (cleaned.startsWith('D')) { multiplier = 2; cleaned = cleaned.substring(1); }
    else if (cleaned.startsWith('S')) { cleaned = cleaned.substring(1); }
    final number = int.tryParse(cleaned) ?? 0;
    return number * multiplier;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final st = stats;
    final scoreText = '${st?.score ?? (gameMode == 'x01' ? settings.points : 0)}';
    final avgValue = st?.avg ?? 0.0;
    final avgText = 'Ø ${avgValue.toStringAsFixed(1)}';
    final scoreColor = gameMode == 'x01' ? Brand.primary : gameMode == 'shanghai' ? const Color(0xFF10B981) : const Color(0xFF8B5CF6);
    final avatarIdx = (avatarIndex ?? 0).clamp(0, AvatarData.avatars.length - 1);
    final avatar = AvatarData.avatars[avatarIdx];

    return GestureDetector(
      onDoubleTap: onDoubleTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius + 4),
          color: isDark ? (highlight ? const Color(0xFF1E3A2F) : const Color(0xFF1E2433)) : null,
          gradient: isDark ? null : LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: highlight ? [Brand.secondary.withOpacity(0.15), Brand.secondary.withOpacity(0.05)] : [Colors.white.withOpacity(0.9), Colors.white.withOpacity(0.7)]),
          border: Border.all(color: highlight ? Brand.secondary.withOpacity(isDark ? 0.6 : 0.5) : isDark ? Colors.white.withOpacity(0.1) : Colors.white.withOpacity(0.8), width: highlight ? 2.5 : 1.5),
          boxShadow: isDark ? [] : [BoxShadow(color: highlight ? Brand.secondary.withOpacity(0.25) : Colors.black.withOpacity(0.08), blurRadius: highlight ? 30 : 20, offset: Offset(0, highlight ? 10 : 8), spreadRadius: highlight ? 2 : 0), BoxShadow(color: Colors.white.withOpacity(0.8), blurRadius: 1, offset: const Offset(0, -1))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius + 2),
          child: Stack(children: [
            if (!isDark) ...[
              Positioned(top: -30, right: -30, child: Container(width: 120, height: 120, decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [avatar.color.withOpacity(0.2), avatar.color.withOpacity(0.0)])))),
              Positioned(bottom: -40, left: -40, child: Container(width: 150, height: 150, decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Brand.accent.withOpacity(0.1), Brand.accent.withOpacity(0.0)])))),
            ],
            Padding(
              padding: EdgeInsets.all(pad),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Container(width: nameSize * 1.8, height: nameSize * 1.8, decoration: BoxDecoration(color: avatar.color.withOpacity(isDark ? 0.2 : 0.15), borderRadius: BorderRadius.circular(nameSize * 0.5), border: Border.all(color: avatar.color, width: 2.5), boxShadow: isDark ? [] : [BoxShadow(color: avatar.color.withOpacity(0.3), blurRadius: 12, offset: const Offset(0, 4))]), child: Center(child: Icon(avatar.icon, color: avatar.color, size: nameSize * 1.0))),
                  SizedBox(width: pad * 0.6),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: theme.colorScheme.onSurface, fontWeight: FontWeight.w700, fontSize: nameSize)),
                    if (highlight) Container(margin: EdgeInsets.only(top: pad * 0.2), padding: EdgeInsets.symmetric(horizontal: pad * 0.4, vertical: pad * 0.15), decoration: BoxDecoration(gradient: LinearGradient(colors: [Brand.secondary, Brand.secondary.withOpacity(0.8)]), borderRadius: BorderRadius.circular(6), boxShadow: isDark ? [] : [BoxShadow(color: Brand.secondary.withOpacity(0.4), blurRadius: 8, offset: const Offset(0, 2))]), child: Text('Am Wurf', style: TextStyle(color: Colors.white, fontSize: badgeSize * 0.9, fontWeight: FontWeight.w700))),
                  ])),
                ]),
                Expanded(child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (scoreLabel != null) ...[Text(scoreLabel!, style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.5), fontSize: avgSize * 0.6, fontWeight: FontWeight.w600)), SizedBox(height: pad * 0.15)],
                  Text(scoreText, style: TextStyle(color: scoreColor, fontWeight: FontWeight.w900, fontSize: scoreSize, height: 1.0, letterSpacing: -2)),
                  if (showAverage) ...[SizedBox(height: pad * 0.3), Text(avgText, style: TextStyle(color: Brand.secondary, fontSize: isDesktop ? avgSize * 1.0 : avgSize * 0.8, fontWeight: FontWeight.w700))],
                ]))),
                Column(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  Text('Letzte Würfe', style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontSize: throwSize * 0.85, fontWeight: FontWeight.w600)),
                  SizedBox(height: pad * 0.3),
                  Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: List.generate(3, (i) {
                    final throwValue = _calculateThrowValue(throwsToShow[i]);
                    return Padding(padding: EdgeInsets.only(right: i < 2 ? pad * 0.4 : 0), child: SizedBox(width: (throwSize * 5.5).clamp(60.0, 110.0), child: _SimpleThrowBadge(text: throwsToShow[i], value: throwValue, onTap: () => _showCorrectionDialog(context, playerId, name, i, throwsToShow[i], client, s), fontSize: throwSize, pad: pad)));
                  })),
                ]),
                SizedBox(height: pad * 0.4),
                if (showSetsLegs)
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    _GlassPill(icon: Icons.emoji_events, label: 'Sets', value: '$setsWon', color: Brand.accent, pad: pad, fontSize: badgeSize),
                    SizedBox(width: pad * 0.4),
                    _GlassPill(icon: Icons.sports_score, label: 'Legs', value: '$legsWon', color: Brand.primary, pad: pad, fontSize: badgeSize),
                  ])
                else
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    _GlassPill(icon: Icons.trending_up_rounded, label: 'Darts', value: '${stats?.darts ?? 0}', color: modeColor, pad: pad, fontSize: badgeSize),
                    SizedBox(width: pad * 0.4),
                    _GlassPill(icon: Icons.analytics_rounded, label: 'Summe', value: '${stats?.sum ?? 0}', color: Brand.accent, pad: pad, fontSize: badgeSize),
                  ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

// ============ SIMPLE THROW BADGE ============
class _SimpleThrowBadge extends StatelessWidget {
  final String text; final int value; final VoidCallback? onTap; final double fontSize; final double pad;
  const _SimpleThrowBadge({required this.text, required this.value, this.onTap, required this.fontSize, required this.pad});

  String _getDisplayText() { final upper = text.toUpperCase().trim(); if (upper == '0' || upper == 'MISS') return 'Miss'; return text; }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context); final isDark = theme.brightness == Brightness.dark;
    final isActive = text != '--'; final displayText = _getDisplayText();
    return GestureDetector(
      onTap: isActive ? onTap : null,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: pad * 0.5, vertical: pad * 0.45),
        constraints: BoxConstraints(minHeight: fontSize * 3.5),
        decoration: BoxDecoration(
          color: isActive ? (isDark ? const Color(0xFF2A3444) : Colors.white) : (isDark ? const Color(0xFF1A2030) : Colors.grey.withOpacity(0.05)),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: isActive ? (isDark ? Colors.white.withOpacity(0.15) : const Color(0xFF9CA3AF).withOpacity(0.3)) : (isDark ? Colors.white.withOpacity(0.05) : Colors.grey.withOpacity(0.15)), width: 1),
          boxShadow: isActive && !isDark ? [BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 4, offset: const Offset(0, 2))] : [],
        ),
        child: isActive
            ? Column(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
          Text(displayText, style: TextStyle(color: theme.colorScheme.onSurface, fontWeight: FontWeight.w600, fontSize: fontSize * 1.15)),
          SizedBox(height: pad * 0.15),
          Text('$value', style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontWeight: FontWeight.w700, fontSize: fontSize * 0.95)),
        ])
            : Center(child: Text('--', style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.3), fontWeight: FontWeight.w600, fontSize: fontSize * 1.15))),
      ),
    );
  }
}

// ============ GLASS PILL ============
class _GlassPill extends StatelessWidget {
  final IconData icon; final String label; final String value; final Color color; final double pad; final double fontSize;
  const _GlassPill({required this.icon, required this.label, required this.value, required this.color, required this.pad, required this.fontSize});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context); final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: pad * 0.6, vertical: pad * 0.3),
      decoration: BoxDecoration(color: isDark ? color.withOpacity(0.2) : null, gradient: isDark ? null : LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [color.withOpacity(0.2), color.withOpacity(0.1)]), borderRadius: BorderRadius.circular(12), border: Border.all(color: color.withOpacity(isDark ? 0.4 : 0.3), width: 1.5), boxShadow: isDark ? [] : [BoxShadow(color: color.withOpacity(0.15), blurRadius: 8, offset: const Offset(0, 3))]),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: color, size: fontSize * 1.1), SizedBox(width: pad * 0.25),
        Text('$label: $value', style: TextStyle(color: color, fontSize: fontSize, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

// ============ CORRECTION DIALOG ============
void _showCorrectionDialog(BuildContext context, String playerId, String playerName, int throwIndex, String currentValue, PiClientBase client, double s) {
  final theme = Theme.of(context); final isDark = theme.brightness == Brightness.dark;
  final pad = (18 * s).clamp(12.0, 24.0); final titleSize = (16 * s).clamp(13.0, 22.0);
  final bodySize = (12 * s).clamp(10.0, 16.0); final iconSize = (18 * s).clamp(14.0, 24.0);
  final radius = (20 * s).clamp(14.0, 28.0); final buttonSize = (42 * s).clamp(34.0, 56.0);
  final numberSize = (38 * s).clamp(30.0, 48.0);
  String multiplier = 'S'; String number = '';

  showDialog(context: context, builder: (context) => StatefulBuilder(builder: (context, setState) {
    final allow25 = multiplier == 'S'; final allow50 = multiplier == 'S';
    return Dialog(backgroundColor: theme.cardColor, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
      child: Container(constraints: BoxConstraints(maxWidth: 380 * s.clamp(0.8, 1.2)), padding: EdgeInsets.all(pad),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Container(padding: EdgeInsets.all(pad * 0.4), decoration: BoxDecoration(gradient: const LinearGradient(colors: [Brand.primary, Brand.primaryLight]), borderRadius: BorderRadius.circular(10)), child: Icon(Icons.edit, color: Colors.white, size: iconSize)),
            SizedBox(width: pad * 0.5),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Wurf korrigieren', style: TextStyle(color: theme.colorScheme.onSurface, fontSize: titleSize, fontWeight: FontWeight.w800)),
              Text('Wurf ${throwIndex + 1}', style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontSize: bodySize, fontWeight: FontWeight.w500)),
            ])),
            IconButton(icon: Icon(Icons.close, color: theme.colorScheme.onSurface.withOpacity(0.6), size: iconSize), onPressed: () => Navigator.pop(context), padding: EdgeInsets.zero, constraints: const BoxConstraints()),
          ]),
          SizedBox(height: pad * 0.8),
          Container(padding: EdgeInsets.symmetric(horizontal: pad * 0.6, vertical: pad * 0.5), decoration: BoxDecoration(color: isDark ? const Color(0xFF1A2030) : const Color(0xFFF5F7FA), borderRadius: BorderRadius.circular(12), border: isDark ? Border.all(color: Colors.white.withOpacity(0.08), width: 1) : null),
              child: Column(children: [
                Text('Aktuell: $currentValue', style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontSize: bodySize, fontWeight: FontWeight.w600)),
                SizedBox(height: pad * 0.3),
                Text(number.isEmpty ? '--' : (number == '0' ? 'Miss' : (multiplier == 'S' ? number : '$multiplier$number')), style: TextStyle(color: theme.colorScheme.onSurface, fontSize: titleSize * 1.5, fontWeight: FontWeight.w900)),
              ])),
          SizedBox(height: pad * 0.6),
          Text('Multiplikator', style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontSize: bodySize, fontWeight: FontWeight.w700)),
          SizedBox(height: pad * 0.4),
          Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            _MultiplierButton(label: 'S', isSelected: multiplier == 'S', color: Brand.primary, size: buttonSize, onTap: () => setState(() => multiplier = 'S')),
            _MultiplierButton(label: 'D', isSelected: multiplier == 'D', color: Brand.secondary, size: buttonSize, onTap: () => setState(() { multiplier = 'D'; if (number == '25' || number == '50') number = ''; })),
            _MultiplierButton(label: 'T', isSelected: multiplier == 'T', color: Brand.accent, size: buttonSize, onTap: () => setState(() { multiplier = 'T'; if (number == '25' || number == '50') number = ''; })),
          ]),
          SizedBox(height: pad * 0.6),
          Text('Zahl', style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontSize: bodySize, fontWeight: FontWeight.w700)),
          SizedBox(height: pad * 0.4),
          Wrap(spacing: pad * 0.3, runSpacing: pad * 0.3, alignment: WrapAlignment.center, children: [
            _NumberButton(number: 'Miss', size: numberSize, onTap: () => setState(() => number = '0')),
            for (int i = 1; i <= 20; i++) _NumberButton(number: i.toString(), size: numberSize, onTap: () => setState(() => number = i.toString())),
            _NumberButton(number: '25', size: numberSize, onTap: allow25 ? () => setState(() => number = '25') : null, isDisabled: !allow25),
            _NumberButton(number: '50', size: numberSize, onTap: allow50 ? () => setState(() => number = '50') : null, isDisabled: !allow50),
          ]),
          SizedBox(height: pad * 0.8),
          Row(children: [
            Expanded(child: TextButton(onPressed: () => Navigator.pop(context), style: TextButton.styleFrom(padding: EdgeInsets.symmetric(vertical: pad * 0.6), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))), child: Text('Abbrechen', style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontWeight: FontWeight.w700, fontSize: bodySize)))),
            SizedBox(width: pad * 0.5),
            Expanded(child: ElevatedButton(
              onPressed: number.isEmpty ? null : () async {
                String correctedValue;
                if (number == '0') { correctedValue = '0'; }
                else if (multiplier == 'S') { correctedValue = 'S$number'; }
                else { correctedValue = '$multiplier$number'; }
                await client.sendCorrection(playerId, '$throwIndex:$correctedValue');
                Navigator.pop(context, correctedValue);
              },
              style: ElevatedButton.styleFrom(backgroundColor: Brand.primary, foregroundColor: Colors.white, padding: EdgeInsets.symmetric(vertical: pad * 0.6), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
              child: Text('Bestätigen', style: TextStyle(fontWeight: FontWeight.w700, fontSize: bodySize)),
            )),
          ]),
        ]),
      ),
    );
  }));
}

class _MultiplierButton extends StatelessWidget {
  final String label; final bool isSelected; final Color color; final double size; final VoidCallback onTap;
  const _MultiplierButton({required this.label, required this.isSelected, required this.color, required this.size, required this.onTap});
  @override Widget build(BuildContext context) {
    final theme = Theme.of(context); final isDark = theme.brightness == Brightness.dark;
    return GestureDetector(onTap: onTap, child: Container(width: size, height: size, decoration: BoxDecoration(color: isSelected ? color : (isDark ? const Color(0xFF2A3444) : Colors.white), borderRadius: BorderRadius.circular(12), border: Border.all(color: color, width: 2), boxShadow: isDark ? [] : (isSelected ? [BoxShadow(color: color.withOpacity(0.4), blurRadius: 12, offset: const Offset(0, 4))] : [])), child: Center(child: Text(label, style: TextStyle(color: isSelected ? Colors.white : color, fontSize: size * 0.5, fontWeight: FontWeight.w900)))));
  }
}

class _NumberButton extends StatelessWidget {
  final String number; final double size; final VoidCallback? onTap; final bool isDisabled;
  const _NumberButton({required this.number, required this.size, this.onTap, this.isDisabled = false});
  @override Widget build(BuildContext context) {
    final theme = Theme.of(context); final isDark = theme.brightness == Brightness.dark;
    return GestureDetector(onTap: isDisabled ? null : onTap, child: Container(width: size, height: size, decoration: BoxDecoration(color: isDisabled ? (isDark ? const Color(0xFF1A2030) : Colors.grey.shade200) : (isDark ? const Color(0xFF2A3444) : Colors.white), borderRadius: BorderRadius.circular(10), border: Border.all(color: isDisabled ? (isDark ? Colors.white.withOpacity(0.05) : Colors.grey.shade300) : Brand.primary.withOpacity(isDark ? 0.4 : 0.3), width: 1.5), boxShadow: isDark ? [] : (isDisabled ? [] : [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 4, offset: const Offset(0, 2))])), child: Center(child: Text(number, style: TextStyle(color: isDisabled ? (isDark ? Colors.white.withOpacity(0.3) : Colors.grey.shade400) : theme.colorScheme.onSurface, fontSize: size * 0.35, fontWeight: FontWeight.w700)))));
  }
}