class PlayerStats {
  final int score;
  final int sum;
  final int darts;
  final List<String> lastThree;
  final bool active;
  final double avg;

  const PlayerStats({
    required this.score,
    required this.sum,
    required this.darts,
    required this.lastThree,
    required this.active,
    this.avg = 0.0,
  });

  double get average => avg;

  PlayerStats copyWith({
    int? score,
    int? sum,
    int? darts,
    List<String>? lastThree,
    bool? active,
    double? avg,
  }) {
    return PlayerStats(
      score: score ?? this.score,
      sum: sum ?? this.sum,
      darts: darts ?? this.darts,
      lastThree: lastThree ?? this.lastThree,
      active: active ?? this.active,
      avg: avg ?? this.avg,
    );
  }
}
