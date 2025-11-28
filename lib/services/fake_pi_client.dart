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
  BustCallback? onBust;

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
  String _checkoutRule = 'Double'; // 'Single', 'Double', 'Master' - wird durch sendRoster überschrieben
  bool _isPaused = false; // Pausiert die Simulation

  @override
  Future<void> connect() async {
    _isConnected = true;
    onConnectionStatusChange?.call(true);
    print('[FakePiClient] ✓ Verbindung simuliert');
  }

  @override
  Future<void> sendRoster(List<Map<String, dynamic>> players, {int? startingScore, String? checkout}) async {
    if (!_isConnected) {
      print('[FakePiClient] ✗ Nicht verbunden - Roster ignoriert');
      return;
    }

    // Verwende den übergebenen Score oder Standard 501
    _targetScore = startingScore ?? 501;
    
    // Verwende die übergebene Checkout-Regel oder Standard 'Double'
    _checkoutRule = checkout ?? 'Double';

    _playerOrder = players.map((p) => p['id'] as String).toList();
    print('[FakePiClient] ✓ Roster: ${_playerOrder.length} Spieler (Starting Score: $_targetScore, Checkout: $_checkoutRule)');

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

      // Setze Pause zurück und starte die Wurf-Simulation
      _isPaused = false;
      _isSwitching = false;
      _waitingForButton = false;
      print('[FakePiClient] ▶️  Simulation fortgesetzt');
      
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
    // Pausiert? Dann nichts tun
    if (_isPaused) return;
    
    final currentId = _playerOrder.firstWhere(
      (id) => _stats[id]?.active == true,
      orElse: () => '',
    );

    if (currentId.isEmpty) return;

    final currentStats = _stats[currentId]!;
    
    if (currentStats.darts >= 3) return;

    final newDarts = currentStats.darts + 1;
    
    // 1. Neuen Wurf generieren (jetzt als String mit Notation)
    // Übergebe den aktuellen Score damit gezielt Checkouts geworfen werden können
    final throwValue = _generateRealisticThrow(remainingScore: currentStats.score);
    final score = _parseThrowValue(throwValue);
    final newScore = (currentStats.score - score).clamp(0, _targetScore);
    
    // 2. Checkout-Validierung: Prüfe ob der Wurf gültig ist
    if (currentStats.score - score == 0) {
      // Spieler würde auf exakt 0 kommen
      if (!_isValidCheckout(throwValue)) {
        // Ungültiger Checkout -> Bust (Zug ist beendet, Score bleibt gleich)
        print('[FakePiClient] 🚫 BUST! ${throwValue} ist kein gültiger Checkout für $_checkoutRule (Rest: ${currentStats.score})');
        
        final bustLastThree = List<String>.from(currentStats.lastThree);
        bustLastThree[newDarts - 1] = throwValue;
        
        final bustStats = currentStats.copyWith(
          darts: newDarts,
          lastThree: bustLastThree,
          // Score und Sum bleiben gleich bei Bust
        );
        
        _stats[currentId] = bustStats;
        onPlayerUpdate?.call(currentId, bustStats);
        
        // Informiere GameScreen über den Bust
        onBust?.call(currentId);
        
        // Zug sofort beenden
        _handleTurnEnd(currentId);
        return;
      }
    } else if (currentStats.score - score < 0) {
      // Überworfen -> Bust
      print('[FakePiClient] 🚫 BUST! Überworfen mit ${throwValue} (Rest: ${currentStats.score})');
      
      final bustLastThree = List<String>.from(currentStats.lastThree);
      bustLastThree[newDarts - 1] = throwValue;
      
      final bustStats = currentStats.copyWith(
        darts: newDarts,
        lastThree: bustLastThree,
      );
      
      _stats[currentId] = bustStats;
      onPlayerUpdate?.call(currentId, bustStats);
      
      // Informiere GameScreen über den Bust
      onBust?.call(currentId);
      
      _handleTurnEnd(currentId);
      return;
    }
    
    final newSum = currentStats.sum + score;
    
    // 3. lastThree aktualisieren
    final List<String> newLastThree = List.from(currentStats.lastThree);
    newLastThree[newDarts - 1] = throwValue;
    
    // 4. Durchschnitt berechnen
    final totalDarts = currentStats.darts + 1;
    final avg = totalDarts > 0 ? (newSum / totalDarts * 3) : 0.0;
    
    // 5. Stats erstellen
    final newStats = currentStats.copyWith(
      score: newScore,
      sum: newSum,
      darts: newDarts,
      lastThree: newLastThree,
    );

    _stats[currentId] = newStats;
    
    print('[FakePiClient] 🎯 Wurf #$newDarts: $throwValue ($score Pkt) (Rest: $newScore, Ø: ${avg.toStringAsFixed(1)})');
    
    // 6. Update senden
    onPlayerUpdate?.call(currentId, newStats);

    // 7. Zugende-Prüfung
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
    
    // Wenn jemand gewonnen hat, pausiere die Simulation
    if (isWinner) {
      _isPaused = true;
      print('[FakePiClient] ⏸️  Simulation pausiert - Leg gewonnen');
    }
    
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
  
  /// Prüft ob ein Wurf ein gültiger Checkout für die eingestellte Regel ist
  bool _isValidCheckout(String throwValue) {
    if (throwValue == '0') return false; // Miss kann nie ein Checkout sein
    
    switch (_checkoutRule) {
      case 'Single':
      case 'Single Out':
        // Jeder Wurf außer Miss ist gültig
        return true;
        
      case 'Double':
      case 'Double Out':
        // Nur Doubles oder Bull's Eye (50)
        return throwValue.startsWith('D') || 
               throwValue.startsWith('d') || 
               throwValue == '50';
        
      case 'Master':
      case 'Master Out':
        // Doubles oder Triples
        return throwValue.startsWith('D') || 
               throwValue.startsWith('d') ||
               throwValue.startsWith('T') || 
               throwValue.startsWith('t') ||
               throwValue == '50';
        
      default:
        return true;
    }
  }
  
  /// Generiert realistische Wurf-Werte in Dart-Notation (T20, D20, S20, etc.)
  /// Berücksichtigt den aktuellen Score um mögliche Checkouts zu werfen
  String _generateRealisticThrow({int? remainingScore}) {
    // Wenn ein Score übergeben wurde, versuche gezielt einen Checkout
    if (remainingScore != null && remainingScore > 0 && remainingScore <= 170) {
      // 70% Chance einen Checkout-Versuch zu machen
      if (_random.nextDouble() < 0.7) {
        final checkout = _tryCheckout(remainingScore);
        if (checkout != null) {
          return checkout;
        }
      }
    }
    
    final rand = _random.nextDouble();
    
    // Profi-Verteilung mit korrekter Dart-Notation
    if (rand < 0.25) return 'T20';  // Triple 20 (25%)
    if (rand < 0.35) return 'T19';  // Triple 19 (10%)
    if (rand < 0.45) return 'T18';  // Triple 18 (10%)
    if (rand < 0.55) return 'D20';  // Double 20 (10%)
    if (rand < 0.60) return 'D16';  // Double 16 (5%)
    if (rand < 0.70) return 'S20';  // Single 20 (10%)
    if (rand < 0.75) return 'S19';  // Single 19 (5%)
    if (rand < 0.80) return 'S18';  // Single 18 (5%)
    if (rand < 0.85) return 'S5';   // Single 5 (5%)
    if (rand < 0.88) return '25';   // Bull (3%)
    if (rand < 0.90) return '50';   // Bull's Eye (2%)
    if (rand < 0.95) return 'S1';   // Single 1 (5%)
    
    // Fehler/Misses (5%)
    return '0';
  }
  
  /// Versucht einen passenden Checkout-Wurf für den gegebenen Score zu finden
  String? _tryCheckout(int score) {
    // Checkout-Tabelle für die häufigsten Scores
    switch (_checkoutRule) {
      case 'Double':
      case 'Double Out':
        // Nur gerade Zahlen können mit Double ausgecheckt werden
        if (score % 2 != 0) return null;
        if (score <= 40 && score >= 2) {
          final doubleNum = score ~/ 2;
          return 'D$doubleNum';
        }
        if (score == 50) return '50'; // Bull's Eye
        break;
        
      case 'Single':
      case 'Single Out':
        if (score <= 20) return 'S$score';
        if (score == 25) return '25';
        if (score == 50) return '50';
        break;
        
      case 'Master':
      case 'Master Out':
        // Kann mit Double oder Triple gecheckt werden
        if (score % 2 == 0 && score <= 40 && score >= 2) {
          final doubleNum = score ~/ 2;
          return 'D$doubleNum';
        }
        if (score % 3 == 0 && score <= 60 && score >= 3) {
          final tripleNum = score ~/ 3;
          return 'T$tripleNum';
        }
        if (score == 50) return '50';
        break;
    }
    
    return null;
  }

  /// Parst einen Wurf-String (z.B. "T20", "D16", "S20", "25") und gibt den Score zurück
  int _parseThrowValue(String value) {
    if (value == '0' || value.toLowerCase() == 'miss') return 0;
    
    // Triple (T20 = 60)
    if (value.startsWith('T') || value.startsWith('t')) {
      final num = int.tryParse(value.substring(1)) ?? 0;
      return num * 3;
    }
    
    // Double (D20 = 40)
    if (value.startsWith('D') || value.startsWith('d')) {
      final num = int.tryParse(value.substring(1)) ?? 0;
      return num * 2;
    }
    
    // Single (S20 = 20)
    if (value.startsWith('S') || value.startsWith('s')) {
      final num = int.tryParse(value.substring(1)) ?? 0;
      return num;
    }
    
    // Bull oder Zahl ohne Prefix (25, 50)
    return int.tryParse(value) ?? 0;
  }

  // -------------------- Manuelle Steuerung --------------------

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
    print('[FakePiClient] ✏️  Korrektur für $playerId: $value');
    
    final currentStats = _stats[playerId];
    if (currentStats == null) {
      print('[FakePiClient] ✗ Spieler nicht gefunden: $playerId');
      return;
    }
    
    // WICHTIG: Der throwIndex wird jetzt über einen zusätzlichen Parameter übergeben
    // Da die Methode im Interface keinen throwIndex hat, müssen wir ihn aus dem value parsen
    // Format: "INDEX:VALUE" z.B. "2:D4" bedeutet Wurf-Index 2, Wert D4
    
    int throwIndex;
    String actualValue;
    
    if (value.contains(':')) {
      final parts = value.split(':');
      throwIndex = int.parse(parts[0]);
      actualValue = parts[1];
    } else {
      // Fallback: Finde den letzten Wurf (alte Logik)
      throwIndex = -1;
      for (int i = currentStats.lastThree.length - 1; i >= 0; i--) {
        if (currentStats.lastThree[i] != '—') {
          throwIndex = i;
          break;
        }
      }
      actualValue = value;
    }
    
    if (throwIndex == -1 || throwIndex >= currentStats.lastThree.length) {
      print('[FakePiClient] ✗ Ungültiger Wurf-Index: $throwIndex');
      return;
    }
    
    // Parse alte und neue Werte
    final oldValue = currentStats.lastThree[throwIndex];
    if (oldValue == '—') {
      print('[FakePiClient] ✗ Kein Wurf zum Korrigieren an Index $throwIndex');
      return;
    }
    
    final oldScore = _parseThrowValue(oldValue);
    final newScore = _parseThrowValue(actualValue);
    
    print('[FakePiClient]   Alter Wurf #${throwIndex + 1}: $oldValue ($oldScore Pkt)');
    print('[FakePiClient]   Neuer Wurf #${throwIndex + 1}: $actualValue ($newScore Pkt)');
    
    // Berechne neue Stats
    final scoreDiff = newScore - oldScore;
    final updatedSum = currentStats.sum + scoreDiff;
    final updatedScore = (currentStats.score - scoreDiff).clamp(0, _targetScore);
    
    // Aktualisiere lastThree
    final updatedLastThree = List<String>.from(currentStats.lastThree);
    updatedLastThree[throwIndex] = actualValue;
    
    // Erstelle neue Stats
    final newStats = currentStats.copyWith(
      score: updatedScore,
      sum: updatedSum,
      lastThree: updatedLastThree,
    );
    
    _stats[playerId] = newStats;
    
    print('[FakePiClient] ✓ Korrektur angewendet: Rest-Score = $updatedScore, Summe = $updatedSum');
    
    // Sende Update
    onPlayerUpdate?.call(playerId, newStats);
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
