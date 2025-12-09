import 'dart:async';
import 'dart:math';

import '../models/player_stats.dart';
import 'pi_client_base.dart';

/// Fake Pi-Client für Development/Testing ohne echten Raspberry Pi
/// Simuliert automatische Würfe und komplettes Spiel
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
  Timer? _autoThrowTimer;
  List<Map<String, dynamic>> _players = [];
  final Map<String, _PlayerState> _playerStates = {};
  int _activeIndex = 0;
  int _throwsInTurn = 0;
  final Random _random = Random();

  // Game Settings
  int _startingScore = 501;
  String _checkout = 'Double Out';
  int _bestOfSets = 1;
  int _legsPerSet = 3;

  // Leg/Set Tracking
  final Map<String, int> _setsWon = {};
  final Map<String, int> _legsWon = {};

  @override
  Future<void> connect() async {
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
    _players = roster;
    _startingScore = startingScore ?? 501;
    _checkout = checkout ?? 'Double Out';
    _bestOfSets = bestOfSets ?? 1;
    _legsPerSet = legsPerSet ?? 3;

    print('[FakePiClient] 📋 Roster empfangen: ${roster.length} Spieler');
    print('  └─ Score: $_startingScore, Checkout: $_checkout');
    print('  └─ Best-of-$_bestOfSets Sets, $_legsPerSet Legs/Set');

    _initializeGame();
    _startAutoPlay();
  }

  void _initializeGame() {
    _playerStates.clear();
    _setsWon.clear();
    _legsWon.clear();

    for (final p in _players) {
      final id = p['id'] as String;
      _playerStates[id] = _PlayerState(
        score: _startingScore,
        totalSum: 0,
        totalDarts: 0,
      );
      _setsWon[id] = 0;
      _legsWon[id] = 0;
    }

    _activeIndex = 0;
    _throwsInTurn = 0;
    _setActivePlayer(_players[0]['id']);
  }

  void _startAutoPlay() {
    _autoThrowTimer?.cancel();
    _autoThrowTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _simulateThrow();
    });
  }

  void _simulateThrow() {
    if (_players.isEmpty) return;

    final activeId = _players[_activeIndex]['id'] as String;
    final state = _playerStates[activeId]!;

    // Simuliere einen Wurf
    final dartValue = _generateDartValue(state.score);
    final newScore = state.score - dartValue;

    // Bust-Check
    bool isBust = false;

    if (newScore < 0) {
      isBust = true; // Überworfen
    } else if (newScore == 1 && _checkout == 'Double Out') {
      isBust = true; // Score 1 ist unmöglich bei Double Out (kein D0.5)
    } else if (newScore == 0 && _checkout == 'Double Out') {
      // Bei Double Out muss der letzte Wurf ein Doppel sein!
      // Prüfe ob dartValue ein gültiges Doppel ist
      bool isValidDouble = (dartValue == 50) || // Bull
          (dartValue % 2 == 0 && dartValue >= 2 && dartValue <= 40); // D1-D20
      if (!isValidDouble) {
        isBust = true; // Nicht mit Doppel beendet!
      }
    }

    if (isBust) {
      print('[FakePiClient] 🚫 BUST! Player $activeId - würde auf $newScore kommen (Dart: ${_formatDart(dartValue)})');
      onBust?.call(activeId);

      // Reset turn
      state.lastThree = ['—', '—', '—'];
      _throwsInTurn = 0;

      // Stoppe und warte auf Taste M für Spielerwechsel
      _autoThrowTimer?.cancel();
      print('[FakePiClient] ⏸️  BUST - Drücke Taste M für Spielerwechsel');
      return;
    }

    // Update Wurf
    state.score = newScore;
    state.currentSum += dartValue;
    state.currentDarts++;
    state.totalSum += dartValue;
    state.totalDarts++;

    // Update lastThree
    state.lastThree[_throwsInTurn] = _formatDart(dartValue);
    _throwsInTurn++;

    // Berechne Average (über alle Legs)
    final avg = state.totalDarts > 0 ? (state.totalSum / state.totalDarts * 3) : 0.0;

    // Sende Update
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
      print('[FakePiClient] ⏸️  3 Würfe abgeschlossen - Drücke Taste M für Spielerwechsel');
    }
  }

  int _generateDartValue(int remainingScore) {
    // Intelligentere Würfe basierend auf verbleibendem Score
    if (remainingScore <= 60) {
      // Finish-Versuch
      if (_checkout == 'Double Out') {
        // Double Out: Muss mit Doppel enden!
        if (remainingScore == 50) {
          // Bull (Doppel-Bull = 50)
          return _random.nextInt(100) < 30 ? 50 : _random.nextInt(20) + 1;
        }
        if (remainingScore % 2 == 0 && remainingScore >= 2 && remainingScore <= 40) {
          // Doppel möglich (D1-D20)
          return _random.nextInt(100) < 30 ? remainingScore : _random.nextInt(20) + 1;
        }
        // Score ungerade oder zu hoch für direktes Doppel
        // Versuche auf gerades Score zu kommen
        if (remainingScore % 2 == 1) {
          // Ungerade → Single werfen um auf gerade zu kommen
          return _random.nextInt(100) < 50 ? 1 : _random.nextInt(20) + 1;
        } else if (remainingScore > 40) {
          // Gerade aber > 40 → Setup für Doppel
          final setupScore = remainingScore - (_random.nextInt(10) + 1) * 2; // Z.B. 50 → 32 (D16)
          if (setupScore > 0 && setupScore % 2 == 0 && setupScore <= 40) {
            return remainingScore - setupScore;
          }
        }
        // Fallback: normaler Wurf
        return _random.nextInt(20) + 1;
      } else {
        // Any Out / Single Out - versuche direktes Finish
        if (remainingScore <= 60) {
          return _random.nextInt(100) < 30 ? remainingScore : _random.nextInt(20) + 1;
        }
      }
    }

    // Normale Würfe (noch weit vom Finish)
    final roll = _random.nextInt(100);
    if (roll < 5) return 0; // 5% Miss
    if (roll < 15) return _random.nextInt(20) + 1; // 10% Single
    if (roll < 50) return (_random.nextInt(20) + 1) * 3; // 35% Triple
    return (_random.nextInt(20) + 1); // 50% normaler Treffer
  }

  String _formatDart(int value) {
    if (value == 0) return '0';
    if (value == 50) return '50';
    if (value == 25) return '25';
    if (value % 3 == 0 && value <= 60) return 'T${value ~/ 3}';
    if (value % 2 == 0 && value <= 40) return 'D${value ~/ 2}';
    return 'S$value';
  }

  void _handleLegWon(String playerId) {
    _legsWon[playerId] = (_legsWon[playerId] ?? 0) + 1;
    final legsNeeded = (_legsPerSet / 2).ceil();

    print('[FakePiClient] 🏁 Player $playerId gewinnt Leg! (${_legsWon[playerId]}/$legsNeeded)');

    onLegWon?.call(playerId, _legsWon[playerId]!, legsNeeded);

    // Set gewonnen?
    if (_legsWon[playerId]! >= legsNeeded) {
      // Warte kurz, dann sende set_won
      Future.delayed(const Duration(milliseconds: 500), () {
        _handleSetWon(playerId);
      });
    }
    // Sonst: Warte auf sendLegConfirmed() um neues Leg zu starten
  }

  void _handleSetWon(String playerId) {
    _setsWon[playerId] = (_setsWon[playerId] ?? 0) + 1;
    final setsNeeded = (_bestOfSets / 2).ceil();

    print('[FakePiClient] 🏆 Player $playerId gewinnt Set! (${_setsWon[playerId]}/$setsNeeded)');

    onSetWon?.call(playerId, _setsWon[playerId]!, setsNeeded);

    // Game Over wird in sendSetConfirmed() geprüft
    // Sonst: Warte auf sendSetConfirmed() um neues Set zu starten
  }

  void _handleGameOver() {
    _autoThrowTimer?.cancel();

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
      };
    }).toList();

    print('[FakePiClient] 👑 GAME OVER!');
    onGameOver?.call(results);
  }

  void _startNewLeg() {
    print('[FakePiClient] 🔄 Starte neues Leg...');

    // Reset Leg-Stats, behalte Total-Stats
    for (final p in _players) {
      final id = p['id'] as String;
      final state = _playerStates[id]!;
      state.score = _startingScore;
      state.currentSum = 0;
      state.currentDarts = 0;
      state.lastThree = ['—', '—', '—'];
      // totalSum und totalDarts bleiben erhalten!
    }

    _throwsInTurn = 0;
    _activeIndex = 0;
    _setActivePlayer(_players[0]['id']);
  }

  void _startNewSet() {
    print('[FakePiClient] 🔄 Starte neues Set...');

    // Reset Legs für neues Set
    for (final p in _players) {
      _legsWon[p['id']] = 0;
    }

    _startNewLeg();
  }

  void _nextPlayer() {
    _throwsInTurn = 0;
    _activeIndex = (_activeIndex + 1) % _players.length;
    final nextId = _players[_activeIndex]['id'] as String;

    // Reset lastThree für vorherigen Spieler
    for (final id in _playerStates.keys) {
      if (id != nextId) {
        _playerStates[id]!.lastThree = ['—', '—', '—'];
        _sendPlayerUpdate(id, _playerStates[id]!,
            _playerStates[id]!.totalDarts > 0
                ? (_playerStates[id]!.totalSum / _playerStates[id]!.totalDarts * 3)
                : 0.0,
            active: false
        );
      }
    }

    _setActivePlayer(nextId);
  }

  void _setActivePlayer(String playerId) {
    final state = _playerStates[playerId]!;
    state.lastThree = ['—', '—', '—'];
    final avg = state.totalDarts > 0 ? (state.totalSum / state.totalDarts * 3) : 0.0;
    _sendPlayerUpdate(playerId, state, avg, active: true);
  }

  void _sendPlayerUpdate(String playerId, _PlayerState state, double avg, {required bool active}) {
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

  @override
  Future<void> sendActive(String playerId) async {
    print('[FakePiClient] 👤 Setze aktiven Spieler: $playerId');
    final index = _players.indexWhere((p) => p['id'] == playerId);
    if (index != -1) {
      _activeIndex = index;
      _throwsInTurn = 0;
      _setActivePlayer(playerId);
    }
  }

  @override
  Future<void> sendCorrection(String playerId, String value) async {
    print('[FakePiClient] ✏️  Korrektur für $playerId: $value');

    final state = _playerStates[playerId];
    if (state == null) {
      print('[FakePiClient] ⚠️  Spieler $playerId nicht gefunden');
      return;
    }

    // Parse "index:value" Format (z.B. "0:T20", "1:D16", "2:0")
    final parts = value.split(':');
    if (parts.length != 2) {
      print('[FakePiClient] ⚠️  Ungültiges Format: $value (erwartet "index:value")');
      return;
    }

    final throwIndex = int.tryParse(parts[0]);
    final dartString = parts[1];

    if (throwIndex == null || throwIndex < 0 || throwIndex > 2) {
      print('[FakePiClient] ⚠️  Ungültiger Index: ${parts[0]}');
      return;
    }

    // Parse den neuen Wurf-Wert
    final newDartValue = _parseDartValue(dartString);
    if (newDartValue == null) {
      print('[FakePiClient] ⚠️  Ungültiger Wurf-Wert: $dartString');
      return;
    }

    // Hole den alten Wurf-Wert an diesem Index
    final oldDartString = state.lastThree[throwIndex];
    if (oldDartString == '—') {
      print('[FakePiClient] ⚠️  Kein Wurf an Index $throwIndex zum Korrigieren');
      return;
    }

    final oldDartValue = _parseDartValue(oldDartString) ?? 0;

    // Berechne die Differenz
    final difference = newDartValue - oldDartValue;

    print('[FakePiClient] 🔄 Ändere Wurf ${throwIndex + 1}: $oldDartString ($oldDartValue) → $dartString ($newDartValue), Diff: $difference');

    // Update Score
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
      if (!isValidDouble) {
        isBust = true;
      }
    }

    if (isBust) {
      print('[FakePiClient] 🚫 Korrektur würde zu BUST führen (Score: $newScore)');
      onBust?.call(playerId);

      // Reset turn
      state.score = _startingScore;
      state.currentSum = 0;
      state.currentDarts = 0;
      state.lastThree = ['—', '—', '—'];

      final avg = state.totalDarts > 0 ? (state.totalSum / state.totalDarts * 3) : 0.0;
      _sendPlayerUpdate(playerId, state, avg, active: true);
      return;
    }

    // Update State
    state.score = newScore;
    state.currentSum += difference;
    state.totalSum += difference;
    state.lastThree[throwIndex] = dartString;

    // Berechne Average
    final avg = state.totalDarts > 0 ? (state.totalSum / state.totalDarts * 3) : 0.0;

    print('[FakePiClient] ✅ Korrektur angewendet: Score=$newScore, CurrentSum=${state.currentSum}, TotalSum=${state.totalSum}, Average=${avg.toStringAsFixed(1)}');

    // Sende Update
    _sendPlayerUpdate(playerId, state, avg, active: playerId == _players[_activeIndex]['id']);

    // Check ob Leg gewonnen wurde
    if (newScore == 0) {
      _autoThrowTimer?.cancel();
      _handleLegWon(playerId);
    }
  }

  int? _parseDartValue(String dartStr) {
    if (dartStr == '—' || dartStr.isEmpty) return null;

    // "0" → 0
    if (dartStr == '0') return 0;

    // "50" (Bull) oder "25" (Single Bull)
    if (dartStr == '50') return 50;
    if (dartStr == '25') return 25;

    // "T20" → 60, "D16" → 32, "S19" → 19
    if (dartStr.length >= 2) {
      final multiplier = dartStr[0];
      final number = int.tryParse(dartStr.substring(1));

      if (number == null) return null;

      switch (multiplier) {
        case 'T':
          return number * 3;
        case 'D':
          return number * 2;
        case 'S':
          return number;
        default:
        // Versuche direkte Zahl zu parsen
          return int.tryParse(dartStr);
      }
    }

    // Fallback: direkte Zahl
    return int.tryParse(dartStr);
  }

  @override
  Future<void> sendScore(int score) async {
    print('[FakePiClient] ℹ️  Manueller Score: $score (nicht implementiert in Fake)');
  }

  @override
  Future<void> sendUndo() async {
    print('[FakePiClient] ↩️  Undo (nicht implementiert in Fake)');
  }

  @override
  Future<void> sendNextPlayer() async {
    // Prüfe ob 3 Würfe gemacht wurden
    if (_throwsInTurn < 3) {
      print('[FakePiClient] ⚠️  Taste M ignoriert - erst ${_throwsInTurn}/3 Würfe gemacht');
      return;
    }

    print('[FakePiClient] 🔘 Taste M gedrückt - Spielerwechsel');

    // Stoppe Auto-Throw
    _autoThrowTimer?.cancel();

    // Wechsel zum nächsten Spieler
    _nextPlayer();

    // Starte Auto-Throw für nächsten Spieler
    _startAutoPlay();
  }

  @override
  Future<void> sendLegConfirmed(String playerId) async {
    print('[FakePiClient] 🏁 Leg bestätigt für: $playerId');

    // Starte neues Leg nach Bestätigung
    _startNewLeg();

    // Restart Auto-Play
    _startAutoPlay();
  }

  @override
  Future<void> sendSetConfirmed(String playerId) async {
    print('[FakePiClient] 🏆 Set bestätigt für: $playerId');

    final setsNeeded = (_bestOfSets / 2).ceil();
    if (_setsWon[playerId]! >= setsNeeded) {
      // Game Over
      _handleGameOver();
    } else {
      // Neues Set
      _startNewSet();

      // Restart Auto-Play
      _startAutoPlay();
    }
  }

  @override
  Future<void> dispose() async {
    _autoThrowTimer?.cancel();
    _isConnected = false;
    onConnectionStatusChange?.call(false);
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

  _PlayerState({
    required this.score,
    this.currentSum = 0,
    this.currentDarts = 0,
    this.totalSum = 0,
    this.totalDarts = 0,
  }) : lastThree = ['—', '—', '—'];
}