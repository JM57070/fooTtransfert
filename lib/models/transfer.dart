class Transfer {
  const Transfer({
    required this.player,
    required this.initials,
    required this.position,
    required this.date,
    required this.from,
    required this.to,
    required this.fee,
    required this.status,
    required this.impactLabel,
    required this.impactScore,
    required this.impactValue,
    required this.analysis,
  });

  final String player;
  final String initials;
  final String position;
  final String date;
  final String from;
  final String to;
  final String fee;
  final String status;
  final String impactLabel;
  final String impactScore;
  final double impactValue;
  final String analysis;
}
