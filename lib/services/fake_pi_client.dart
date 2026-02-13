import 'dart:async';
import 'dart:math';

import '../models/player_stats.dart';
import 'pi_client_base.dart';

/// Fake Pi-Client für Development/Testing ohne echten Raspberry Pi
/// Simuliert automatische Würfe und komplettes Spiel
/// Unterstützt X01, Shanghai und Best of 9 Modi
class FakePiClient implements PiClientBase {
  @override
  PlayerUpdate? onPlayerUpdate;

  @override
  ConnectionStatusChange? onConnectionStatusChange;

  @override
  BustCallback? onBust;

  @override
  LegWonCallback? onLegWon;

  @override
  SetWonCallback? onSetWon;

  @override
  GameOverCallback? onGameOver;

  @override
  bool get isConnected => _isConnected;

  bool _isConnected = false;
  bool _isDisposed = false;
  Timer? _autoThrowTimer;
  List<Map<String, dynamic>> _players = [];
  final Map<String, _PlayerState> _playerStates = {};
  int _activeIndex = 0;
  int _throwsInTurn = 0;
  final Random _random = Random();
  bool _bustInProgress = false;
  DateTime _matchStartTime = DateTime.now();

  // Game Settings
  int _startingScore = 501;
  String _checkout = 'Double Out';
  int _bestOfSets = 1;
  int _legsPerSet = 3;

  // === Game Mode ===
  String _gameMode = 'x01'; // 'x01', 'shanghai', 'bestof9'
  int _currentRound = 1;
  int get _maxRounds => _gameMode == 'shanghai' ? 20 : _gameMode == 'bestof9' ? 9 : 0;
  bool get _isRoundMode => _gameMode == 'shanghai' || _gameMode == 'bestof9';

  // Shanghai: S/D/T Tracking pro Spieler für aktuelle Runde
  final Map<String, Set<String>> _shanghaiHits = {};

  // Leg/Set Tracking (nur X01)
  final Map<String, int> _setsWon = {};
  final Map<String, int> _legsWon = {};

  @override
  Future<void> connect() async {
    if (_isDisposed) return;

    print('[FakePiClient] 🔌 Fake-Verbindung hergestellt');
    _isConnected = true;
    onConnectionStatusChange?.call(true);
  }

  @override
  Future<void> sendRoster(
      List<Map<String, dynamic>> roster, {
        int? startingScore,
        String? checkout,
        int? bestOfSets,
        int? legsPerSet,
      }) async {
    if (_isDisposed) return;

    _players = roster;
    _checkout = checkout ?? 'Double Out';
    _bestOfSets = bestOfSets ?? 1;
    _legsPerSet = legsPerSet ?? 3;

    // === Modus erkennen aus checkout ===
    if (_checkout == 'Shanghai') {
      _gameMode = 'shanghai';
      _startingScore = 0; // Punkte werden addiert
    } else if (_checkout == 'Best of 9') {
      _gameMode = 'bestof9';
      _startingScore = 0; // Punkte werden addiert
    } else {
      _gameMode = 'x01';
      _startingScore = startingScore ?? 501;
    }

    print('[FakePiClient] 📋 Roster empfangen: ${roster.length} Spieler');
    print('  └─ Modus: $_gameMode, Score: $_startingScore, Checkout: $_checkout');
    if (_gameMode == 'x01') {
      print('  └─ Best-of-$_bestOfSets Sets, $_legsPerSet Legs/Set');
    } else {
      print('  └─ $_maxRounds Runden');
    }

    _initializeGame();

    await Future.delayed(const Duration(milliseconds: 100));

    if (!_isDisposed) {
      _startAutoPlay();
    }
  }

  void _initializeGame() {
    _playerStates.clear();
    _setsWon.clear();
    _legsWon.clear();
    _shanghaiHits.clear();
    _bustInProgress = false;
    _matchStartTime = DateTime.now();
    _currentRound = 1;

    for (final p in _players) {
      final id = p['id'] as String;
      _playerStates[id] = _PlayerState(
        score: _startingScore,
        totalSum: 0,
        totalDarts: 0,
      );
      _setsWon[id] = 0;
      _legsWon[id] = 0;

      if (_gameMode == 'shanghai') {
        _shanghaiHits[id] = {};
      }
    }

    _activeIndex = 0;
    _throwsInTurn = 0;

    _sendInitialUpdates();
  }

