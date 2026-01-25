import 'dart:async';
import 'dart:math';

import '../models/player_stats.dart';
import 'pi_client_base.dart';
import 'websocket_pi_client.dart';

/// Hybrid-Client: Nutzt WebSocket für Screen-Sync, simuliert aber Würfe lokal
/// Perfekt zum Testen ohne echten Pi, aber MIT Multi-Device-Sync
class HybridPiClient implements PiClientBase {
  final WebSocketPiClient _wsClient;
  
  // Simulation State
  Timer? _autoThrowTimer;
  List<Map<String, dynamic>> _players = [];
  final Map<String, _PlayerState> _playerStates = {};
  int _activeIndex = 0;
  int _throwsInTurn = 0;
  final Random _random = Random();
  bool _bustInProgress = false;
  DateTime _matchStartTime = DateTime.now();
  bool _isDisposed = false;
  bool _gameStarted = false;

  // Game Settings
  int _startingScore = 501;
  String _checkout = 'Double Out';
  int _bestOfSets = 1;
  int _legsPerSet = 3;

  // Leg/Set Tracking
  final Map<String, int> _setsWon = {};
  final Map<String, int> _legsWon = {};

  HybridPiClient(this._wsClient);

  // -------------------------
  // Callbacks - delegieren an wsClient für Screen-Sync
  // -------------------------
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
  bool get isConnected => _wsClient.isConnected;

  @override
  Future<void> connect() async {
    // WebSocket verbinden für Screen-Sync
    await _wsClient.connect();
    onConnectionStatusChange?.call(_wsClient.isConnected);
  }

  @override
  Future<void> sendRoster(
    List<Map<String, dynamic>> roster, {
    int? startingScore,
    String? checkout,
    int? bestOfSets,
    int? legsPerSet,
  }) async {
    // An WebSocket senden für Screen-Sync
    await _wsClient.sendRoster(
      roster,
      startingScore: startingScore,
      checkout: checkout,
      bestOfSets: bestOfSets,
      legsPerSet: legsPerSet,
    );

    // Lokale Simulation initialisieren
    _players = roster;
    _startingScore = startingScore ?? 501;
    _checkout = checkout ?? 'Double Out';
    _bestOfSets = bestOfSets ?? 1;
    _legsPerSet = legsPerSet ?? 3;

    print('[HybridClient] 📋 Roster: ${roster.length} Spieler, $_startingScore Start');

    _initializeGame();
    
    // Kurz warten dann Auto-Play starten
    await Future.delayed(const Duration(milliseconds: 500));
    
    if (!_isDisposed) {
      _startAutoPlay();
    }
  }

  void _initializeGame() {
    _playerStates.clear();
    _setsWon.clear();
    _legsWon.clear();
    _bustInProgress = false;
    _matchStartTime = DateTime.now();
    _gameStarted = true;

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
    
    // Initiale Updates senden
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
    
    print('[HybridClient] ✓ Initiale Updates für ${_players.length} Spieler');
  }

