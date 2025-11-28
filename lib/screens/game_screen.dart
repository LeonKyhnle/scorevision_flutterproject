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
  final Map<String, int> _setsWon = {}; // Gewonnene Sets pro Spieler
  final Map<String, int> _legsWon = {}; // Gewonnene Legs im aktuellen Set pro Spieler
  final Map<String, int> _totalSum = {}; // Gesamt-Punkte über alle Legs für Average
  final Map<String, int> _totalDarts = {}; // Gesamt-Darts über alle Legs für Average
  int _currentSet = 1; // Aktuelles Set (beginnt bei 1)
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
      _setsWon[p.id] = 0;
      _legsWon[p.id] = 0;
      _totalSum[p.id] = 0;
      _totalDarts[p.id] = 0;
    }

    _pi = widget.client;

    _pi.onPlayerUpdate = (playerId, stats) {
      final prev = _stats[playerId];
      final wasActive = prev?.active ?? false;
      final prevScore = prev?.score ?? widget.settings.points;
      final prevDarts = prev?.darts ?? 0;
      final prevSum = prev?.sum ?? 0;
      final prevAvg = prev?.avg ?? 0.0; // Behalte den alten Average

      // Aktualisiere Gesamt-Statistik wenn neue Darts geworfen wurden ODER bei Korrekturen (sum ändert sich)
      double currentAvg = prevAvg;
      if (stats.darts > prevDarts) {
        // Neue Darts geworfen
        final newDartsThrown = stats.darts - prevDarts;
        final newPoints = stats.sum - prevSum;
        
        _totalDarts[playerId] = (_totalDarts[playerId] ?? 0) + newDartsThrown;
        _totalSum[playerId] = (_totalSum[playerId] ?? 0) + newPoints;
        
        // Berechne neuen Average über alle Legs
        final totalDarts = _totalDarts[playerId]!;
        final totalSum = _totalSum[playerId]!;
        currentAvg = totalDarts > 0 ? (totalSum / totalDarts * 3) : 0.0;
        
        print('[GameScreen] 📊 ${_getPlayerName(playerId)} Average: ${currentAvg.toStringAsFixed(1)} (Total: $totalSum pts, $totalDarts darts)');
      } else if (stats.sum != prevSum && stats.darts > 0) {
        // Korrektur: Darts gleich, aber Sum hat sich geändert
        final sumDiff = stats.sum - prevSum;
        
        _totalSum[playerId] = (_totalSum[playerId] ?? 0) + sumDiff;
        
        // Berechne neuen Average
        final totalDarts = _totalDarts[playerId]!;
        final totalSum = _totalSum[playerId]!;
        currentAvg = totalDarts > 0 ? (totalSum / totalDarts * 3) : 0.0;
        
        print('[GameScreen] ✏️  ${_getPlayerName(playerId)} Korrektur - Neuer Average: ${currentAvg.toStringAsFixed(1)} (Total: $totalSum pts, $totalDarts darts)');
      }
      
      // Setze stats mit dem berechneten Average
      _stats[playerId] = stats.copyWith(avg: currentAvg);

      // Leg gewonnen (Score von >0 auf 0)
      if (stats.score == 0 && prevScore > 0) {
        _finished.add(playerId);
        _handleLegWon(playerId);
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
      if (stats.darts >= baseline) {
        // Aktualisiere auch bei gleicher Dart-Anzahl (z.B. bei Korrekturen)
        _displayThrows[playerId] = List<String>.from(stats.lastThree);
        _lastMirroredDarts[playerId] = stats.darts;
      }

      if (_allFinished()) {
        _finalizeGame();
      }

      if (mounted) setState(() {});
    };
    
    // Bust-Callback: Zeige Dialog wenn ein Spieler überworfen hat
    _pi.onBust = (playerId) {
      final playerName = _getPlayerName(playerId);
      print('[GameScreen] 🚫 BUST von Pi-Client: $playerName');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _showBustDialog(playerName);
        }
      });
    };

    _pi.connect();
    _pi.sendRoster(
      widget.players.map((p) => {'id': p.id, 'name': p.name}).toList(),
      startingScore: widget.settings.points,
      checkout: widget.settings.checkout,
    );
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _pi.dispose();
    super.dispose();
  }

  void _handleLegWon(String playerId) {
    // Prüfe wie viele Spieler noch im Spiel sind (Score > 0)
    int playersRemaining = 0;
    for (final p in widget.players) {
      if ((_stats[p.id]?.score ?? 0) > 0) {
        playersRemaining++;
      }
    }
    
    print('[GameScreen] 🎯 ${_getPlayerName(playerId)} auf 0! Noch $playersRemaining Spieler im Spiel');
    
    // Leg ist erst vorbei wenn nur noch 1 Spieler übrig ist
    if (playersRemaining <= 1) {
      // Alle anderen sind fertig, dieser Spieler gewinnt das Leg
      _legsWon[playerId] = (_legsWon[playerId] ?? 0) + 1;
      
      final legsNeeded = (widget.settings.legsPerSet / 2).ceil(); // Best-of: 3->2, 5->3, 7->4
      
      print('[GameScreen] 🏁 ${_getPlayerName(playerId)} gewinnt Leg! (${_legsWon[playerId]}/$legsNeeded)');
      
      // Leere die Wurf-Anzeige für alle Spieler
      for (final p in widget.players) {
        _displayThrows[p.id] = const ['—', '—', '—'];
      }
      
      if (mounted) setState(() {});
      
      // Prüfe ob das Set gewonnen wurde
      final hasWonSet = _legsWon[playerId]! >= legsNeeded;
      
      if (hasWonSet) {
        // Set gewonnen - überspringe Leg-Dialog
        Future.delayed(const Duration(seconds: 5), () {
          if (!mounted) return;
          _handleSetWon(playerId);
        });
      } else {
        // Leg gewonnen, aber Set geht weiter
        // Warte 5 Sekunden, dann zeige Dialog
        Future.delayed(const Duration(seconds: 5), () {
          if (!mounted) return;
          _showLegWonDialog(playerId);
        });
        
        // Starte neues Leg nach Dialog
        Future.delayed(const Duration(seconds: 10), () {
          if (!mounted) return;
          print('[GameScreen] 🔄 Starte neues Leg nach Dialog...');
          _startNewLeg();
        });
      }
    }
  }
  
  void _showLegWonDialog(String playerId) {
    final playerName = _getPlayerName(playerId);
    final legsWon = _legsWon[playerId] ?? 0;
    final legsNeeded = (widget.settings.legsPerSet / 2).ceil();
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: Brand.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Brand.secondary, Color(0xFF059669)],
                  ),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.emoji_events,
                  size: 60,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Leg gewonnen!',
                style: TextStyle(
                  color: Brand.textDark,
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                playerName,
                style: TextStyle(
                  color: Brand.primary,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  color: Brand.bg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.sports_score, color: Brand.primary, size: 24),
                    const SizedBox(width: 8),
                    Text(
                      'Legs: $legsWon / $legsNeeded',
                      style: TextStyle(
                        color: Brand.textDark,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Nächstes Leg startet...',
                style: TextStyle(
                  color: Brand.textMedium,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    
    // Schließe Dialog automatisch nach 5 Sekunden
    Future.delayed(const Duration(seconds: 5), () {
      if (mounted) Navigator.of(context).pop();
    });
  }
  
  void _handleSetWon(String playerId) {
    // Erhöhe Sets für diesen Spieler
    _setsWon[playerId] = (_setsWon[playerId] ?? 0) + 1;
    
    final setsNeeded = (widget.settings.bestOfSets / 2).ceil(); // Best-of: 1->1, 3->2, 5->3
    
    print('[GameScreen] 🏆 ${_getPlayerName(playerId)} gewinnt Set ${_currentSet}! (${_setsWon[playerId]}/$setsNeeded)');
    
    // Prüfe ob das Match gewonnen wurde
    if (_setsWon[playerId]! >= setsNeeded) {
      print('[GameScreen] 👑 ${_getPlayerName(playerId)} GEWINNT DAS MATCH!');
      
      // Warte 5 Sekunden, dann zeige Match-Gewonnen Dialog
      Future.delayed(const Duration(seconds: 5), () {
        if (!mounted) return;
        _finalizeGame();
      });
    } else {
      // Set gewonnen, aber Match geht weiter
      // Zeige "Set gewonnen!" Dialog
      Future.delayed(const Duration(seconds: 5), () {
        if (!mounted) return;
        _showSetWonDialog(playerId);
      });
      
      // Starte neues Set nach Dialog
      Future.delayed(const Duration(seconds: 10), () {
        _startNewSet();
      });
    }
  }
  
  void _showSetWonDialog(String playerId) {
    final playerName = _getPlayerName(playerId);
    final setsWon = _setsWon[playerId] ?? 0;
    final setsNeeded = (widget.settings.bestOfSets / 2).ceil();
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: Brand.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Brand.accent, Color(0xFFD97706)],
                  ),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.emoji_events,
                  size: 60,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Set gewonnen!',
                style: TextStyle(
                  color: Brand.textDark,
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                playerName,
                style: TextStyle(
                  color: Brand.primary,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  color: Brand.bg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.emoji_events, color: Brand.accent, size: 24),
                    const SizedBox(width: 8),
                    Text(
                      'Sets: $setsWon / $setsNeeded',
                      style: TextStyle(
                        color: Brand.textDark,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Nächstes Set startet...',
                style: TextStyle(
                  color: Brand.textMedium,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    
    // Schließe Dialog automatisch nach 5 Sekunden
    Future.delayed(const Duration(seconds: 5), () {
      if (mounted) Navigator.of(context).pop();
    });
  }
  
  void _showBustDialog(String playerName) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: Brand.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.red.shade600, Colors.red.shade800],
                  ),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.close,
                  size: 60,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'ÜBERWORFEN!',
                style: TextStyle(
                  color: Colors.red.shade700,
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                playerName,
                style: TextStyle(
                  color: Brand.textDark,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Zug beendet',
                  style: TextStyle(
                    color: Colors.red.shade700,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    
    // Schließe Dialog automatisch nach 5 Sekunden
    Future.delayed(const Duration(seconds: 5), () {
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    });
  }
  
  void _startNewLeg() {
    print('[GameScreen] 🔄 Starte neues Leg...');
    
    // Setze Scores zurück, behalte Sets/Legs und Gesamt-Statistik
    for (final p in widget.players) {
      // Berechne den aktuellen Gesamt-Average
      final totalDarts = _totalDarts[p.id] ?? 0;
      final totalSum = _totalSum[p.id] ?? 0;
      final overallAvg = totalDarts > 0 ? (totalSum / totalDarts * 3) : 0.0;
      
      _stats[p.id] = PlayerStats(
        score: widget.settings.points,
        sum: 0,
        darts: 0,
        lastThree: const ['—', '—', '—'],
        active: false,
        avg: overallAvg, // Behalte den Gesamt-Average
      );
      _displayThrows[p.id] = const ['—', '—', '—'];
      _lastMirroredDarts[p.id] = 0;
    }
    
    _finished.clear();
    
    // Sende neues Roster - FakePiClient setzt Simulation automatisch fort
    _pi.sendRoster(
      widget.players.map((p) => {'id': p.id, 'name': p.name}).toList(),
      startingScore: widget.settings.points,
      checkout: widget.settings.checkout,
    );
    
    if (mounted) setState(() {});
  }
  
  void _startNewSet() {
    print('[GameScreen] 🔄 Starte Set ${_currentSet + 1}...');
    
    _currentSet++;
    
    // Setze Legs zurück für neues Set
    for (final p in widget.players) {
      _legsWon[p.id] = 0;
    }
    
    _startNewLeg();
  }
  
  String _getPlayerName(String playerId) {
    return widget.players.firstWhere((p) => p.id == playerId, orElse: () => PlayerModel(id: playerId, name: 'Unknown')).name;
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
    final screenHeight = MediaQuery.of(context).size.height;
    final isSmallScreen = screenHeight < 550;
    
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Brand.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: EdgeInsets.all(isSmallScreen ? 6 : 8),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.warning_rounded, 
                color: Colors.red, 
                size: isSmallScreen ? 20 : 24,
              ),
            ),
            const SizedBox(width: 12),
            Text(
              'Spiel beenden?',
              style: TextStyle(
                color: Brand.textDark,
                fontSize: isSmallScreen ? 18 : 20,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        content: Text(
          'Möchtest du das laufende Spiel wirklich beenden? Alle Fortschritte gehen verloren.',
          style: TextStyle(
            color: Brand.textMedium,
            fontSize: isSmallScreen ? 13 : 15,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'Abbrechen',
              style: TextStyle(
                color: Brand.textMedium,
                fontWeight: FontWeight.w600,
                fontSize: isSmallScreen ? 13 : 14,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              padding: EdgeInsets.symmetric(
                horizontal: isSmallScreen ? 16 : 20, 
                vertical: isSmallScreen ? 10 : 12,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              'Spiel beenden',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: isSmallScreen ? 13 : 14,
              ),
            ),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    // Responsive Variablen
    final screenHeight = MediaQuery.of(context).size.height;
    final isSmallScreen = screenHeight < 550;
    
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
            toolbarHeight: isSmallScreen ? 56 : 64,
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
              mainAxisAlignment: MainAxisAlignment.start,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Image.asset(
                  widget.logoAsset ?? 'assets/images/logo.png',
                  height: isSmallScreen ? 50 : 60,
                  fit: BoxFit.contain,
                ),
                const SizedBox(width: 10),
                Text(
                  'ScoreVision',
                  style: TextStyle(
                    fontSize: isSmallScreen ? 20 : 26,
                    fontWeight: FontWeight.w800,
                    color: Brand.textDark,
                    letterSpacing: -0.3,
                  ),
                ),
              ],
            ),
            actions: [
              if (widget.showDebugControls)
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: EdgeInsets.symmetric(
                    horizontal: isSmallScreen ? 10 : 12, 
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Brand.accent.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Brand.accent, width: 2),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.keyboard, 
                        color: Brand.accent, 
                        size: isSmallScreen ? 14 : 16,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Taste M = Taster',
                        style: TextStyle(
                          color: Brand.accent,
                          fontSize: isSmallScreen ? 10 : 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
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
            child: SingleChildScrollView(
              padding: EdgeInsets.all(isSmallScreen ? 12 : 16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1400),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: EdgeInsets.all(isSmallScreen ? 16 : 20),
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
                                  padding: EdgeInsets.all(isSmallScreen ? 8 : 10),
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
                                  child: Icon(
                                    Icons.sports_esports_rounded, 
                                    color: Colors.white, 
                                    size: isSmallScreen ? 18 : 20,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  'Aktuelles Spiel',
                                  style: TextStyle(
                                    color: Brand.textDark,
                                    fontSize: isSmallScreen ? 16 : 18,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: isSmallScreen ? 10 : 14),
                            GridView.count(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              crossAxisCount: 4,
                              mainAxisSpacing: 8,
                              crossAxisSpacing: 8,
                              childAspectRatio: isSmallScreen ? 3.5 : 4.5,
                              children: [
                                _CoolSettingCard(
                                  icon: Icons.flag_rounded,
                                  label: 'Score',
                                  value: '${widget.settings.points}',
                                  color: Brand.primary,
                                  isSmallScreen: isSmallScreen,
                                ),
                                _CoolSettingCard(
                                  icon: Icons.check_circle_outline,
                                  label: 'Checkout',
                                  value: widget.settings.checkout.replaceAll(' Out', ''),
                                  color: Brand.secondary,
                                  isSmallScreen: isSmallScreen,
                                ),
                                _CoolSettingCard(
                                  icon: Icons.emoji_events_outlined,
                                  label: 'Sets',
                                  value: 'Best-of ${widget.settings.bestOfSets}',
                                  color: Brand.accent,
                                  isSmallScreen: isSmallScreen,
                                ),
                                _CoolSettingCard(
                                  icon: Icons.sports_score_rounded,
                                  label: 'Legs/Set',
                                  value: '${widget.settings.legsPerSet}',
                                  color: Color(0xFFEC4899),
                                  isSmallScreen: isSmallScreen,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: isSmallScreen ? 14 : 20),
                      _PlayersFillArea(
                        settings: widget.settings,
                        players: widget.players,
                        activeIndex: _activePlayer,
                        stats: _stats,
                        displayThrows: _displayThrows,
                        client: _pi,
                        isSmallScreen: isSmallScreen,
                        setsWon: _setsWon,
                        legsWon: _legsWon,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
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
            Container(
              margin: EdgeInsets.all(isSmallScreen ? 12 : 16),
              padding: EdgeInsets.all(isSmallScreen ? 10 : 12),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orange.withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.sports_esports, 
                    color: Colors.orange, 
                    size: isSmallScreen ? 18 : 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Spiel läuft...',
                      style: TextStyle(
                        color: Brand.textDark,
                        fontSize: isSmallScreen ? 12 : 13,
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
            maxWidth: 500,
            maxHeight: isSmallScreen ? 400 : 500,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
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
                      'Spielhilfe',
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
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(isSmallScreen ? 16 : 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildHelpItem(
                        icon: Icons.visibility_rounded,
                        title: 'Aktiver Spieler',
                        text: 'Der aktive Spieler wird mit grünem Rahmen und "Am Wurf" Badge angezeigt.',
                        isSmallScreen: isSmallScreen,
                      ),
                      SizedBox(height: isSmallScreen ? 12 : 16),
                      _buildHelpItem(
                        icon: Icons.track_changes_rounded,
                        title: 'Würfe',
                        text: 'Die letzten 3 Würfe werden unten als farbige Badges angezeigt.',
                        isSmallScreen: isSmallScreen,
                      ),
                      SizedBox(height: isSmallScreen ? 12 : 16),
                      _buildHelpItem(
                        icon: Icons.swap_horiz_rounded,
                        title: 'Spielerwechsel',
                        text: widget.showDebugControls
                            ? 'Drücke Taste "M" um zum nächsten Spieler zu wechseln.'
                            : 'Nach 3 Würfen drücke den Taster am Gerät zum Wechseln.',
                        isSmallScreen: isSmallScreen,
                      ),
                      SizedBox(height: isSmallScreen ? 12 : 16),
                      _buildHelpItem(
                        icon: Icons.emoji_events_rounded,
                        title: 'Gewinner',
                        text: 'Das Spiel endet automatisch wenn ein Spieler genau 0 Punkte erreicht.',
                        isSmallScreen: isSmallScreen,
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

  Widget _buildHelpItem({
    required IconData icon, 
    required String title, 
    required String text, 
    required bool isSmallScreen,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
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
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title, 
                style: TextStyle(
                  color: Brand.textDark, 
                  fontSize: isSmallScreen ? 13 : 14, 
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                text, 
                style: TextStyle(
                  color: Brand.textMedium, 
                  fontSize: isSmallScreen ? 12 : 13, 
                  height: 1.4,
                ),
              ),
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
  final bool isSmallScreen;

  const _CoolSettingCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    required this.isSmallScreen,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isSmallScreen ? 6 : 8, 
        vertical: isSmallScreen ? 4 : 6,
      ),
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
            padding: EdgeInsets.all(isSmallScreen ? 4 : 5),
            decoration: BoxDecoration(
              color: color.withOpacity(0.15),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(icon, color: color, size: isSmallScreen ? 12 : 14),
          ),
          SizedBox(width: isSmallScreen ? 6 : 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: Brand.textMedium,
                    fontSize: isSmallScreen ? 8 : 9,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  style: TextStyle(
                    color: Brand.textDark,
                    fontSize: isSmallScreen ? 10 : 12,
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
  final bool isSmallScreen;
  final Map<String, int> setsWon;
  final Map<String, int> legsWon;

  const _PlayersFillArea({
    required this.settings,
    required this.players,
    required this.activeIndex,
    required this.stats,
    required this.displayThrows,
    required this.client,
    required this.isSmallScreen,
    required this.setsWon,
    required this.legsWon,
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
        isSmallScreen: isSmallScreen,
        setsWon: setsWon[p.id] ?? 0,
        legsWon: legsWon[p.id] ?? 0,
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
              isSmallScreen: isSmallScreen,
              setsWon: setsWon[p0.id] ?? 0,
              legsWon: legsWon[p0.id] ?? 0,
            ),
          ),
          SizedBox(width: isSmallScreen ? 12 : 16),
          Expanded(
            child: _PlayerCard(
              playerId: p1.id,
              name: p1.name,
              settings: settings,
              highlight: activeIndex == 1,
              stats: stats[p1.id],
              throwsToShow: displayThrows[p1.id] ?? const ['—', '—', '—'],
              client: client,
              isSmallScreen: isSmallScreen,
              setsWon: setsWon[p1.id] ?? 0,
              legsWon: legsWon[p1.id] ?? 0,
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
            crossAxisSpacing: isSmallScreen ? 12 : 16,
            mainAxisSpacing: isSmallScreen ? 12 : 16,
            childAspectRatio: isSmallScreen ? 0.75 : 0.85,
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
              isSmallScreen: isSmallScreen,
              setsWon: setsWon[p.id] ?? 0,
              legsWon: legsWon[p.id] ?? 0,
            );
          },
        );
      },
    );
  }
}

void _showCorrectionDialog(BuildContext context, String playerId, String playerName, int throwIndex, String currentValue, PiClientBase client) {
  final screenHeight = MediaQuery.of(context).size.height;
  final isSmallScreen = screenHeight < 550;
  
  String multiplier = 'S'; // S, D, T
  String number = '';

  showDialog(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        // 25 und 50 nur erlaubt bei Single
        final allow25 = multiplier == 'S';
        final allow50 = multiplier == 'S';
        
        return Dialog(
          backgroundColor: Brand.cardBg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Container(
            constraints: BoxConstraints(
              maxWidth: isSmallScreen ? 340 : 380,
            ),
            padding: EdgeInsets.all(isSmallScreen ? 14 : 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      padding: EdgeInsets.all(isSmallScreen ? 7 : 8),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [Brand.primary, Brand.primaryLight]),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.edit, 
                        color: Colors.white, 
                        size: isSmallScreen ? 16 : 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Wurf korrigieren',
                            style: TextStyle(
                              color: Brand.textDark,
                              fontSize: isSmallScreen ? 15 : 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'Wurf ${throwIndex + 1}',
                            style: TextStyle(
                              color: Brand.textMedium,
                              fontSize: isSmallScreen ? 11 : 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.close, 
                        color: Brand.textMedium,
                        size: isSmallScreen ? 18 : 20,
                      ),
                      onPressed: () => Navigator.pop(context),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
                SizedBox(height: isSmallScreen ? 12 : 14),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: isSmallScreen ? 10 : 12,
                    vertical: isSmallScreen ? 8 : 10,
                  ),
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
                          fontSize: isSmallScreen ? 11 : 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        number.isEmpty ? '—' : (number == '0' ? 'Miss' : (multiplier == 'S' ? number : '$multiplier$number')),
                        style: TextStyle(
                          color: Brand.textDark,
                          fontSize: isSmallScreen ? 24 : 28,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: isSmallScreen ? 10 : 12),
                Text(
                  'Multiplikator',
                  style: TextStyle(
                    color: Brand.textMedium,
                    fontSize: isSmallScreen ? 10 : 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _MultiplierButton(
                      label: 'S',
                      isSelected: multiplier == 'S',
                      color: Brand.primary,
                      onTap: () => setState(() => multiplier = 'S'),
                      isSmallScreen: isSmallScreen,
                    ),
                    _MultiplierButton(
                      label: 'D',
                      isSelected: multiplier == 'D',
                      color: Brand.secondary,
                      onTap: () => setState(() {
                        multiplier = 'D';
                        // Zurücksetzen wenn 25 oder 50 eingegeben war
                        if (number == '25' || number == '50') {
                          number = '';
                        }
                      }),
                      isSmallScreen: isSmallScreen,
                    ),
                    _MultiplierButton(
                      label: 'T',
                      isSelected: multiplier == 'T',
                      color: Brand.accent,
                      onTap: () => setState(() {
                        multiplier = 'T';
                        // Zurücksetzen wenn 25 oder 50 eingegeben war
                        if (number == '25' || number == '50') {
                          number = '';
                        }
                      }),
                      isSmallScreen: isSmallScreen,
                    ),
                  ],
                ),
                SizedBox(height: isSmallScreen ? 10 : 12),
                Text(
                  'Zahl',
                  style: TextStyle(
                    color: Brand.textMedium,
                    fontSize: isSmallScreen ? 10 : 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: isSmallScreen ? 5 : 6,
                  runSpacing: isSmallScreen ? 5 : 6,
                  alignment: WrapAlignment.center,
                  children: [
                    _NumberButton(
                      number: 'Miss',
                      onTap: () => setState(() => number = '0'),
                      isSmallScreen: isSmallScreen,
                    ),
                    for (int i = 1; i <= 20; i++)
                      _NumberButton(
                        number: i.toString(),
                        onTap: () => setState(() => number = i.toString()),
                        isSmallScreen: isSmallScreen,
                      ),
                    _NumberButton(
                      number: '25',
                      onTap: allow25 ? () => setState(() => number = '25') : null,
                      isSmallScreen: isSmallScreen,
                      isDisabled: !allow25,
                    ),
                    _NumberButton(
                      number: '50',
                      onTap: allow50 ? () => setState(() => number = '50') : null,
                      isSmallScreen: isSmallScreen,
                      isDisabled: !allow50,
                    ),
                  ],
                ),
                SizedBox(height: isSmallScreen ? 12 : 14),
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: () => Navigator.pop(context),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.symmetric(vertical: isSmallScreen ? 10 : 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: Text(
                          'Abbrechen',
                          style: TextStyle(
                            color: Brand.textMedium,
                            fontWeight: FontWeight.w700,
                            fontSize: isSmallScreen ? 12 : 13,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: number.isEmpty
                            ? null
                            : () async {
                          String correctedValue;
                          if (number == '0') {
                            correctedValue = '0';
                          } else if (multiplier == 'S') {
                            correctedValue = 'S$number'; // S5, S20, etc.
                          } else {
                            correctedValue = '$multiplier$number';
                          }

                          // Sende die Korrektur an den Pi-Client mit Index
                          await client.sendCorrection(playerId, '$throwIndex:$correctedValue');

                          Navigator.pop(context, correctedValue);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Brand.primary,
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.symmetric(vertical: isSmallScreen ? 10 : 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: Text(
                          'Bestätigen',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: isSmallScreen ? 12 : 13,
                          ),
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
  final bool isSmallScreen;

  const _MultiplierButton({
    required this.label,
    required this.isSelected,
    required this.color,
    required this.onTap,
    required this.isSmallScreen,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: isSmallScreen ? 60 : 70,
        height: isSmallScreen ? 60 : 70,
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
              fontSize: isSmallScreen ? 24 : 28,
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
  final VoidCallback? onTap;
  final bool isSmallScreen;
  final bool isDisabled;

  const _NumberButton({
    required this.number,
    this.onTap,
    required this.isSmallScreen,
    this.isDisabled = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isDisabled ? null : onTap,
      child: Container(
        width: isSmallScreen ? 38 : 42,
        height: isSmallScreen ? 38 : 42,
        decoration: BoxDecoration(
          color: isDisabled ? Colors.grey.shade200 : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isDisabled 
                ? Colors.grey.shade300 
                : Brand.primary.withOpacity(0.3),
            width: 1.5,
          ),
          boxShadow: isDisabled ? [] : [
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
              color: isDisabled ? Colors.grey.shade400 : Brand.textDark,
              fontSize: isSmallScreen ? 13 : 14,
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
  final bool isSmallScreen;
  final int setsWon;
  final int legsWon;

  const _PlayerCard({
    required this.playerId,
    required this.name,
    required this.settings,
    this.highlight = false,
    this.stats,
    required this.throwsToShow,
    required this.client,
    required this.isSmallScreen,
    this.setsWon = 0,
    this.legsWon = 0,
  });

  @override
  Widget build(BuildContext context) {
    final s = stats;
    final scoreText = '${s?.score ?? settings.points}';
    final avgValue = s?.avg ?? 0.0;
    final avgText = 'Ø ${avgValue.toStringAsFixed(1)}';
    
    // Debug: Print average
    if (s != null && s.avg > 0) {
      print('[_PlayerCard] $name - Average: ${s.avg.toStringAsFixed(1)}');
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: EdgeInsets.all(isSmallScreen ? 14 : 20),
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
                  style: TextStyle(
                    color: Brand.textDark, 
                    fontWeight: FontWeight.w700, 
                    fontSize: isSmallScreen ? 18 : 20,
                  ),
                ),
              ),
              if (highlight)
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: isSmallScreen ? 8 : 10, 
                    vertical: isSmallScreen ? 5 : 6,
                  ),
                  decoration: BoxDecoration(
                    color: Brand.secondary, 
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Am Wurf',
                    style: TextStyle(
                      color: Colors.white, 
                      fontSize: isSmallScreen ? 10 : 11, 
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: isSmallScreen ? 14 : 20),
          Column(
            children: [
              Text(
                scoreText,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Brand.textDark,
                  fontWeight: FontWeight.w900,
                  fontSize: isSmallScreen ? 60 : 72,
                  height: 1.0,
                  letterSpacing: -2,
                ),
              ),
              SizedBox(height: isSmallScreen ? 8 : 12),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isSmallScreen ? 12 : 14, 
                  vertical: isSmallScreen ? 5 : 6,
                ),
                decoration: BoxDecoration(
                  color: Brand.primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  avgText,
                  style: TextStyle(
                    color: Brand.primary, 
                    fontSize: isSmallScreen ? 13 : 15, 
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: isSmallScreen ? 14 : 20),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Letzte Würfe',
                style: TextStyle(
                  color: Brand.textMedium, 
                  fontSize: isSmallScreen ? 11 : 12, 
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.start,
                children: List.generate(3, (i) {
                  return Padding(
                    padding: EdgeInsets.only(right: i < 2 ? (isSmallScreen ? 6.0 : 8.0) : 0),
                    child: _ThrowBadge(
                      text: throwsToShow[i],
                      onTap: () => _showCorrectionDialog(context, playerId, name, i, throwsToShow[i], client),
                      isSmallScreen: isSmallScreen,
                    ),
                  );
                }),
              ),
            ],
          ),
          SizedBox(height: isSmallScreen ? 10 : 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isSmallScreen ? 10 : 12, 
                  vertical: isSmallScreen ? 5 : 6,
                ),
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
                    Icon(
                      Icons.emoji_events, 
                      color: Colors.white, 
                      size: isSmallScreen ? 12 : 14,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Sets: $setsWon',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: isSmallScreen ? 11 : 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isSmallScreen ? 10 : 12, 
                  vertical: isSmallScreen ? 5 : 6,
                ),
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
                    Icon(
                      Icons.sports_score, 
                      color: Colors.white, 
                      size: isSmallScreen ? 12 : 14,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Legs: $legsWon',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: isSmallScreen ? 11 : 12,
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
  final bool isSmallScreen;

  const _ThrowBadge({
    required this.text, 
    this.onTap, 
    required this.isSmallScreen,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: text != '—' ? onTap : null,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: isSmallScreen ? 12 : 14, 
          vertical: isSmallScreen ? 6 : 8,
        ),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Brand.primary, Brand.primaryLight]),
          borderRadius: BorderRadius.circular(10),
          boxShadow: [
            BoxShadow(
              color: Brand.primary.withOpacity(0.3), 
              blurRadius: 8, 
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Text(
          text, 
          style: TextStyle(
            color: Colors.white, 
            fontWeight: FontWeight.w700, 
            fontSize: isSmallScreen ? 12 : 14,
          ),
        ),
      ),
    );
  }
}
