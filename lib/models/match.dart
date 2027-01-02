class Match {
  const Match({
    required this.league,
    required this.time,
    required this.home,
    required this.away,
    required this.homeCode,
    required this.awayCode,
    required this.probability,
    this.homeLogoUrl,
    this.awayLogoUrl,
    this.id,
    this.externalId,
    this.competitionId,
    this.competitionSeason,
    this.kickoffAt,
    this.status = 'scheduled',
    this.homeScore,
    this.awayScore,
    this.homeTeamId,
    this.awayTeamId,
  });

  factory Match.fromSupabase(Map<String, dynamic> row) {
    final kickoffAt = DateTime.parse(row['kickoff_at'] as String).toLocal();
    final competition = row['competition'] as Map<String, dynamic>?;
    final homeTeam = row['home_team'] as Map<String, dynamic>?;
    final awayTeam = row['away_team'] as Map<String, dynamic>?;
    final homeName = homeTeam?['name'] as String? ?? 'Domicile';
    final awayName = awayTeam?['name'] as String? ?? 'Extérieur';
    final rawPredictions = row['predictions'] as List<dynamic>? ?? const [];

    return Match(
      id: row['id'] as String,
      competitionId: row['competition_id'] as String?,
      competitionSeason: competition?['season']?.toString(),
      kickoffAt: kickoffAt,
      league: competition?['name'] as String? ?? 'Compétition',
      time:
          '${kickoffAt.hour.toString().padLeft(2, '0')}:'
          '${kickoffAt.minute.toString().padLeft(2, '0')}',
      home: homeName,
      away: awayName,
      homeCode: teamCode(homeTeam?['short_name'] as String?, homeName),
      awayCode: teamCode(awayTeam?['short_name'] as String?, awayName),
      homeLogoUrl: homeTeam?['logo_url'] as String?,
      awayLogoUrl: awayTeam?['logo_url'] as String?,
      probability: _predictionSummary(rawPredictions),
      externalId: row['external_id'] as String?,
      status: row['status'] as String? ?? 'scheduled',
      homeScore: row['home_score'] as int?,
      awayScore: row['away_score'] as int?,
      homeTeamId: homeTeam?['id'] as String?,
      awayTeamId: awayTeam?['id'] as String?,
    );
  }

  static String teamCode(String? shortName, String name) {
    if (shortName?.trim().isNotEmpty == true) {
      return shortName!.trim().toUpperCase();
    }
    final words = name.trim().split(RegExp(r'\s+'));
    if (words.length > 1) {
      return words.take(3).map((word) => word[0]).join().toUpperCase();
    }
    return name.length <= 3
        ? name.toUpperCase()
        : name.substring(0, 3).toUpperCase();
  }

  static String _predictionSummary(List<dynamic> rows) {
    final oneXTwo = rows
        .whereType<Map<String, dynamic>>()
        .where((row) => row['market'] == '1X2')
        .toList();
    if (oneXTwo.isEmpty) return 'Aucune tendance publiée';

    oneXTwo.sort((a, b) {
      final aDate = DateTime.parse(a['computed_at'] as String);
      final bDate = DateTime.parse(b['computed_at'] as String);
      return bDate.compareTo(aDate);
    });
    final latest = oneXTwo.first;
    final latestAt = latest['computed_at'];
    final modelVersion = latest['model_version'];
    final latestRun = oneXTwo.where(
      (row) =>
          row['computed_at'] == latestAt &&
          row['model_version'] == modelVersion,
    );
    final confidenceByPick = <String, num>{};
    for (final row in latestRun) {
      final confidence = row['confidence'];
      if (confidence is num) {
        confidenceByPick[row['pick'] as String] = confidence;
      }
    }
    if (confidenceByPick.isEmpty) return 'Analyse disponible';

    String format(String pick) {
      final confidence = confidenceByPick[pick];
      return confidence == null ? '—' : '${confidence.round()}%';
    }

    return '1 ${format('HOME')}  ·  N ${format('DRAW')}  ·  2 ${format('AWAY')}';
  }

  final String? id;
  final String? externalId;
  final String? competitionId;
  final String? competitionSeason;
  final DateTime? kickoffAt;
  final String status;
  final int? homeScore;
  final int? awayScore;
  final String? homeTeamId;
  final String? awayTeamId;
  final String league;
  final String time;
  final String home;
  final String away;
  final String homeCode;
  final String awayCode;
  final String probability;
  final String? homeLogoUrl;
  final String? awayLogoUrl;
}

int compareMatches(Match left, Match right) {
  final leftRank = _competitionPriority(left.league);
  final rightRank = _competitionPriority(right.league);
  if (leftRank != rightRank) return leftRank.compareTo(rightRank);
  final leagueOrder = left.league.compareTo(right.league);
  if (leagueOrder != 0) return leagueOrder;
  return (left.kickoffAt ?? DateTime(9999)).compareTo(
    right.kickoffAt ?? DateTime(9999),
  );
}

int _competitionPriority(String name) {
  final normalized = name.toLowerCase();
  if (normalized.contains('champions league')) return 0;
  if (normalized.contains('premier league')) return 1;
  if (normalized.contains('la liga') ||
      normalized.contains('primera division')) {
    return 2;
  }
  if (normalized.contains('serie a')) return 3;
  if (normalized.contains('bundesliga')) return 4;
  if (normalized.contains('ligue 1')) return 5;
  if (normalized.contains('europa league')) return 6;
  if (normalized.contains('conference league')) return 7;
  if (normalized.contains('nations league') ||
      normalized.contains('european championship')) {
    return 8;
  }
  if (normalized.contains('ligue 2') ||
      normalized.contains('championship') ||
      normalized.contains('segunda division')) {
    return 9;
  }
  return 100;
}
