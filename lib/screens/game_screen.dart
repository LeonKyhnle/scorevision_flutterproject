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
  final Map<String, int> _setsWon = {};
  final Map<String, int> _legsWon = {};

  bool _finalized = false;
  late final PiClientBase _pi;
  final FocusNode _focusNode = FocusNode();

  // FIX: Debounce für Updates
  DateTime _lastUpdate = DateTime.now();

  // Hilfsfunktion für Listen-Vergleich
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

    for (final p in widget.players) {
      _stats[p.id] = PlayerStats(
        score: widget.settings.points,
        sum: 0,
        darts: 0,
        lastThree: const ['—', '—', '—'],
        active: false,
      );
      // FIX: Keine const Liste verwenden - muss mutable sein!
      _displayThrows[p.id] = ['—', '—', '—'];
      _lastMirroredDarts[p.id] = 0;
      _setsWon[p.id] = 0;
      _legsWon[p.id] = 0;
    }

    _pi = widget.client;

    // ============ FIX: Korrigierter onPlayerUpdate Callback mit Debounce ============
    _pi.onPlayerUpdate = (playerId, stats) {
      if (!mounted) return;

      // DEBOUNCE: Ignoriere Updates die zu schnell kommen (< 50ms)
      final now = DateTime.now();
      if (now.difference(_lastUpdate).inMilliseconds < 50) {
        return;
      }
      _lastUpdate = now;

      final prev = _stats[playerId];
      final wasActive = prev?.active ?? false;

      // Prüfe ob sich wirklich etwas geändert hat
      final hasChanged = prev == null ||
          prev.score != stats.score ||
          prev.active != stats.active ||
          prev.darts != stats.darts ||
          !_listEquals(prev.lastThree, stats.lastThree);

      if (!hasChanged) return;  // Nichts geändert -> kein rebuild

      _stats[playerId] = stats;

      // Spieler wird GERADE aktiv (Wechsel von inaktiv -> aktiv)
      if (stats.active && !wasActive) {
        _lastMirroredDarts[playerId] = stats.darts;
        // FIX: Übernehme lastThree vom Server (könnte bereits ['—','—','—'] sein)
        _displayThrows[playerId] = List<String>.from(stats.lastThree);
        final idx = widget.players.indexWhere((p) => p.id == playerId);
        if (idx != -1) _activePlayer = idx;
        // FIX: KEIN return hier! setState muss aufgerufen werden!
      }
      // Spieler ist bereits aktiv ODER inaktiv - normale Updates
      else {
        final baseline = _lastMirroredDarts[playerId] ?? 0;
        // Immer lastThree übernehmen wenn darts >= baseline
        if (stats.darts >= baseline) {
          _displayThrows[playerId] = List<String>.from(stats.lastThree);
          _lastMirroredDarts[playerId] = stats.darts;
        }
      }

      // FIX: setState wird IMMER aufgerufen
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
      for (final p in widget.players) {
        // FIX: Keine const Liste!
        _displayThrows[p.id] = ['—', '—', '—'];
      }
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showLegWonDialog(playerId, legsWon, legsNeeded);
      });
    };

    _pi.onSetWon = (playerId, setsWon, setsNeeded) {
      if (!mounted) return;
      _setsWon[playerId] = setsWon;
      _legsWon[playerId] = 0;
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showSetWonDialog(playerId, setsWon, setsNeeded);
      });
    };

    _pi.onGameOver = (results) {
      if (!mounted) return;
      _finalizeGame(results);
    };

    // FIX: Verbindung erst NACH dem ersten Frame aufbauen,
    // um setState während initState zu vermeiden
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _pi.connect();
      _pi.sendRoster(
        widget.players.map((p) => {'id': p.id, 'name': p.name}).toList(),
        startingScore: widget.settings.points,
        checkout: widget.settings.checkout,
        bestOfSets: widget.settings.bestOfSets,
        legsPerSet: widget.settings.legsPerSet,
      );
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();

    // FIX: Callbacks auf null setzen um Memory Leaks zu vermeiden
    // Verhindert Callbacks nach Widget-Destruction
    _pi.onPlayerUpdate = null;
    _pi.onBust = null;
    _pi.onLegWon = null;
    _pi.onSetWon = null;
    _pi.onGameOver = null;
    _pi.onConnectionStatusChange = null;

    // FIX: NICHT dispose() aufrufen wenn es der globale WebSocket Client ist!
    // Der globale Client wird von main.dart verwaltet und sollte nicht
    // bei jedem Screen-Wechsel geschlossen werden.
    // Nur FakePiClient sollte disposed werden.
    if (widget.showDebugControls) {
      // Nur FakePiClient disposen (showDebugControls = true bedeutet FakePiClient)
      _pi.dispose();
    }

    super.dispose();
  }

  String _getPlayerName(String playerId) {
    return widget.players.firstWhere((p) => p.id == playerId, orElse: () => PlayerModel(id: playerId, name: 'Unknown')).name;
  }

  void _showLegWonDialog(String playerId, int legsWon, int legsNeeded) {
    final playerName = _getPlayerName(playerId);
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
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Brand.secondary, Color(0xFF059669)]),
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
    Future.delayed(const Duration(seconds: 5), () async {
      if (mounted && Navigator.canPop(context)) {
        Navigator.of(context).pop();
        await _pi.sendLegConfirmed(playerId);
      }
    });
  }

  void _showSetWonDialog(String playerId, int setsWon, int setsNeeded) {
    final playerName = _getPlayerName(playerId);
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
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Brand.accent, Color(0xFFD97706)]),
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
    Future.delayed(const Duration(seconds: 5), () async {
      if (mounted && Navigator.canPop(context)) {
        Navigator.of(context).pop();
        await _pi.sendSetConfirmed(playerId);
      }
    });
  }

  void _showBustDialog(String playerName) {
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
    );
    Future.delayed(const Duration(seconds: 5), () {
      if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
    });
  }

  Future<void> _finalizeGame(List<Map<String, dynamic>> results) async {
    if (_finalized) return;
    _finalized = true;
    try {
      final api = ScoreApi();
      final date = todayISO();
      for (final result in results) {
        await api.savePlayer(name: result['name'] as String, average: (result['avg'] as num).toDouble(), date: date);
      }
    } catch (_) {}
    if (!mounted) return;
    Navigator.of(context).pushReplacementNamed('/gameover', arguments: {'settings': widget.settings, 'results': results});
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

  /// Öffnet das zentrale AppMenu mit Exit-Warnung
  void _openMenu(double s) {
    AppMenu.show(
      context,
      currentRoute: '/game',
      onNavigateAway: () async {
        final shouldExit = await _showExitWarning(s);
        if (shouldExit && mounted) {
          // FIX: Callbacks entfernen
          _pi.onPlayerUpdate = null;
          _pi.onBust = null;
          _pi.onLegWon = null;
          _pi.onSetWon = null;
          _pi.onGameOver = null;

          // FIX: Nur FakePiClient disposen, nicht den globalen WebSocket!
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
                  gradient: const LinearGradient(colors: [Brand.primary, Brand.primaryLight]),
                  borderRadius: BorderRadius.only(topLeft: Radius.circular(radius), topRight: Radius.circular(radius)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.help_rounded, color: Colors.white, size: iconSize),
                    SizedBox(width: pad * 0.6),
                    Expanded(child: Text('Spielhilfe', style: TextStyle(color: Colors.white, fontSize: titleSize, fontWeight: FontWeight.w800))),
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
                      _buildHelpItem(Icons.visibility_rounded, 'Aktiver Spieler', 'Der aktive Spieler wird mit grünem Rahmen und "Am Wurf" Badge angezeigt.', iconSize, bodySize, pad, theme),
                      SizedBox(height: pad * 0.8),
                      _buildHelpItem(Icons.track_changes_rounded, 'Würfe', 'Die letzten 3 Würfe werden unten als farbige Badges angezeigt. Klicke auf einen Wurf um ihn zu korrigieren.', iconSize, bodySize, pad, theme),
                      SizedBox(height: pad * 0.8),
                      _buildHelpItem(Icons.swap_horiz_rounded, 'Spielerwechsel', widget.showDebugControls ? 'Drücke Taste "M" um zum nächsten Spieler zu wechseln.' : 'Nach 3 Würfen drücke den Taster am Gerät zum Wechseln.', iconSize, bodySize, pad, theme),
                      SizedBox(height: pad * 0.8),
                      _buildHelpItem(Icons.emoji_events_rounded, 'Gewinner', 'Das Spiel endet automatisch wenn ein Spieler genau 0 Punkte erreicht.', iconSize, bodySize, pad, theme),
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

  Widget _buildHelpItem(IconData icon, String title, String text, double iconSize, double bodySize, double pad, ThemeData theme) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: EdgeInsets.all(pad * 0.4),
          decoration: BoxDecoration(color: Brand.primary.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, color: Brand.primary, size: iconSize * 0.85),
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final mq = MediaQuery.of(context);
    final h = mq.size.height - mq.padding.top - mq.padding.bottom;
    final w = mq.size.width - mq.padding.left - mq.padding.right;

    // Touch-Device Detection
    final isLandscape = w > h;
    final isTouchDevice = kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android);
    final isPhoneLandscape = isTouchDevice && isLandscape && h < 500;

    // Bitte drehen Screen für Handy Querformat
    if (h < 250 || isPhoneLandscape) {
      return Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.screen_rotation_rounded, size: 48, color: Brand.primary),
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

    // ============ RESPONSIVE SCALES ============
    final hs = (h / 700).clamp(0.3, 2.0);
    final ws = (w / 450).clamp(0.3, 1.8);
    final s = (hs * 0.7 + ws * 0.3).clamp(0.3, 2.0);

    // ============ DEVICE CATEGORIES ============
    final isPhone = w < 600;
    final isTablet = w >= 600 && w < 1000;
    final isDesktop = w >= 1000;

    // Phone-spezifische Skalierung (deutlich kleiner)
    final phoneScale = isPhone ? 0.65 : 1.0;

    // Desktop-Skalierung basierend auf Bildschirmhöhe (für kleine Laptops)
    final desktopHeightScale = isDesktop ? (h / 900).clamp(0.7, 1.2) : 1.0;

    // Sizes
    final pad = (18 * s * phoneScale).clamp(4.0, 42.0);
    final gap = (16 * s * phoneScale).clamp(3.0, 40.0);
    final iconSize = (24 * s * phoneScale).clamp(10.0, 50.0);
    final iconPad = (10 * s * phoneScale).clamp(3.0, 22.0);
    final titleSize = (22 * s * phoneScale).clamp(9.0, 46.0);
    final labelSize = (15 * s * phoneScale).clamp(7.0, 30.0);
    final radius = (18 * s * phoneScale).clamp(4.0, 38.0);

    // Player card sizes - mit Desktop-Höhen-Skalierung
    final scoreSize = isPhone
        ? (95 * s).clamp(75.0, 110.0)
        : isTablet
        ? (95 * s).clamp(80.0, 120.0)
        : (85 * s * desktopHeightScale).clamp(55.0, 110.0);
    final nameSize = isPhone
        ? (26 * s).clamp(20.0, 32.0)
        : isDesktop
        ? (20 * s * desktopHeightScale).clamp(14.0, 28.0)
        : (20 * s).clamp(16.0, 28.0);
    // GEÄNDERT: Average größer auf Desktop
    final avgSize = isPhone
        ? (22 * s).clamp(18.0, 28.0)
        : isTablet
        ? (24 * s).clamp(20.0, 32.0)
        : (32 * s * desktopHeightScale).clamp(22.0, 42.0);  // Größer auf Desktop
    // GEÄNDERT: Würfe kleiner
    final throwSize = isPhone
        ? (14 * s).clamp(11.0, 17.0)
        : isDesktop
        ? (12 * s * desktopHeightScale).clamp(9.0, 15.0)
        : (12 * s).clamp(10.0, 15.0);
    final badgeSize = isPhone
        ? (13 * s).clamp(11.0, 16.0)
        : isDesktop
        ? (12 * s * desktopHeightScale).clamp(9.0, 16.0)
        : (12 * s).clamp(10.0, 16.0);

    // Settings card - Phone kleiner
    final settingIconSize = isPhone ? (10 * s).clamp(8.0, 14.0) : (16 * s).clamp(12.0, 22.0);
    final settingLabelSize = isPhone ? (7 * s).clamp(6.0, 9.0) : (10 * s).clamp(8.0, 14.0);
    final settingValueSize = isPhone ? (8 * s).clamp(7.0, 11.0) : (13 * s).clamp(10.0, 18.0);

    // Wide = nebeneinander nur bei Tablet QUERFORMAT oder Desktop
    final isWide = (isDesktop || (isTablet && isLandscape)) && h >= 400;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, dynamic result) async {
        if (didPop) return;
        final shouldExit = await _showExitWarning(s);
        if (shouldExit && mounted) {
          // FIX: Callbacks entfernen
          _pi.onPlayerUpdate = null;
          _pi.onBust = null;
          _pi.onLegWon = null;
          _pi.onSetWon = null;
          _pi.onGameOver = null;

          // FIX: Nur FakePiClient disposen, nicht den globalen WebSocket!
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
                            gradient: const LinearGradient(colors: [Brand.primary, Brand.primaryLight]),
                            borderRadius: BorderRadius.circular(iconPad + 4),
                          ),
                          child: Icon(Icons.sports_esports, color: Colors.white, size: iconSize),
                        ),
                        SizedBox(width: gap * 0.8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('Aktuelles Spiel', style: TextStyle(fontSize: titleSize, fontWeight: FontWeight.w800, color: theme.colorScheme.onSurface)),
                              Text('Spiele mit deinen Freunden', style: TextStyle(fontSize: labelSize * 0.85, color: theme.colorScheme.onSurface.withOpacity(0.6))),
                            ],
                          ),
                        ),
                        // ===== MENÜ BUTTON =====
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
                    child: Row(
                      children: [
                        Expanded(child: _SettingChipColored(icon: Icons.flag_rounded, label: 'Score', value: '${widget.settings.points}', color: Brand.primary, iconSize: settingIconSize, labelSize: settingLabelSize, valueSize: settingValueSize, pad: pad)),
                        SizedBox(width: gap * 0.4),
                        Expanded(child: _SettingChipColored(icon: Icons.check_circle_outline, label: 'Checkout', value: widget.settings.checkout.replaceAll(' Out', ''), color: Brand.secondary, iconSize: settingIconSize, labelSize: settingLabelSize, valueSize: settingValueSize, pad: pad)),
                        SizedBox(width: gap * 0.4),
                        Expanded(child: _SettingChipColored(icon: Icons.emoji_events_outlined, label: 'Sets', value: 'Best-of ${widget.settings.bestOfSets}', color: Brand.accent, iconSize: settingIconSize, labelSize: settingLabelSize, valueSize: settingValueSize, pad: pad)),
                        SizedBox(width: gap * 0.4),
                        Expanded(child: _SettingChipColored(icon: Icons.sports_score_rounded, label: 'Legs', value: '${widget.settings.legsPerSet}', color: Color(0xFFEC4899), iconSize: settingIconSize, labelSize: settingLabelSize, valueSize: settingValueSize, pad: pad)),
                      ],
                    ),
                  ),

                  // ===== PLAYER CARDS =====
                  Expanded(
                    child: _buildPlayerCards(
                      isWide: isWide,
                      isDesktop: isDesktop,
                      s: s,
                      pad: pad,
                      gap: gap,
                      radius: radius,
                      scoreSize: scoreSize,
                      nameSize: nameSize,
                      avgSize: avgSize,
                      throwSize: throwSize,
                      badgeSize: badgeSize,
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
    required bool isWide,
    required bool isDesktop,
    required double s,
    required double pad,
    required double gap,
    required double radius,
    required double scoreSize,
    required double nameSize,
    required double avgSize,
    required double throwSize,
    required double badgeSize,
  }) {
    final n = widget.players.length;

    // 1 Spieler: Einzelne Karte
    if (n == 1) {
      final p = widget.players[0];
      return _PlayerCard(
        playerId: p.id,
        name: p.name,
        avatarIndex: p.avatarIndex,
        settings: widget.settings,
        highlight: true,
        stats: _stats[p.id],
        throwsToShow: _displayThrows[p.id] ?? ['—', '—', '—'],
        client: _pi,
        setsWon: _setsWon[p.id] ?? 0,
        legsWon: _legsWon[p.id] ?? 0,
        isDesktop: isDesktop,
        s: s,
        pad: pad,
        radius: radius,
        scoreSize: scoreSize,
        nameSize: nameSize,
        avgSize: avgSize,
        throwSize: throwSize,
        badgeSize: badgeSize,
        onDoubleTap: _manualNextPlayer,
      );
    }

    // 2 Spieler: Wide = nebeneinander, sonst Pager
    if (n == 2) {
      if (isWide) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _PlayerCard(playerId: widget.players[0].id, name: widget.players[0].name, avatarIndex: widget.players[0].avatarIndex, settings: widget.settings, highlight: _activePlayer == 0, stats: _stats[widget.players[0].id], throwsToShow: _displayThrows[widget.players[0].id] ?? ['—', '—', '—'], client: _pi, setsWon: _setsWon[widget.players[0].id] ?? 0, legsWon: _legsWon[widget.players[0].id] ?? 0, isDesktop: isDesktop, s: s, pad: pad, radius: radius, scoreSize: scoreSize, nameSize: nameSize, avgSize: avgSize, throwSize: throwSize, badgeSize: badgeSize, onDoubleTap: _manualNextPlayer)),
            SizedBox(width: gap),
            Expanded(child: _PlayerCard(playerId: widget.players[1].id, name: widget.players[1].name, avatarIndex: widget.players[1].avatarIndex, settings: widget.settings, highlight: _activePlayer == 1, stats: _stats[widget.players[1].id], throwsToShow: _displayThrows[widget.players[1].id] ?? ['—', '—', '—'], client: _pi, setsWon: _setsWon[widget.players[1].id] ?? 0, legsWon: _legsWon[widget.players[1].id] ?? 0, isDesktop: isDesktop, s: s, pad: pad, radius: radius, scoreSize: scoreSize, nameSize: nameSize, avgSize: avgSize, throwSize: throwSize, badgeSize: badgeSize, onDoubleTap: _manualNextPlayer)),
          ],
        );
      } else {
        return _MobilePlayerPager(
          players: widget.players,
          activePlayer: _activePlayer,
          stats: _stats,
          displayThrows: _displayThrows,
          setsWon: _setsWon,
          legsWon: _legsWon,
          settings: widget.settings,
          client: _pi,
          isDesktop: isDesktop,
          s: s,
          pad: pad,
          gap: gap,
          radius: radius,
          scoreSize: scoreSize,
          nameSize: nameSize,
          avgSize: avgSize,
          throwSize: throwSize,
          badgeSize: badgeSize,
          onDoubleTap: _manualNextPlayer,
        );
      }
    }

    // 3+ Spieler: Wide = Pager mit 2 Karten pro Seite, sonst normaler Pager
    if (isWide) {
      return _WidePlayerPager(
        players: widget.players,
        activePlayer: _activePlayer,
        stats: _stats,
        displayThrows: _displayThrows,
        setsWon: _setsWon,
        legsWon: _legsWon,
        settings: widget.settings,
        client: _pi,
        isDesktop: isDesktop,
        s: s,
        pad: pad,
        gap: gap,
        radius: radius,
        scoreSize: scoreSize,
        nameSize: nameSize,
        avgSize: avgSize,
        throwSize: throwSize,
        badgeSize: badgeSize,
        onDoubleTap: _manualNextPlayer,
      );
    } else {
      return _MobilePlayerPager(
        players: widget.players,
        activePlayer: _activePlayer,
        stats: _stats,
        displayThrows: _displayThrows,
        setsWon: _setsWon,
        legsWon: _legsWon,
        settings: widget.settings,
        client: _pi,
        isDesktop: isDesktop,
        s: s,
        pad: pad,
        gap: gap,
        radius: radius,
        scoreSize: scoreSize,
        nameSize: nameSize,
        avgSize: avgSize,
        throwSize: throwSize,
        badgeSize: badgeSize,
        onDoubleTap: _manualNextPlayer,
      );
    }
  }
}