  void _startAutoPlay() {
    if (_isDisposed || !_gameStarted) return;
    
    _autoThrowTimer?.cancel();
    _autoThrowTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_bustInProgress && !_isDisposed) {
        _simulateThrow();
      }
    });
    
    print('[HybridClient] 🎯 Auto-Play gestartet');
  }

  void _simulateThrow() {
    if (_players.isEmpty || _bustInProgress || _isDisposed) return;

    final activeId = _players[_activeIndex]['id'] as String;
    final state = _playerStates[activeId]!;

    // Simuliere einen Wurf
    final dartValue = _generateDartValue(state.score);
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
      print('[HybridClient] 🚫 BUST! $activeId');
      _handleBust(activeId, state);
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

    final avg = state.totalDarts > 0 ? (state.totalSum / state.totalDarts * 3) : 0.0;

    print('[HybridClient] 🎯 Wurf: ${_formatDart(dartValue)} (${dartValue}p) → Score: $newScore');

    _sendPlayerUpdate(activeId, state, avg, active: true);

    // Leg gewonnen?
    if (newScore == 0) {
      _autoThrowTimer?.cancel();
      _handleLegWon(activeId);
      return;
    }

    // Nach 3 Würfen: Stoppe und warte auf Spielerwechsel
    if (_throwsInTurn >= 3) {
      _autoThrowTimer?.cancel();
      print('[HybridClient] ⏸️ 3 Würfe - Doppeltipp oder M für Wechsel');
    }
  }

  void _handleBust(String activeId, _PlayerState state) {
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
      onBust?.call(activeId);

      Future.delayed(const Duration(seconds: 3), () {
        if (_isDisposed) return;
        _bustInProgress = false;
        _throwsInTurn = 3;
        print('[HybridClient] ⏸️ BUST beendet - Doppeltipp für Wechsel');
      });
    });
  }

  int _generateDartValue(int remainingScore) {
    if (remainingScore <= 60 && _checkout == 'Double Out') {
      if (remainingScore == 50) {
        return _random.nextInt(100) < 30 ? 50 : _random.nextInt(20) + 1;
      }
      if (remainingScore % 2 == 0 && remainingScore >= 2 && remainingScore <= 40) {
        return _random.nextInt(100) < 30 ? remainingScore : _random.nextInt(20) + 1;
      }
      if (remainingScore % 2 == 1) {
        return _random.nextInt(100) < 50 ? 1 : _random.nextInt(20) + 1;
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
    if (value % 3 == 0 && value <= 60) return 'T${value ~/ 3}';
    if (value % 2 == 0 && value <= 40) return 'D${value ~/ 2}';
    return 'S$value';
  }

  void _handleLegWon(String playerId) {
    if (_isDisposed) return;
    
    _legsWon[playerId] = (_legsWon[playerId] ?? 0) + 1;
    final legsNeeded = (_legsPerSet / 2).ceil();

    print('[HybridClient] 🏁 Leg gewonnen: $playerId (${_legsWon[playerId]}/$legsNeeded)');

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

    print('[HybridClient] 🏆 Set gewonnen: $playerId (${_setsWon[playerId]}/$setsNeeded)');

    onSetWon?.call(playerId, _setsWon[playerId]!, setsNeeded);
  }

  void _handleGameOver() {
    if (_isDisposed) return;
    
    _autoThrowTimer?.cancel();
    _gameStarted = false;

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
        'duration': matchDuration.inMinutes,
        'durationSeconds': matchDuration.inSeconds % 60,
      };
    }).toList();

    print('[HybridClient] 🎮 GAME OVER!');
    onGameOver?.call(results);
  }

  void _startNewLeg() {
    if (_isDisposed) return;
    
    print('[HybridClient] 🔄 Neues Leg');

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
    
    print('[HybridClient] 🔄 Neues Set');

    for (final p in _players) {
      _legsWon[p['id']] = 0;
    }

    _startNewLeg();
  }

  void _nextPlayer() {
    if (_isDisposed) return;
    
    final oldId = _players[_activeIndex]['id'] as String;
    final oldState = _playerStates[oldId]!;

    oldState.lastThree = ['—', '—', '—'];
    oldState.currentSum = 0;
    oldState.currentDarts = 0;
    
    final avgOld = oldState.totalDarts > 0
        ? (oldState.totalSum / oldState.totalDarts * 3)
        : 0.0;
    _sendPlayerUpdate(oldId, oldState, avgOld, active: false);

    _throwsInTurn = 0;
    _bustInProgress = false;
    _activeIndex = (_activeIndex + 1) % _players.length;
    
    final nextId = _players[_activeIndex]['id'] as String;
    final nextState = _playerStates[nextId]!;

    nextState.lastThree = ['—', '—', '—'];
    nextState.currentSum = 0;
    nextState.currentDarts = 0;
    
    final avgNew = nextState.totalDarts > 0
        ? (nextState.totalSum / nextState.totalDarts * 3)
        : 0.0;
    _sendPlayerUpdate(nextId, nextState, avgNew, active: true);
    
    print('[HybridClient] 👤 Wechsel: $oldId → $nextId');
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

  @override
  Future<void> sendActive(String playerId) async {
    if (_isDisposed) return;
    
    final index = _players.indexWhere((p) => p['id'] == playerId);
    if (index != -1) {
      _activeIndex = index;
      _throwsInTurn = 0;
      _bustInProgress = false;
      _sendInitialUpdates();
    }
  }

  @override
  Future<void> sendCorrection(String playerId, String value) async {
    // Korrektur-Logik hier (kann vom FakePiClient kopiert werden)
    print('[HybridClient] ✏️ Korrektur: $playerId = $value');
  }

  @override
  Future<void> sendScore(int score) async {
    print('[HybridClient] Score: $score');
  }

  @override
  Future<void> sendUndo() async {
    print('[HybridClient] Undo');
  }

  @override
  Future<void> sendNextPlayer() async {
    if (_isDisposed) return;
    
    if (_bustInProgress) {
      print('[HybridClient] ⚠️ BUST läuft noch');
      return;
    }

    if (_throwsInTurn < 3) {
      print('[HybridClient] ⚠️ Erst ${_throwsInTurn}/3 Würfe');
      return;
    }

    print('[HybridClient] 🔘 Spielerwechsel');

    _autoThrowTimer?.cancel();
    _nextPlayer();
    _startAutoPlay();
  }

  @override
  Future<void> sendLegConfirmed(String playerId) async {
    if (_isDisposed) return;
    
    print('[HybridClient] 🏁 Leg bestätigt');
    _startNewLeg();
    _startAutoPlay();
  }

  @override
  Future<void> sendSetConfirmed(String playerId) async {
    if (_isDisposed) return;
    
    print('[HybridClient] 🏆 Set bestätigt');

    final setsNeeded = (_bestOfSets / 2).ceil();
    if (_setsWon[playerId]! >= setsNeeded) {
      _handleGameOver();
    } else {
      _startNewSet();
      _startAutoPlay();
    }
  }

  @override
  Future<void> dispose() async {
    _isDisposed = true;
    _gameStarted = false;
    _autoThrowTimer?.cancel();
    _autoThrowTimer = null;
    
    // WebSocket NICHT disposen - der ist global!
    // _wsClient.dispose();  // ← NICHT!
    
    onPlayerUpdate = null;
    onConnectionStatusChange = null;
    onBust = null;
    onLegWon = null;
    onSetWon = null;
    onGameOver = null;
    
    print('[HybridClient] ✓ Disposed');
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