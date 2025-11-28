class PlayerStats {
  final int score;
  final int sum;
  final int darts;
  final List<String> lastThree;
  final bool active;

  const PlayerStats({
    required this.score,
    required this.sum,
    required this.darts,
    required this.lastThree,
    required this.active,
  });

  double get avg => darts == 0 ? 0.0 : (sum / darts) * 3.0;
}

// optionales copyWith als Extension (wird vom FakeClient genutzt)
extension PlayerStatsCopy on PlayerStats {
  PlayerStats copyWith({
    int? score,
    int? sum,
    int? darts,
    List<String>? lastThree,
    bool? active,
  }) {
    return PlayerStats(
      score: score ?? this.score,
      sum: sum ?? this.sum,
      darts: darts ?? this.darts,
      lastThree: lastThree ?? this.lastThree,
      active: active ?? this.active,
    );
  }
}