// ============ SETTING CHIP COLORED - NEU: Farbiger Hintergrund =============
class _SettingChipColored extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final double iconSize;
  final double labelSize;
  final double valueSize;
  final double pad;

  const _SettingChipColored({required this.icon, required this.label, required this.value, required this.color, required this.iconSize, required this.labelSize, required this.valueSize, required this.pad});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: pad * 0.4, vertical: pad * 0.3),
      decoration: BoxDecoration(
        // GEÄNDERT: Hintergrundfarbe ist jetzt die Icon-Farbe mit Opacity
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.3), width: 1.5),
      ),
      child: Row(
        children: [
          Container(
            padding: EdgeInsets.all(pad * 0.2),
            decoration: BoxDecoration(color: color.withOpacity(0.25), borderRadius: BorderRadius.circular(6)),
            child: Icon(icon, color: color, size: iconSize),
          ),
          SizedBox(width: pad * 0.3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: TextStyle(color: color.withOpacity(0.8), fontSize: labelSize, fontWeight: FontWeight.w600)),
                Text(value, style: TextStyle(color: color, fontSize: valueSize, fontWeight: FontWeight.w800), maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ============ WIDE PLAYER PAGER (2 Karten pro Seite) ============
class _WidePlayerPager extends StatefulWidget {
  final List<PlayerModel> players;
  final int activePlayer;
  final Map<String, PlayerStats> stats;
  final Map<String, List<String>> displayThrows;
  final Map<String, int> setsWon;
  final Map<String, int> legsWon;
  final GameSettings settings;
  final PiClientBase client;
  final bool isDesktop;
  final double s;
  final double pad;
  final double gap;
  final double radius;
  final double scoreSize;
  final double nameSize;
  final double avgSize;
  final double throwSize;
  final double badgeSize;
  final VoidCallback? onDoubleTap;

  const _WidePlayerPager({
    required this.players,
    required this.activePlayer,
    required this.stats,
    required this.displayThrows,
    required this.setsWon,
    required this.legsWon,
    required this.settings,
    required this.client,
    required this.isDesktop,
    required this.s,
    required this.pad,
    required this.gap,
    required this.radius,
    required this.scoreSize,
    required this.nameSize,
    required this.avgSize,
    required this.throwSize,
    required this.badgeSize,
    this.onDoubleTap,
  });

  @override
  State<_WidePlayerPager> createState() => _WidePlayerPagerState();
}

class _WidePlayerPagerState extends State<_WidePlayerPager> {
  late PageController _pageController;
  int _currentPage = 0;

  int get _pageCount => (widget.players.length / 2).ceil();
  int get _activePlayerPage => widget.activePlayer ~/ 2;

  @override
  void initState() {
    super.initState();
    _currentPage = _activePlayerPage;
    _pageController = PageController(initialPage: _currentPage);
  }

  @override
  void didUpdateWidget(_WidePlayerPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activePlayer != oldWidget.activePlayer) {
      final targetPage = _activePlayerPage;
      if (targetPage != _currentPage) {
        _pageController.animateToPage(
          targetPage,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        );
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        Expanded(
          child: PageView.builder(
            controller: _pageController,
            onPageChanged: (index) => setState(() => _currentPage = index),
            itemCount: _pageCount,
            itemBuilder: (context, pageIndex) {
              final firstPlayerIndex = pageIndex * 2;
              final secondPlayerIndex = firstPlayerIndex + 1;
              final hasSecondPlayer = secondPlayerIndex < widget.players.length;

              final p1 = widget.players[firstPlayerIndex];
              final p2 = hasSecondPlayer ? widget.players[secondPlayerIndex] : null;

              return Padding(
                padding: EdgeInsets.symmetric(horizontal: widget.gap * 0.2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _PlayerCard(
                        playerId: p1.id,
                        name: p1.name,
                        avatarIndex: p1.avatarIndex,
                        settings: widget.settings,
                        highlight: firstPlayerIndex == widget.activePlayer,
                        stats: widget.stats[p1.id],
                        throwsToShow: widget.displayThrows[p1.id] ?? ['—', '—', '—'],
                        client: widget.client,
                        setsWon: widget.setsWon[p1.id] ?? 0,
                        legsWon: widget.legsWon[p1.id] ?? 0,
                        isDesktop: widget.isDesktop,
                        s: widget.s,
                        pad: widget.pad,
                        radius: widget.radius,
                        scoreSize: widget.scoreSize,
                        nameSize: widget.nameSize,
                        avgSize: widget.avgSize,
                        throwSize: widget.throwSize,
                        badgeSize: widget.badgeSize,
                        onDoubleTap: widget.onDoubleTap,
                      ),
                    ),
                    if (p2 != null) ...[
                      SizedBox(width: widget.gap),
                      Expanded(
                        child: _PlayerCard(
                          playerId: p2.id,
                          name: p2.name,
                          avatarIndex: p2.avatarIndex,
                          settings: widget.settings,
                          highlight: secondPlayerIndex == widget.activePlayer,
                          stats: widget.stats[p2.id],
                          throwsToShow: widget.displayThrows[p2.id] ?? ['—', '—', '—'],
                          client: widget.client,
                          setsWon: widget.setsWon[p2.id] ?? 0,
                          legsWon: widget.legsWon[p2.id] ?? 0,
                          isDesktop: widget.isDesktop,
                          s: widget.s,
                          pad: widget.pad,
                          radius: widget.radius,
                          scoreSize: widget.scoreSize,
                          nameSize: widget.nameSize,
                          avgSize: widget.avgSize,
                          throwSize: widget.throwSize,
                          badgeSize: widget.badgeSize,
                          onDoubleTap: widget.onDoubleTap,
                        ),
                      ),
                    ] else ...[
                      SizedBox(width: widget.gap),
                      Expanded(child: Container()),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
        SizedBox(height: widget.gap * 0.5),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(_pageCount, (index) {
            final isActive = index == _currentPage;
            final hasActivePlayer = index == _activePlayerPage;
            return GestureDetector(
              onTap: () => _pageController.animateToPage(index, duration: const Duration(milliseconds: 300), curve: Curves.easeInOut),
              child: Container(
                margin: EdgeInsets.symmetric(horizontal: widget.gap * 0.25),
                width: isActive ? widget.gap * 1.5 : widget.gap * 0.5,
                height: widget.gap * 0.5,
                decoration: BoxDecoration(
                  color: hasActivePlayer ? Brand.secondary : (isActive ? Brand.primary : theme.colorScheme.onSurface.withOpacity(0.2)),
                  borderRadius: BorderRadius.circular(widget.gap * 0.25),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}

// ============ MOBILE PLAYER PAGER ============
class _MobilePlayerPager extends StatefulWidget {
  final List<PlayerModel> players;
  final int activePlayer;
  final Map<String, PlayerStats> stats;
  final Map<String, List<String>> displayThrows;
  final Map<String, int> setsWon;
  final Map<String, int> legsWon;
  final GameSettings settings;
  final PiClientBase client;
  final bool isDesktop;
  final double s;
  final double pad;
  final double gap;
  final double radius;
  final double scoreSize;
  final double nameSize;
  final double avgSize;
  final double throwSize;
  final double badgeSize;
  final VoidCallback? onDoubleTap;

  const _MobilePlayerPager({
    required this.players,
    required this.activePlayer,
    required this.stats,
    required this.displayThrows,
    required this.setsWon,
    required this.legsWon,
    required this.settings,
    required this.client,
    required this.isDesktop,
    required this.s,
    required this.pad,
    required this.gap,
    required this.radius,
    required this.scoreSize,
    required this.nameSize,
    required this.avgSize,
    required this.throwSize,
    required this.badgeSize,
    this.onDoubleTap,
  });

  @override
  State<_MobilePlayerPager> createState() => _MobilePlayerPagerState();
}

class _MobilePlayerPagerState extends State<_MobilePlayerPager> {
  late PageController _pageController;
  int _currentPage = 0;

  @override
  void initState() {
    super.initState();
    _currentPage = widget.activePlayer;
    _pageController = PageController(initialPage: _currentPage);
  }

  @override
  void didUpdateWidget(_MobilePlayerPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activePlayer != oldWidget.activePlayer) {
      _pageController.animateToPage(
        widget.activePlayer,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        Expanded(
          child: PageView.builder(
            controller: _pageController,
            onPageChanged: (index) => setState(() => _currentPage = index),
            itemCount: widget.players.length,
            itemBuilder: (context, index) {
              final p = widget.players[index];
              return Padding(
                padding: EdgeInsets.symmetric(horizontal: widget.gap * 0.2),
                child: _PlayerCard(
                  playerId: p.id,
                  name: p.name,
                  avatarIndex: p.avatarIndex,
                  settings: widget.settings,
                  highlight: index == widget.activePlayer,
                  stats: widget.stats[p.id],
                  throwsToShow: widget.displayThrows[p.id] ?? ['—', '—', '—'],
                  client: widget.client,
                  setsWon: widget.setsWon[p.id] ?? 0,
                  legsWon: widget.legsWon[p.id] ?? 0,
                  isDesktop: widget.isDesktop,
                  s: widget.s,
                  pad: widget.pad,
                  radius: widget.radius,
                  scoreSize: widget.scoreSize,
                  nameSize: widget.nameSize,
                  avgSize: widget.avgSize,
                  throwSize: widget.throwSize,
                  badgeSize: widget.badgeSize,
                  onDoubleTap: widget.onDoubleTap,
                ),
              );
            },
          ),
        ),
        SizedBox(height: widget.gap * 0.5),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(widget.players.length, (index) {
            final isActive = index == _currentPage;
            final isActivePlayer = index == widget.activePlayer;
            return GestureDetector(
              onTap: () => _pageController.animateToPage(index, duration: const Duration(milliseconds: 300), curve: Curves.easeInOut),
              child: Container(
                margin: EdgeInsets.symmetric(horizontal: widget.gap * 0.25),
                width: isActive ? widget.gap * 1.5 : widget.gap * 0.5,
                height: widget.gap * 0.5,
                decoration: BoxDecoration(
                  color: isActivePlayer ? Brand.secondary : (isActive ? Brand.primary : theme.colorScheme.onSurface.withOpacity(0.2)),
                  borderRadius: BorderRadius.circular(widget.gap * 0.25),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}

// ============ PLAYER CARD ============
class _PlayerCard extends StatelessWidget {
  final String playerId;
  final String name;
  final int? avatarIndex;
  final GameSettings settings;
  final bool highlight;
  final PlayerStats? stats;
  final List<String> throwsToShow;
  final PiClientBase client;
  final int setsWon;
  final int legsWon;
  final bool isDesktop;
  final double s;
  final double pad;
  final double radius;
  final double scoreSize;
  final double nameSize;
  final double avgSize;
  final double throwSize;
  final double badgeSize;
  final VoidCallback? onDoubleTap;

  const _PlayerCard({
    required this.playerId,
    required this.name,
    this.avatarIndex,
    required this.settings,
    this.highlight = false,
    this.stats,
    required this.throwsToShow,
    required this.client,
    this.setsWon = 0,
    this.legsWon = 0,
    required this.isDesktop,
    required this.s,
    required this.pad,
    required this.radius,
    required this.scoreSize,
    required this.nameSize,
    required this.avgSize,
    required this.throwSize,
    required this.badgeSize,
    this.onDoubleTap,
  });

  int _calculateThrowValue(String throwStr) {
    if (throwStr == '—' || throwStr == 'Miss' || throwStr == '0') return 0;

    String cleaned = throwStr.toUpperCase().trim();
    int multiplier = 1;

    if (cleaned.startsWith('T')) {
      multiplier = 3;
      cleaned = cleaned.substring(1);
    } else if (cleaned.startsWith('D')) {
      multiplier = 2;
      cleaned = cleaned.substring(1);
    } else if (cleaned.startsWith('S')) {
      cleaned = cleaned.substring(1);
    }

    final number = int.tryParse(cleaned) ?? 0;
    return number * multiplier;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final st = stats;
    final scoreText = '${st?.score ?? settings.points}';
    final avgValue = st?.avg ?? 0.0;
    final avgText = 'Ø ${avgValue.toStringAsFixed(1)}';

    final avatarIdx = (avatarIndex ?? 0).clamp(0, AvatarData.avatars.length - 1);
    final avatar = AvatarData.avatars[avatarIdx];

    return GestureDetector(
      onDoubleTap: onDoubleTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius + 4),
          // Dark Mode: Solider Hintergrund statt Glas-Effekt
          color: isDark
              ? (highlight ? const Color(0xFF1E3A2F) : const Color(0xFF1E2433))
              : null,
          gradient: isDark ? null : LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: highlight
                ? [Brand.secondary.withOpacity(0.15), Brand.secondary.withOpacity(0.05)]
                : [Colors.white.withOpacity(0.9), Colors.white.withOpacity(0.7)],
          ),
          border: Border.all(
            color: highlight
                ? Brand.secondary.withOpacity(isDark ? 0.6 : 0.5)
                : isDark
                ? Colors.white.withOpacity(0.1)
                : Colors.white.withOpacity(0.8),
            width: highlight ? 2.5 : 1.5,
          ),
          // Dark Mode: Keine Glow-Shadows
          boxShadow: isDark ? [] : [
            BoxShadow(
              color: highlight
                  ? Brand.secondary.withOpacity(0.25)
                  : Colors.black.withOpacity(0.08),
              blurRadius: highlight ? 30 : 20,
              offset: Offset(0, highlight ? 10 : 8),
              spreadRadius: highlight ? 2 : 0,
            ),
            BoxShadow(
              color: Colors.white.withOpacity(0.8),
              blurRadius: 1,
              offset: const Offset(0, -1),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius + 2),
          child: Stack(
            children: [
              // Dekorative Elemente nur im Light Mode
              if (!isDark) ...[
                Positioned(
                  top: -30,
                  right: -30,
                  child: Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          avatar.color.withOpacity(0.2),
                          avatar.color.withOpacity(0.0),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: -40,
                  left: -40,
                  child: Container(
                    width: 150,
                    height: 150,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          Brand.accent.withOpacity(0.1),
                          Brand.accent.withOpacity(0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              ],

              Padding(
                padding: EdgeInsets.all(pad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: nameSize * 1.8,
                          height: nameSize * 1.8,
                          decoration: BoxDecoration(
                            color: avatar.color.withOpacity(isDark ? 0.2 : 0.15),
                            borderRadius: BorderRadius.circular(nameSize * 0.5),
                            border: Border.all(color: avatar.color, width: 2.5),
                            boxShadow: isDark ? [] : [
                              BoxShadow(
                                color: avatar.color.withOpacity(0.3),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Center(
                            child: Icon(
                              avatar.icon,
                              color: avatar.color,
                              size: nameSize * 1.0,
                            ),
                          ),
                        ),
                        SizedBox(width: pad * 0.6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: theme.colorScheme.onSurface,
                                  fontWeight: FontWeight.w700,
                                  fontSize: nameSize,
                                ),
                              ),
                              if (highlight)
                                Container(
                                  margin: EdgeInsets.only(top: pad * 0.2),
                                  padding: EdgeInsets.symmetric(horizontal: pad * 0.4, vertical: pad * 0.15),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(colors: [Brand.secondary, Brand.secondary.withOpacity(0.8)]),
                                    borderRadius: BorderRadius.circular(6),
                                    boxShadow: isDark ? [] : [
                                      BoxShadow(
                                        color: Brand.secondary.withOpacity(0.4),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Text(
                                    'Am Wurf',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: badgeSize * 0.9,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    Expanded(
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // GEÄNDERT: Score ohne Container/Card, direkt in Blau
                            Text(
                              scoreText,
                              style: TextStyle(
                                color: Brand.primary,  // BLAU
                                fontWeight: FontWeight.w900,
                                fontSize: scoreSize,
                                height: 1.0,
                                letterSpacing: -2,
                              ),
                            ),
                            SizedBox(height: pad * 0.3),
                            // GEÄNDERT: Average in Grün und größer auf Desktop
                            Text(
                              avgText,
                              style: TextStyle(
                                color: Brand.secondary,  // GRÜN
                                fontSize: isDesktop ? avgSize * 1.0 : avgSize * 0.8,  // Größer auf Desktop
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // GEÄNDERT: Letzte Würfe zentriert und schmäler
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          'Letzte Würfe',
                          style: TextStyle(
                            color: theme.colorScheme.onSurface.withOpacity(0.6),
                            fontSize: throwSize * 0.85,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(height: pad * 0.3),
                        // GEÄNDERT: Row zentriert mit fester max-Breite pro Badge
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: List.generate(3, (i) {
                            final throwValue = _calculateThrowValue(throwsToShow[i]);
                            return Padding(
                              padding: EdgeInsets.only(right: i < 2 ? pad * 0.4 : 0),
                              child: SizedBox(
                                width: (throwSize * 5.5).clamp(60.0, 110.0),  // Etwas breiter
                                child: _SimpleThrowBadge(
                                  text: throwsToShow[i],
                                  value: throwValue,
                                  onTap: () => _showCorrectionDialog(context, playerId, name, i, throwsToShow[i], client, s),
                                  fontSize: throwSize,
                                  pad: pad,
                                ),
                              ),
                            );
                          }),
                        ),
                      ],
                    ),

                    SizedBox(height: pad * 0.4),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _GlassPill(
                          icon: Icons.emoji_events,
                          label: 'Sets',
                          value: '$setsWon',
                          color: Brand.accent,
                          pad: pad,
                          fontSize: badgeSize,
                        ),
                        SizedBox(width: pad * 0.4),
                        _GlassPill(
                          icon: Icons.sports_score,
                          label: 'Legs',
                          value: '$legsWon',
                          color: Brand.primary,
                          pad: pad,
                          fontSize: badgeSize,
                        ),
                      ],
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
}

// ============ SIMPLE THROW BADGE - NEU: Kleiner und ohne Farbe ============
class _SimpleThrowBadge extends StatelessWidget {
  final String text;
  final int value;
  final VoidCallback? onTap;
  final double fontSize;
  final double pad;

  const _SimpleThrowBadge({
    required this.text,
    required this.value,
    this.onTap,
    required this.fontSize,
    required this.pad,
  });

  String _getDisplayText() {
    final upper = text.toUpperCase().trim();
    if (upper == '0' || upper == 'MISS') return 'Miss';
    return text;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isActive = text != '—';
    final displayText = _getDisplayText();

    return GestureDetector(
      onTap: isActive ? onTap : null,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: pad * 0.5, vertical: pad * 0.45),
        constraints: BoxConstraints(minHeight: fontSize * 3.5),  // Höher
        decoration: BoxDecoration(
          // Dark Mode: Soliderer Hintergrund
          color: isActive
              ? (isDark ? const Color(0xFF2A3444) : Colors.white)
              : (isDark ? const Color(0xFF1A2030) : Colors.grey.withOpacity(0.05)),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isActive
                ? (isDark ? Colors.white.withOpacity(0.15) : const Color(0xFF9CA3AF).withOpacity(0.3))
                : (isDark ? Colors.white.withOpacity(0.05) : Colors.grey.withOpacity(0.15)),
            width: 1,
          ),
          boxShadow: isActive && !isDark
              ? [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ]
              : [],
        ),
        child: isActive
            ? Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              displayText,
              style: TextStyle(
                color: theme.colorScheme.onSurface,
                fontWeight: FontWeight.w600,
                fontSize: fontSize * 1.15,  // Größere Schrift
              ),
            ),
            SizedBox(height: pad * 0.15),
            Text(
              '$value',
              style: TextStyle(
                color: theme.colorScheme.onSurface.withOpacity(0.6),
                fontWeight: FontWeight.w700,
                fontSize: fontSize * 0.95,  // Größere Schrift
              ),
            ),
          ],
        )
            : Center(
          child: Text(
            '—',
            style: TextStyle(
              color: theme.colorScheme.onSurface.withOpacity(0.3),
              fontWeight: FontWeight.w600,
              fontSize: fontSize * 1.15,  // Größere Schrift
            ),
          ),
        ),
      ),
    );
  }
}

// ============ GLASS PILL ============
class _GlassPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final double pad;
  final double fontSize;

  const _GlassPill({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    required this.pad,
    required this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: pad * 0.6, vertical: pad * 0.3),
      decoration: BoxDecoration(
        // Dark Mode: Komplett solider Hintergrund
        color: isDark ? color.withOpacity(0.2) : null,
        gradient: isDark ? null : LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color.withOpacity(0.2), color.withOpacity(0.1)],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(isDark ? 0.4 : 0.3), width: 1.5),
        boxShadow: isDark ? [] : [
          BoxShadow(
            color: color.withOpacity(0.15),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: fontSize * 1.1),
          SizedBox(width: pad * 0.25),
          Text(
            '$label: $value',
            style: TextStyle(
              color: color,
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

// ============ CORRECTION DIALOG ============
void _showCorrectionDialog(BuildContext context, String playerId, String playerName, int throwIndex, String currentValue, PiClientBase client, double s) {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  final pad = (18 * s).clamp(12.0, 24.0);
  final titleSize = (16 * s).clamp(13.0, 22.0);
  final bodySize = (12 * s).clamp(10.0, 16.0);
  final iconSize = (18 * s).clamp(14.0, 24.0);
  final radius = (20 * s).clamp(14.0, 28.0);
  final buttonSize = (42 * s).clamp(34.0, 56.0);
  final numberSize = (38 * s).clamp(30.0, 48.0);

  String multiplier = 'S';
  String number = '';

  showDialog(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final allow25 = multiplier == 'S';
        final allow50 = multiplier == 'S';
        return Dialog(
          backgroundColor: theme.cardColor,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
          child: Container(
            constraints: BoxConstraints(maxWidth: 380 * s.clamp(0.8, 1.2)),
            padding: EdgeInsets.all(pad),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(pad * 0.4),
                      decoration: BoxDecoration(gradient: const LinearGradient(colors: [Brand.primary, Brand.primaryLight]), borderRadius: BorderRadius.circular(10)),
                      child: Icon(Icons.edit, color: Colors.white, size: iconSize),
                    ),
                    SizedBox(width: pad * 0.5),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Wurf korrigieren', style: TextStyle(color: theme.colorScheme.onSurface, fontSize: titleSize, fontWeight: FontWeight.w800)),
                          Text('Wurf ${throwIndex + 1}', style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontSize: bodySize, fontWeight: FontWeight.w500)),
                        ],
                      ),
                    ),
                    IconButton(icon: Icon(Icons.close, color: theme.colorScheme.onSurface.withOpacity(0.6), size: iconSize), onPressed: () => Navigator.pop(context), padding: EdgeInsets.zero, constraints: const BoxConstraints()),
                  ],
                ),
                SizedBox(height: pad * 0.8),

                Container(
                  padding: EdgeInsets.symmetric(horizontal: pad * 0.6, vertical: pad * 0.5),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1A2030) : const Color(0xFFF5F7FA),
                    borderRadius: BorderRadius.circular(12),
                    border: isDark ? Border.all(color: Colors.white.withOpacity(0.08), width: 1) : null,
                  ),
                  child: Column(
                    children: [
                      Text('Aktuell: $currentValue', style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontSize: bodySize, fontWeight: FontWeight.w600)),
                      SizedBox(height: pad * 0.3),
                      Text(number.isEmpty ? '—' : (number == '0' ? 'Miss' : (multiplier == 'S' ? number : '$multiplier$number')), style: TextStyle(color: theme.colorScheme.onSurface, fontSize: titleSize * 1.5, fontWeight: FontWeight.w900)),
                    ],
                  ),
                ),
                SizedBox(height: pad * 0.6),

                Text('Multiplikator', style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontSize: bodySize, fontWeight: FontWeight.w700)),
                SizedBox(height: pad * 0.4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _MultiplierButton(label: 'S', isSelected: multiplier == 'S', color: Brand.primary, size: buttonSize, onTap: () => setState(() => multiplier = 'S')),
                    _MultiplierButton(label: 'D', isSelected: multiplier == 'D', color: Brand.secondary, size: buttonSize, onTap: () => setState(() { multiplier = 'D'; if (number == '25' || number == '50') number = ''; })),
                    _MultiplierButton(label: 'T', isSelected: multiplier == 'T', color: Brand.accent, size: buttonSize, onTap: () => setState(() { multiplier = 'T'; if (number == '25' || number == '50') number = ''; })),
                  ],
                ),
                SizedBox(height: pad * 0.6),

                Text('Zahl', style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontSize: bodySize, fontWeight: FontWeight.w700)),
                SizedBox(height: pad * 0.4),
                Wrap(
                  spacing: pad * 0.3,
                  runSpacing: pad * 0.3,
                  alignment: WrapAlignment.center,
                  children: [
                    _NumberButton(number: 'Miss', size: numberSize, onTap: () => setState(() => number = '0')),
                    for (int i = 1; i <= 20; i++) _NumberButton(number: i.toString(), size: numberSize, onTap: () => setState(() => number = i.toString())),
                    _NumberButton(number: '25', size: numberSize, onTap: allow25 ? () => setState(() => number = '25') : null, isDisabled: !allow25),
                    _NumberButton(number: '50', size: numberSize, onTap: allow50 ? () => setState(() => number = '50') : null, isDisabled: !allow50),
                  ],
                ),
                SizedBox(height: pad * 0.8),

                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: () => Navigator.pop(context),
                        style: TextButton.styleFrom(padding: EdgeInsets.symmetric(vertical: pad * 0.6), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                        child: Text('Abbrechen', style: TextStyle(color: theme.colorScheme.onSurface.withOpacity(0.6), fontWeight: FontWeight.w700, fontSize: bodySize)),
                      ),
                    ),
                    SizedBox(width: pad * 0.5),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: number.isEmpty ? null : () async {
                          String correctedValue;
                          if (number == '0') {
                            correctedValue = '0';
                          } else if (multiplier == 'S') {
                            correctedValue = 'S$number';
                          } else {
                            correctedValue = '$multiplier$number';
                          }
                          await client.sendCorrection(playerId, '$throwIndex:$correctedValue');
                          Navigator.pop(context, correctedValue);
                        },
                        style: ElevatedButton.styleFrom(backgroundColor: Brand.primary, foregroundColor: Colors.white, padding: EdgeInsets.symmetric(vertical: pad * 0.6), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                        child: Text('Bestätigen', style: TextStyle(fontWeight: FontWeight.w700, fontSize: bodySize)),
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
  );
}

class _MultiplierButton extends StatelessWidget {
  final String label;
  final bool isSelected;
  final Color color;
  final double size;
  final VoidCallback onTap;

  const _MultiplierButton({required this.label, required this.isSelected, required this.color, required this.size, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: isSelected ? color : (isDark ? const Color(0xFF2A3444) : Colors.white),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color, width: 2),
          boxShadow: isDark ? [] : (isSelected
              ? [BoxShadow(color: color.withOpacity(0.4), blurRadius: 12, offset: const Offset(0, 4))]
              : []),
        ),
        child: Center(child: Text(label, style: TextStyle(color: isSelected ? Colors.white : color, fontSize: size * 0.5, fontWeight: FontWeight.w900))),
      ),
    );
  }
}

class _NumberButton extends StatelessWidget {
  final String number;
  final double size;
  final VoidCallback? onTap;
  final bool isDisabled;

  const _NumberButton({required this.number, required this.size, this.onTap, this.isDisabled = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return GestureDetector(
      onTap: isDisabled ? null : onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: isDisabled
              ? (isDark ? const Color(0xFF1A2030) : Colors.grey.shade200)
              : (isDark ? const Color(0xFF2A3444) : Colors.white),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isDisabled
                ? (isDark ? Colors.white.withOpacity(0.05) : Colors.grey.shade300)
                : Brand.primary.withOpacity(isDark ? 0.4 : 0.3),
            width: 1.5,
          ),
          boxShadow: isDark ? [] : (isDisabled
              ? []
              : [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 4, offset: const Offset(0, 2))]),
        ),
        child: Center(
          child: Text(
            number,
            style: TextStyle(
              color: isDisabled
                  ? (isDark ? Colors.white.withOpacity(0.3) : Colors.grey.shade400)
                  : theme.colorScheme.onSurface,
              fontSize: size * 0.35,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}