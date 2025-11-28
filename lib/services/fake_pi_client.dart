import 'dart:async';
import 'dart:math';

import '../models/player_stats.dart';
import 'pi_client_base.dart';

/// Fake Pi-Client für lokale Tests ohne Hardware
/// Simuliert automatische Würfe alle 2 Sekunden
/// 
/// Verwendung im GameScreen:
/// ```dart
/// final client = FakePiClient();
/// ```
class FakePiClient implements PiClientBase {
  // -------------------- Basis-Implementierung --------------------
  
  @override
  PlayerUpdate? onPlayerUpdate;

  @override
  ConnectionStatusChange? onConnectionStatusChange;

  @override
  bool get isConnected => _isConnected;
  bool _isConnected = false;

  // -------------------- Simulation-Zustand --------------------
  
  final Map<String, PlayerStats> _stats = {};
  List<String> _playerOrder = [];
  Timer? _simulationTimer;
  Timer? _buttonWaitTimer;
  bool _isSwitching = false;
  bool _waitingForButton = false;
  String? _pendingPlayerId;
  final Random _random = Random();
  int _targetScore = 501; // Wird durch sendRoster überschrieben

  @override
  Future<void> connect() async {
    _isConnected = true;
    onConnectionStatusChange?.call(true);
    print('[FakePiClient] ✓ Verbindung simuliert');
  }

  @override
  Future<void> sendRoster(List<Map<String, dynamic>> players, {int? startingScore}) async {
    if (!_isConnected) {
      print('[FakePiClient] ✗ Nicht verbunden - Roster ignoriert');
      return;
    }

    // Verwende den übergebenen Score oder Standard 501
    _targetScore = startingScore ?? 501;

    _playerOrder = players.map((p) => p['id'] as String).toList();
    print('[FakePiClient] ✓ Roster: ${_playerOrder.length} Spieler (Starting Score: $_targetScore)');

    // Initialisiere Stats für alle Spieler
    for (final p in players) {
      final id = p['id'] as String;
      final name = p['name'] as String;
      _stats[id] = PlayerStats(
        score: _targetScore, 
        sum: 0,
        darts: 0,
        lastThree: const ['—', '—', '—'],
        active: false,
      );
      print('[FakePiClient]   → $name (ID: $id)');
    }

    // Starte Spiel mit dem ersten Spieler
    if (_playerOrder.isNotEmpty) {
      final firstId = _playerOrder.first;
      _stats[firstId] = _stats[firstId]!.copyWith(active: true);
      print('[FakePiClient] ✓ Erster Spieler aktiviert: $firstId');
      
      // Sende Initial-Status für alle Spieler
      for (final id in _playerOrder) {
        onPlayerUpdate?.call(id, _stats[id]!);
      }

      // Starte die Wurf-Simulation
      _startSimulation();
    }
  }
  
  @override
  Future<void> dispose() async {
    _simulationTimer?.cancel();
    _buttonWaitTimer?.cancel();
    _isConnected = false;
    onConnectionStatusChange?.call(false);
    print('[FakePiClient] ✓ Verbindung getrennt');
  }
  
  // -------------------- Simulations-Logik --------------------

  void _startSimulation() {
    _simulationTimer?.cancel();
    _simulationTimer = Timer.periodic(const Duration(seconds: 2), (timer) {
      if (!_isSwitching) {
        _simulateThrow();
      }
    });
    print('[FakePiClient] ✓ Simulation gestartet (Wurf alle 2s)');
  }

  void _simulateThrow() {
    final currentId = _playerOrder.firstWhere(
      (id) => _stats[id]?.active == true,
      orElse: () => '',
    );

    if (currentId.isEmpty) return;

    final currentStats = _stats[currentId]!;
    
    if (currentStats.darts >= 3) return;

    final newDarts = currentStats.darts + 1;
    
    // 1. Neuen Wurf generieren
    final score = _generateRealisticThrow();
    final newScore = (currentStats.score - score).clamp(0, _targetScore);
    final newSum = currentStats.sum + score;
    
    // 2. lastThree aktualisieren
    final List<String> newLastThree = List.from(currentStats.lastThree);
    newLastThree[newDarts - 1] = score.toString();
    
    // 3. Durchschnitt berechnen
    final totalDarts = currentStats.darts + 1;
    final avg = totalDarts > 0 ? (newSum / totalDarts * 3) : 0.0;
    
    // 4. Stats erstellen
    final newStats = currentStats.copyWith(
      score: newScore,
      sum: newSum,
      darts: newDarts,
      lastThree: newLastThree,
    );

    _stats[currentId] = newStats;
    
    print('[FakePiClient] 🎯 Wurf #$newDarts: $score Pkt (Rest: $newScore, Ø: ${avg.toStringAsFixed(1)})');
    
    // 5. Update senden
    onPlayerUpdate?.call(currentId, newStats);

    // 6. Zugende-Prüfung
    if (newDarts == 3 || newStats.score == 0) {
      _handleTurnEnd(currentId);
    }
  }