  void _sendInitialUpdates() {
    if (_isDisposed) return;

    for (int i = 0; i < _players.length; i++) {
      final id = _players[i]['id'] as String;
      final state = _playerStates[id]!;
      final isActive = i == _activeIndex;

      _sendPlayerUpdate(id, state, 0.0, active: isActive);
    }

    print('[FakePiClient] ✓ Initiale Updates für ${_players.length} Spieler gesendet (Modus: $_gameMode)');
  }

  void _startAutoPlay() {
    if (_isDisposed) return;

    _autoThrowTimer?.cancel();
    _autoThrowTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_bustInProgress && !_isDisposed) {
        _simulateThrow();
      }
    });
  }

  // ──────────────────────────────────────
  // WURF-SIMULATION: Dispatcher nach Modus
  // ──────────────────────────────────────

  void _simulateThrow() {
    if (_players.isEmpty || _bustInProgress || _isDisposed) return;

    if (_isRoundMode) {
      _simulateRoundThrow();
    } else {
      _simulateX01Throw();
    }
  }

  // ──────────────────────────────────────
  // X01-MODUS: Countdown, Bust, Legs/Sets
  // ──────────────────────────────────────

  void _simulateX01Throw() {
    final activeId = _players[_activeIndex]['id'] as String;
    final state = _playerStates[activeId]!;

    final dartValue = _generateX01DartValue(state.score);
    final newScore = state.score - dartValue;

    // Bust-Check
    bool isBust = false;

    if (newScore < 0) {
      isBust = true;
    } else if (newScore == 1 && _checkout == 'Double Out') {
      isBust = true;
    } else if (newScore == 0 && _checkout == 'Double Out') {
      bool isValidDouble = (dartValue == 50) ||
          (dartValue % 2 == 0 && dartValue >= 2 && dartValue <= 40);
      if (!isValidDouble) {
        isBust = true;
      }
    }

    if (isBust) {
      print('[FakePiClient] 🚫 BUST! Player $activeId - würde auf $newScore kommen');

      _bustInProgress = true;
      _autoThrowTimer?.cancel();

      state.lastThree = ['—', '—', '—'];
      state.currentSum = 0;
      state.currentDarts = 0;
      _throwsInTurn = 0;

      final avg = state.totalDarts > 0 ? (state.totalSum / state.totalDarts * 3) : 0.0;
      _sendPlayerUpdate(activeId, state, avg, active: true);

      Future.delayed(const Duration(milliseconds: 500), () {
        if (_isDisposed) return;
        if (_bustInProgress) {
          onBust?.call(activeId);

          Future.delayed(const Duration(seconds: 3), () {
            if (_isDisposed) return;
            _bustInProgress = false;
            _throwsInTurn = 3;
            print('[FakePiClient] ⏸️  BUST beendet - Drücke Taste M für Spielerwechsel');
          });
        }
      });

      return;
    }

    // Update Wurf
    state.score = newScore;
    state.currentSum += dartValue;
    state.currentDarts++;
    state.totalSum += dartValue;
    state.totalDarts++;

    _updateBestThrows(state, dartValue);
    state.lastThree[_throwsInTurn] = _formatDart(dartValue);
    _throwsInTurn++;

    final avg = state.totalDarts > 0 ? (state.totalSum / state.totalDarts * 3) : 0.0;
    _sendPlayerUpdate(activeId, state, avg, active: true);

    // Leg gewonnen?
    if (newScore == 0) {
      _autoThrowTimer?.cancel();
      _handleLegWon(activeId);
      return;
    }

    // Nach 3 Würfen: Stoppe und warte auf Taste M
    if (_throwsInTurn >= 3) {
      _autoThrowTimer?.cancel();
      print('[FakePiClient] ⏸️  3 Würfe abgeschlossen - Drücke Taste M');
    }
  }

  // ────────────────────────────────────────────────
  // RUNDEN-MODUS: Shanghai & Best of 9 (Punkte addieren)
  // ────────────────────────────────────────────────

  void _simulateRoundThrow() {
    final activeId = _players[_activeIndex]['id'] as String;
    final state = _playerStates[activeId]!;

    int dartValue;
    String dartLabel;

    if (_gameMode == 'shanghai') {
      final result = _generateShanghaiDart(_currentRound);
      dartValue = result['value'] as int;
      dartLabel = result['label'] as String;

      // SDT-Tracking
      if (dartValue > 0) {
        final multiplier = result['multiplier'] as String;
        _shanghaiHits[activeId] ??= {};
        _shanghaiHits[activeId]!.add(multiplier);
      }
    } else {
      // Best of 9: alle Felder zählen
      dartValue = _generateBestOf9DartValue();
      dartLabel = _formatDart(dartValue);
    }

    // Punkte ADDIEREN (kein Bust möglich!)
    state.score += dartValue;
    state.currentSum += dartValue;
    state.currentDarts++;
    state.totalSum += dartValue;
    state.totalDarts++;

    _updateBestThrows(state, dartValue);
    state.lastThree[_throwsInTurn] = dartLabel;
    _throwsInTurn++;

    final avg = state.totalDarts > 0 ? (state.totalSum / state.totalDarts * 3) : 0.0;
    _sendPlayerUpdate(activeId, state, avg, active: true);

    print('[FakePiClient] 🎯 [$_gameMode R$_currentRound] $activeId: $dartLabel (+$dartValue) → Gesamt: ${state.score}');

    // Shanghai: Prüfe Sofortsieg nach jedem Wurf
    if (_gameMode == 'shanghai' && _throwsInTurn >= 1) {
      final hits = _shanghaiHits[activeId] ?? {};
      if (hits.contains('S') && hits.contains('D') && hits.contains('T')) {
        _autoThrowTimer?.cancel();
        print('[FakePiClient] 🀄 SHANGHAI! Sofortsieg für $activeId in Runde $_currentRound!');
        _handleRoundGameOver(shanghaiWinner: activeId);
        return;
      }
    }

    // Nach 3 Würfen: Stoppe und warte auf Taste M
    if (_throwsInTurn >= 3) {
      _autoThrowTimer?.cancel();
      print('[FakePiClient] ⏸️  3 Würfe abgeschlossen (Runde $_currentRound/$_maxRounds) - Drücke Taste M');
    }
  }

  /// Shanghai: Generiert einen Wurf auf die Zielzahl der aktuellen Runde
  Map<String, dynamic> _generateShanghaiDart(int targetNum) {
    final roll = _random.nextInt(100);

    if (roll < 25) {
      // 25% Miss (anderes Feld getroffen)
      return {'value': 0, 'label': '0', 'multiplier': ''};
    } else if (roll < 55) {
      // 30% Single
      return {'value': targetNum, 'label': 'S$targetNum', 'multiplier': 'S'};
    } else if (roll < 80) {
      // 25% Double
      return {'value': targetNum * 2, 'label': 'D$targetNum', 'multiplier': 'D'};
    } else {
      // 20% Triple
      return {'value': targetNum * 3, 'label': 'T$targetNum', 'multiplier': 'T'};
    }
  }

  /// Best of 9: Generiert einen beliebigen Wurf (alle Felder zählen)
  int _generateBestOf9DartValue() {
    final roll = _random.nextInt(100);
    if (roll < 5) return 0; // 5% Miss
    if (roll < 10) return 25; // 5% Single Bull
    if (roll < 13) return 50; // 3% Bull
    if (roll < 40) return (_random.nextInt(20) + 1); // 27% Single
    if (roll < 70) return (_random.nextInt(20) + 1) * 2; // 30% Double
    return (_random.nextInt(20) + 1) * 3; // 30% Triple
  }

  // ─────────────────────────
  // SPIELER-WECHSEL
  // ─────────────────────────

  void _nextPlayer() {
    if (_isDisposed) return;

    final oldId = _players[_activeIndex]['id'] as String;
    final oldState = _playerStates[oldId]!;

    // Würfe des alten Spielers zurücksetzen
    oldState.lastThree = ['—', '—', '—'];
    oldState.currentSum = 0;
    oldState.currentDarts = 0;

    final avgOld = oldState.totalDarts > 0
        ? (oldState.totalSum / oldState.totalDarts * 3)
        : 0.0;
    _sendPlayerUpdate(oldId, oldState, avgOld, active: false);

    // Nächster Spieler
    _throwsInTurn = 0;
    _bustInProgress = false;
    _activeIndex = (_activeIndex + 1) % _players.length;

    // === Runden-Modus: Rundenende wenn wir zu Spieler 0 zurückkehren ===
    if (_isRoundMode && _activeIndex == 0) {
      _currentRound++;
      print('[FakePiClient] 🔄 Runde $_currentRound / $_maxRounds');

      // Alle Runden gespielt?
      if (_currentRound > _maxRounds) {
        print('[FakePiClient] 🏁 Alle $_maxRounds Runden gespielt!');
        _handleRoundGameOver();
        return;
      }

      // Shanghai: SDT-Hits für neue Runde zurücksetzen
      if (_gameMode == 'shanghai') {
        for (final p in _players) {
          _shanghaiHits[p['id'] as String] = {};
        }
        print('[FakePiClient] 🎯 Shanghai Runde $_currentRound - Ziel: $_currentRound');
      }
    }

    // Nächsten Spieler aktivieren
    final nextId = _players[_activeIndex]['id'] as String;
    final nextState = _playerStates[nextId]!;

    nextState.lastThree = ['—', '—', '—'];
    nextState.currentSum = 0;
    nextState.currentDarts = 0;

    final avgNew = nextState.totalDarts > 0
        ? (nextState.totalSum / nextState.totalDarts * 3)
        : 0.0;
    _sendPlayerUpdate(nextId, nextState, avgNew, active: true);

    print('[FakePiClient] 👤 Spielerwechsel: $oldId → $nextId');
  }

  // ─────────────────────────
  // GAME OVER (Runden-Modi)
  // ─────────────────────────

  void _handleRoundGameOver({String? shanghaiWinner}) {
    if (_isDisposed) return;
    _autoThrowTimer?.cancel();

    final matchDuration = DateTime.now().difference(_matchStartTime);

    // Ermittle Gewinner: höchste Punktzahl oder Shanghai-Sofortsieg
    String? winnerId = shanghaiWinner;
    if (winnerId == null) {
      // Höchste Punktzahl gewinnt
      int maxScore = -1;
      for (final p in _players) {
        final id = p['id'] as String;
        final score = _playerStates[id]!.score;
        if (score > maxScore) {
          maxScore = score;
          winnerId = id;
        }
      }
    }

    final results = _players.map((p) {
      final id = p['id'] as String;
      final state = _playerStates[id]!;
      final avg = state.totalDarts > 0 ? (state.totalSum / state.totalDarts * 3) : 0.0;

      return {
        'id': id,
        'name': p['name'],
        'avg': avg,
        'sum': state.totalSum,
        'darts': state.totalDarts,
        'score': state.score, // Gesamtpunkte
        'setsWon': id == winnerId ? 1 : 0, // Gewinner markieren
        'bestThrows': state.bestThrows,
        'duration': matchDuration.inMinutes,
        'durationSeconds': matchDuration.inSeconds % 60,
        // Runden-spezifische Daten
        'gameMode': _gameMode,
        'roundsPlayed': _currentRound > _maxRounds ? _maxRounds : _currentRound,
        'totalPoints': state.score,
        if (shanghaiWinner != null) 'shanghaiWin': id == shanghaiWinner,
      };
    }).toList();

    print('[FakePiClient] 🎮 GAME OVER ($_gameMode)!');
    if (shanghaiWinner != null) {
      final winnerName = _players.firstWhere((p) => p['id'] == shanghaiWinner)['name'];
      print('  └─ 🀄 Shanghai-Sofortsieg: $winnerName in Runde $_currentRound!');
    }
    for (final r in results) {
      print('  └─ ${r['name']}: ${r['totalPoints']} Punkte, Ø ${(r['avg'] as double).toStringAsFixed(1)}');
    }

    onGameOver?.call(results);
  }

  // ─────────────────────────
  // X01: Leg/Set/Game Over
  // ─────────────────────────

  void _handleLegWon(String playerId) {
    if (_isDisposed) return;

    _legsWon[playerId] = (_legsWon[playerId] ?? 0) + 1;
    final legsNeeded = (_legsPerSet / 2).ceil();

    print('[FakePiClient] 🏁 Player $playerId gewinnt Leg! (${_legsWon[playerId]}/$legsNeeded)');

    onLegWon?.call(playerId, _legsWon[playerId]!, legsNeeded);

    if (_legsWon[playerId]! >= legsNeeded) {
      Future.delayed(const Duration(milliseconds: 500), () {
        if (!_isDisposed) _handleSetWon(playerId);
      });
    }
  }

  void _handleSetWon(String playerId) {
    if (_isDisposed) return;

    _setsWon[playerId] = (_setsWon[playerId] ?? 0) + 1;
    final setsNeeded = (_bestOfSets / 2).ceil();

    print('[FakePiClient] 🏆 Player $playerId gewinnt Set! (${_setsWon[playerId]}/$setsNeeded)');

    onSetWon?.call(playerId, _setsWon[playerId]!, setsNeeded);
  }

  void _handleX01GameOver() {
    if (_isDisposed) return;
    _autoThrowTimer?.cancel();

    final matchDuration = DateTime.now().difference(_matchStartTime);

    final results = _players.map((p) {
      final id = p['id'] as String;
      final state = _playerStates[id]!;
      final avg = state.totalDarts > 0 ? (state.totalSum / state.totalDarts * 3) : 0.0;

      return {
        'id': id,
        'name': p['name'],
        'avg': avg,
        'sum': state.totalSum,
        'darts': state.totalDarts,
        'score': state.score,
        'setsWon': _setsWon[id] ?? 0,
        'bestThrows': state.bestThrows,
        'duration': matchDuration.inMinutes,
        'durationSeconds': matchDuration.inSeconds % 60,
        'gameMode': 'x01',
      };
    }).toList();

    print('[FakePiClient] 🎮 GAME OVER (X01)!');
    for (final r in results) {
      print('  └─ ${r['name']}: Ø ${(r['avg'] as double).toStringAsFixed(1)}, Sets: ${r['setsWon']}');
    }

    onGameOver?.call(results);
  }

  // ─────────────────────────
  // HELPER
  // ─────────────────────────

  void _updateBestThrows(_PlayerState state, int dartValue) {
    state.bestThrows.add(dartValue);
    state.bestThrows.sort((a, b) => b.compareTo(a));
    if (state.bestThrows.length > 3) {
      state.bestThrows = state.bestThrows.sublist(0, 3);
    }
  }

  int _generateX01DartValue(int remainingScore) {
    if (remainingScore <= 60) {
      if (_checkout == 'Double Out') {
        if (remainingScore == 50) {
          return _random.nextInt(100) < 30 ? 50 : _random.nextInt(20) + 1;
        }
        if (remainingScore % 2 == 0 && remainingScore >= 2 && remainingScore <= 40) {
          return _random.nextInt(100) < 30 ? remainingScore : _random.nextInt(20) + 1;
        }
        if (remainingScore % 2 == 1) {
          return _random.nextInt(100) < 50 ? 1 : _random.nextInt(20) + 1;
        } else if (remainingScore > 40) {
          final setupScore = remainingScore - (_random.nextInt(10) + 1) * 2;
          if (setupScore > 0 && setupScore % 2 == 0 && setupScore <= 40) {
            return remainingScore - setupScore;
          }
        }
        return _random.nextInt(20) + 1;
      } else {
        if (remainingScore <= 60) {
          return _random.nextInt(100) < 30 ? remainingScore : _random.nextInt(20) + 1;
        }
      }
    }

    final roll = _random.nextInt(100);
    if (roll < 5) return 0;
    if (roll < 15) return _random.nextInt(20) + 1;
    if (roll < 50) return (_random.nextInt(20) + 1) * 3;
    return (_random.nextInt(20) + 1);
  }

  String _formatDart(int value) {
    if (value == 0) return '0';
    if (value == 50) return '50';
    if (value == 25) return '25';
    if (value % 3 == 0 && value <= 60 && value > 0) return 'T${value ~/ 3}';
    if (value % 2 == 0 && value <= 40 && value > 0) return 'D${value ~/ 2}';
    return 'S$value';
  }

  void _sendPlayerUpdate(String playerId, _PlayerState state, double avg, {required bool active}) {
    if (_isDisposed) return;

    final stats = PlayerStats(
      score: state.score,
      sum: state.currentSum,
      darts: state.currentDarts,
      lastThree: List.from(state.lastThree),
      active: active,
      avg: avg,
    );

    onPlayerUpdate?.call(playerId, stats);
  }

  // ─────────────────────────
  // X01: Leg Neustart
  // ─────────────────────────

  void _startNewLeg() {
    if (_isDisposed) return;

    print('[FakePiClient] 🔄 Starte neues Leg...');

    for (final p in _players) {
      final id = p['id'] as String;
      final state = _playerStates[id]!;
      state.score = _startingScore;
      state.currentSum = 0;
      state.currentDarts = 0;
      state.lastThree = ['—', '—', '—'];
    }

    _activeIndex = 0;
    _throwsInTurn = 0;
    _bustInProgress = false;

    _sendInitialUpdates();
  }

  void _startNewSet() {
    if (_isDisposed) return;

    print('[FakePiClient] 🔄 Starte neues Set...');

    for (final p in _players) {
      _legsWon[p['id']] = 0;
    }

    _startNewLeg();
  }

  // ─────────────────────────
  // API-METHODEN
  // ─────────────────────────

  @override
  Future<void> sendActive(String playerId) async {
    if (_isDisposed) return;

    print('[FakePiClient] 👤 Setze aktiven Spieler: $playerId');
    final index = _players.indexWhere((p) => p['id'] == playerId);
    if (index != -1) {
      _activeIndex = index;
      _throwsInTurn = 0;
      _bustInProgress = false;

      for (int i = 0; i < _players.length; i++) {
        final id = _players[i]['id'] as String;
        final state = _playerStates[id]!;
        final isActive = i == _activeIndex;

        if (isActive) {
          state.lastThree = ['—', '—', '—'];
          state.currentSum = 0;
          state.currentDarts = 0;
        }

        final avg = state.totalDarts > 0 ? (state.totalSum / state.totalDarts * 3) : 0.0;
        _sendPlayerUpdate(id, state, avg, active: isActive);
      }
    }
  }

  @override
  Future<void> sendCorrection(String playerId, String value) async {
    if (_isDisposed) return;

    // Korrekturen nur für X01 (bei Runden-Modi sind Würfe additiv ohne Bust-Risiko)
    if (_isRoundMode) {
      print('[FakePiClient] ℹ️  Korrekturen im $_gameMode-Modus nicht unterstützt');
      return;
    }

    print('[FakePiClient] ✏️  Korrektur für $playerId: $value');

    final state = _playerStates[playerId];
    if (state == null) return;

    final parts = value.split(':');
    if (parts.length != 2) return;

    final throwIndex = int.tryParse(parts[0]);
    final dartString = parts[1];

    if (throwIndex == null || throwIndex < 0 || throwIndex > 2) return;

    final newDartValue = _parseDartValue(dartString);
    if (newDartValue == null) return;

    final oldDartString = state.lastThree[throwIndex];
    if (oldDartString == '—') return;

    final oldDartValue = _parseDartValue(oldDartString) ?? 0;
    final difference = newDartValue - oldDartValue;

    final newScore = state.score - difference;

    // Bust-Check
    bool isBust = false;
    if (newScore < 0) {
      isBust = true;
    } else if (newScore == 1 && _checkout == 'Double Out') {
      isBust = true;
    } else if (newScore == 0 && _checkout == 'Double Out') {
      bool isValidDouble = (newDartValue == 50) ||
          (newDartValue % 2 == 0 && newDartValue >= 2 && newDartValue <= 40);
      if (!isValidDouble) isBust = true;
    }

    if (isBust) {
      onBust?.call(playerId);
      state.lastThree = ['—', '—', '—'];
      state.currentSum = 0;
      state.currentDarts = 0;
      final avg = state.totalDarts > 0 ? (state.totalSum / state.totalDarts * 3) : 0.0;
      _sendPlayerUpdate(playerId, state, avg, active: true);
      return;
    }

    state.score = newScore;
    state.currentSum += difference;
    state.totalSum += difference;
    state.lastThree[throwIndex] = dartString;

    final avg = state.totalDarts > 0 ? (state.totalSum / state.totalDarts * 3) : 0.0;
    _sendPlayerUpdate(playerId, state, avg, active: playerId == _players[_activeIndex]['id']);

    if (newScore == 0) {
      _autoThrowTimer?.cancel();
      _handleLegWon(playerId);
    }
  }

  int? _parseDartValue(String dartStr) {
    if (dartStr == '—' || dartStr.isEmpty) return null;
    if (dartStr == '0') return 0;
    if (dartStr == '50') return 50;
    if (dartStr == '25') return 25;

    if (dartStr.length >= 2) {
      final multiplier = dartStr[0];
      final number = int.tryParse(dartStr.substring(1));
      if (number == null) return null;

      switch (multiplier) {
        case 'T': return number * 3;
        case 'D': return number * 2;
        case 'S': return number;
        default: return int.tryParse(dartStr);
      }
    }

    return int.tryParse(dartStr);
  }

  @override
  Future<void> sendScore(int score) async {
    if (_isDisposed) return;
    print('[FakePiClient] ℹ️  Manueller Score: $score (nicht implementiert in Fake)');
  }

  @override
  Future<void> sendUndo() async {
    if (_isDisposed) return;
    print('[FakePiClient] ↩️  Undo (nicht implementiert in Fake)');
  }

  @override
  Future<void> sendNextPlayer() async {
    if (_isDisposed) return;

    if (_bustInProgress) {
      print('[FakePiClient] ⚠️  Taste M ignoriert - BUST-Dialog läuft noch');
      return;
    }

    if (_throwsInTurn < 3) {
      print('[FakePiClient] ⚠️  Taste M ignoriert - erst ${_throwsInTurn}/3 Würfe gemacht');
      return;
    }

    print('[FakePiClient] 🔘 Taste M gedrückt - Spielerwechsel');

    _autoThrowTimer?.cancel();
    _nextPlayer();

    // Auto-Play nur fortsetzen wenn Spiel nicht vorbei ist
    if (!_isDisposed) {
      _startAutoPlay();
    }
  }

  @override
  Future<void> sendLegConfirmed(String playerId) async {
    if (_isDisposed) return;
    // Nur für X01 relevant
    if (_isRoundMode) return;

    print('[FakePiClient] 🏁 Leg bestätigt für: $playerId');
    _startNewLeg();
    _startAutoPlay();
  }

  @override
  Future<void> sendSetConfirmed(String playerId) async {
    if (_isDisposed) return;
    // Nur für X01 relevant
    if (_isRoundMode) return;

    print('[FakePiClient] 🏆 Set bestätigt für: $playerId');

    final setsNeeded = (_bestOfSets / 2).ceil();
    if (_setsWon[playerId]! >= setsNeeded) {
      _handleX01GameOver();
    } else {
      _startNewSet();
      _startAutoPlay();
    }
  }

  @override
  Future<void> dispose() async {
    _isDisposed = true;
    _autoThrowTimer?.cancel();
    _autoThrowTimer = null;
    _isConnected = false;
    onConnectionStatusChange?.call(false);

    onPlayerUpdate = null;
    onConnectionStatusChange = null;
    onBust = null;
    onLegWon = null;
    onSetWon = null;
    onGameOver = null;

    print('[FakePiClient] ✓ Fake-Client beendet');
  }
}

class _PlayerState {
  int score;
  int currentSum;
  int currentDarts;
  int totalSum;
  int totalDarts;
  List<String> lastThree;
  List<int> bestThrows;

  _PlayerState({
    required this.score,
    this.currentSum = 0,
    this.currentDarts = 0,
    this.totalSum = 0,
    this.totalDarts = 0,
  }) : lastThree = ['—', '—', '—'],
        bestThrows = [];
}