  // -------------------- Zugende & Rotation --------------------

  void _handleTurnEnd(String currentId) async {
    _isSwitching = true;
    _waitingForButton = true;
    _pendingPlayerId = currentId;
    
    final finalScore = _stats[currentId]!.score;
    final isWinner = finalScore == 0;
    
    print('[FakePiClient] ${isWinner ? "🏆" : "⏸️"} Zug beendet für $currentId ${isWinner ? "(GEWONNEN!)" : ""}');
    
    // 1. Sende das Update, dass der Zug beendet ist
    _stats[currentId] = _stats[currentId]!.copyWith(active: false);
    onPlayerUpdate?.call(currentId, _stats[currentId]!);
    
    print('[FakePiClient] ⏸️  Warte auf Taster-Druck (Taste M drücken)...');
    
    // KEIN automatischer Timer mehr - nur manueller Button/Taste!
    // (Für echte Tests ohne Wartezeit kann man hier optional einen sehr langen Timer setzen)
  }

  Future<void> _switchToNextPlayer(String currentId) async {
    if (!_waitingForButton) return; // Bereits gewechselt
    
    _waitingForButton = false;
    _buttonWaitTimer?.cancel();
    
    // Finde den nächsten Spieler, der noch im Spiel ist
    final idx = _playerOrder.indexOf(currentId);
    String? nextActiveId;
    for (int step = 1; step <= _playerOrder.length; step++) {
      final i = (idx + step) % _playerOrder.length;
      final checkId = _playerOrder[i];
      if (_stats[checkId]!.score > 0) {
        nextActiveId = checkId;
        break;
      }
    }
    
    if (nextActiveId != null) {
      // Setze den nächsten Spieler auf aktiv
      _stats[nextActiveId] = _stats[nextActiveId]!.copyWith(
        active: true,
        darts: 0,
        sum: 0,
        lastThree: const ['—', '—', '—'],
      );
      
      print('[FakePiClient] 🔘 Taster gedrückt - Nächster Spieler: $nextActiveId');
      
      // Sende das Update des neuen aktiven Spielers
      onPlayerUpdate?.call(nextActiveId, _stats[nextActiveId]!);
    } else {
      print('[FakePiClient] 🎮 Spiel beendet - Alle fertig!');
      _simulationTimer?.cancel();
    }
    
    _isSwitching = false;
    _pendingPlayerId = null;
  }
  
  // -------------------- Hilfsfunktionen --------------------
  
  /// Generiert realistische Wurf-Werte basierend auf typischen Darts-Ergebnissen
  int _generateRealisticThrow() {
    final rand = _random.nextDouble();
    
    // Profi-Verteilung (angepasst für realistische Spiele)
    if (rand < 0.25) return 60;  // Triple 20 (25%)
    if (rand < 0.40) return 45;  // Triple 15 (15%)
    if (rand < 0.55) return 40;  // Double 20 (15%)
    if (rand < 0.65) return 26;  // 20 + 6 (10%)
    if (rand < 0.75) return 41;  // 20 + 1 + 20 (10%)
    if (rand < 0.85) return 20;  // Single 20 (10%)
    if (rand < 0.90) return 25;  // Bull (5%)
    if (rand < 0.95) return 5;   // Single 5 (5%)
    
    // Fehler/Misses (5%)
    return [0, 1, 3, 7][_random.nextInt(4)];
  }

  // -------------------- Manuelle Steuerung (für spätere Features) --------------------

  @override
  Future<void> sendScore(int score) async {
    print('[FakePiClient] ℹ️  Manueller Score: $score (nicht implementiert)');
  }
  
  @override
  Future<void> sendUndo() async {
    print('[FakePiClient] ↩️  Undo (nicht implementiert)');
  }

  @override
  Future<void> sendActive(String playerId) async {
    print('[FakePiClient] 👤 Aktiviere Spieler: $playerId (nicht implementiert)');
  }

  @override
  Future<void> sendCorrection(String playerId, String value) async {
    print('[FakePiClient] ✏️  Korrektur für $playerId: $value (nicht implementiert)');
  }

  @override
  Future<void> sendNextPlayer() async {
    // Taster wurde gedrückt (manuell oder automatisch)
    if (_waitingForButton && _pendingPlayerId != null) {
      print('[FakePiClient] 🔘 sendNextPlayer() aufgerufen');
      await _switchToNextPlayer(_pendingPlayerId!);
    } else {
      print('[FakePiClient] ⚠️  sendNextPlayer() - kein Spielerwechsel ausstehend');
    }
  }
}
