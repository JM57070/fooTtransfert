import 'dart:convert';
import 'dart:math' as math;

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/match.dart';

class MatchPredictionService {
  MatchPredictionService(this._client);

  static const _teamMatchLimit = 20;
  static const _headToHeadLimit = 10;
  static const _competitionMatchLimit = 40;
  final SupabaseClient _client;

  Future<MatchForecast> predict(Match match) async {
    final homeTeamId = match.homeTeamId;
    final awayTeamId = match.awayTeamId;
    final kickoff = match.kickoffAt;

    if (homeTeamId == null || awayTeamId == null || kickoff == null) {
      return MatchPredictionModel.calculate(
        homeName: match.home,
        awayName: match.away,
        competition: match.league,
        homeSampleCount: 0,
        awaySampleCount: 0,
        h2hSampleCount: 0,
        usedCompetitionFallback: true,
        dataNote:
            'Identifiants ou date du match manquants : estimation neutre.',
      );
    }

    final cutoff = kickoff.toUtc().toIso8601String();
    final histories = await Future.wait([
      _loadTeamHistory(homeTeamId, cutoff),
      _loadTeamHistory(awayTeamId, cutoff),
      _loadHeadToHead(homeTeamId, awayTeamId, cutoff),
      _loadCompetitionHistory(match.competitionId, cutoff),
    ]);

    final homeHistory = histories[0];
    final awayHistory = histories[1];
    final headToHeadRows = histories[2];
    final competitionRows = histories[3];
    final eventMinutes = await _loadPlayerEventMinutes([
      ...homeHistory,
      ...awayHistory,
    ], match.competitionId);
    final homeSamples = _teamSamples(homeHistory, homeTeamId);
    final awaySamples = _teamSamples(awayHistory, awayTeamId);
    final headToHead = _headToHeadAverages(
      headToHeadRows,
      homeTeamId,
      awayTeamId,
    );
    final competitionAverage = _competitionAverages(competitionRows);
    final homeAttack = _weightedAverage(
      homeSamples,
      (sample) => sample.expectedGoals ?? sample.goalsFor,
      targetCompetition: match.league,
      targetHome: true,
    );
    final awayDefense = _weightedAverage(
      awaySamples,
      (sample) => sample.goalsAgainst,
      targetCompetition: match.league,
      targetHome: false,
    );
    final homeDefense = _weightedAverage(
      homeSamples,
      (sample) => sample.goalsAgainst,
      targetCompetition: match.league,
      targetHome: true,
    );
    final awayAttack = _weightedAverage(
      awaySamples,
      (sample) => sample.expectedGoals ?? sample.goalsFor,
      targetCompetition: match.league,
      targetHome: false,
    );
    final homeForm = _weightedAverage(
      homeSamples,
      (sample) => sample.points,
      targetCompetition: match.league,
      targetHome: true,
    );
    final awayForm = _weightedAverage(
      awaySamples,
      (sample) => sample.points,
      targetCompetition: match.league,
      targetHome: false,
    );
    final homeShots = _weightedAverage(
      homeSamples,
      (sample) => sample.shots,
      targetCompetition: match.league,
      targetHome: true,
    );
    final awayShots = _weightedAverage(
      awaySamples,
      (sample) => sample.shots,
      targetCompetition: match.league,
      targetHome: false,
    );
    var players = <PlayerForecast>[];
    String? playerDataError;
    try {
      final playerForecasts = await Future.wait([
        _loadPlayerForecasts(
          homeTeamId,
          match.home,
          homeHistory,
          match.league,
          eventMinutes,
        ),
        _loadPlayerForecasts(
          awayTeamId,
          match.away,
          awayHistory,
          match.league,
          eventMinutes,
        ),
      ]);
      players = playerForecasts.expand((items) => items).toList();
    } on PostgrestException catch (error) {
      playerDataError = error.message;
    }
    players.sort(
      (a, b) => b.scoringProbability.compareTo(a.scoringProbability),
    );

    final missingInputs = <String>[
      if (homeSamples.isEmpty) match.home,
      if (awaySamples.isEmpty) match.away,
      if (competitionRows.isEmpty) 'moyenne de compétition',
    ];
    final dataNote = missingInputs.isEmpty
        ? 'Forme récente : ${homeSamples.length} matchs ${match.home}, '
              '${awaySamples.length} ${match.away} · '
              'H2H : ${headToHead.sampleCount} matchs.'
        : 'Données insuffisantes pour ${missingInputs.join(', ')} ; '
              'les moyennes de compétition/prior neutres compensent les statistiques manquantes.';

    return MatchPredictionModel.calculate(
      homeName: match.home,
      awayName: match.away,
      competition: match.league,
      homeAttack: homeAttack,
      awayDefense: awayDefense,
      homeDefense: homeDefense,
      awayAttack: awayAttack,
      competitionHomeGoals: competitionAverage.$1,
      competitionAwayGoals: competitionAverage.$2,
      homeFormPoints: homeForm,
      awayFormPoints: awayForm,
      headToHeadHomeGoals: headToHead.homeGoals,
      headToHeadAwayGoals: headToHead.awayGoals,
      homeSampleCount: homeSamples.length,
      awaySampleCount: awaySamples.length,
      h2hSampleCount: headToHead.sampleCount,
      homeExpectedShots: homeShots,
      awayExpectedShots: awayShots,
      players: players,
      playerDataError: playerDataError,
      usedCompetitionFallback: competitionRows.isEmpty,
      dataNote: dataNote,
    );
  }

  Future<List<Map<String, dynamic>>> _loadTeamHistory(
    String teamId,
    String cutoff,
  ) async {
    final rows = await _client
        .from('matches')
        .select(
          'id,kickoff_at,competition_id,competition:competitions(name),'
          'home_team_id,away_team_id,home_score,away_score,'
          'team_stats:team_match_stats(team_id,goals,goals_conceded,xg,shots)',
        )
        .or('home_team_id.eq.$teamId,away_team_id.eq.$teamId')
        .eq('status', 'finished')
        .lt('kickoff_at', cutoff)
        .order('kickoff_at', ascending: false)
        .limit(_teamMatchLimit);
    return _asMapList(rows);
  }

  Future<List<Map<String, dynamic>>> _loadHeadToHead(
    String homeTeamId,
    String awayTeamId,
    String cutoff,
  ) async {
    final rows = await _client
        .from('matches')
        .select('kickoff_at,home_team_id,away_team_id,home_score,away_score')
        .or(
          'and(home_team_id.eq.$homeTeamId,away_team_id.eq.$awayTeamId),'
          'and(home_team_id.eq.$awayTeamId,away_team_id.eq.$homeTeamId)',
        )
        .eq('status', 'finished')
        .lt('kickoff_at', cutoff)
        .order('kickoff_at', ascending: false)
        .limit(_headToHeadLimit);
    return _asMapList(rows);
  }

  Future<List<Map<String, dynamic>>> _loadCompetitionHistory(
    String? competitionId,
    String cutoff,
  ) async {
    if (competitionId == null) return [];
    final rows = await _client
        .from('matches')
        .select('home_score,away_score')
        .eq('competition_id', competitionId)
        .eq('status', 'finished')
        .lt('kickoff_at', cutoff)
        .order('kickoff_at', ascending: false)
        .limit(_competitionMatchLimit);
    return _asMapList(rows);
  }

  Future<Map<String, _PlayerEventMinutes>> _loadPlayerEventMinutes(
    List<Map<String, dynamic>> history,
    String? targetCompetitionId,
  ) async {
    final matchIds = history
        .map((row) => row['id'])
        .whereType<String>()
        .toSet()
        .toList();
    if (matchIds.isEmpty) return {};
    final competitionByMatch = {
      for (final row in history)
        if (row['id'] is String)
          row['id'] as String: row['competition_id'] as String?,
    };

    final rows = <dynamic>[];
    var offset = 0;
    try {
      while (true) {
        final page = await _client
            .from('match_events')
            .select(
              'match_id,player_id,assisting_player_id,event_time,event_type',
            )
            .inFilter('match_id', matchIds)
            .range(offset, offset + 499);
        rows.addAll(page);
        if (page.length < 500) break;
        offset += 500;
      }
    } on PostgrestException catch (error) {
      final code = _postgrestErrorCode(error);
      if (code != '42P01' && code != 'PGRST205') {
        rethrow;
      }
      return {};
    }

    final times = <String, _PlayerEventMinutes>{};
    for (final value in rows) {
      final row = Map<String, dynamic>.from(value);
      if (targetCompetitionId != null &&
          competitionByMatch[row['match_id']] != targetCompetitionId) {
        continue;
      }
      final eventType = (row['event_type'] as String? ?? '').toLowerCase();
      if (!eventType.contains('goal') && !eventType.contains('score')) continue;
      final minute = _parseEventMinute(row['event_time'] as String?);
      if (minute == null) continue;

      final scorerId = row['player_id'] as String?;
      if (scorerId != null) {
        times
            .putIfAbsent(scorerId, _PlayerEventMinutes.new)
            .goalMinutes
            .add(minute);
      }
      final assisterId = row['assisting_player_id'] as String?;
      if (assisterId != null) {
        times
            .putIfAbsent(assisterId, _PlayerEventMinutes.new)
            .assistMinutes
            .add(minute);
      }
    }
    return times;
  }

  List<_TeamMatchSample> _teamSamples(
    List<Map<String, dynamic>> rows,
    String teamId,
  ) {
    final samples = <_TeamMatchSample>[];
    for (final row in rows) {
      final isHome = row['home_team_id'] == teamId;
      final teamStats = _asMapList(
        row['team_stats'],
      ).where((stats) => stats['team_id'] == teamId);
      final stats = teamStats.isEmpty
          ? const <String, dynamic>{}
          : teamStats.first;
      final homeGoals = _number(row['home_score']);
      final awayGoals = _number(row['away_score']);
      final goalsFor =
          _number(stats['goals']) ?? (isHome ? homeGoals : awayGoals);
      final goalsAgainst =
          _number(stats['goals_conceded']) ?? (isHome ? awayGoals : homeGoals);
      if (goalsFor == null || goalsAgainst == null) continue;

      final competition = _asMap(row['competition']);
      samples.add(
        _TeamMatchSample(
          goalsFor: goalsFor,
          goalsAgainst: goalsAgainst,
          expectedGoals: _number(stats['xg']),
          shots: _number(stats['shots']),
          isHome: isHome,
          points: goalsFor > goalsAgainst
              ? 3
              : goalsFor == goalsAgainst
              ? 1
              : 0,
          competition: competition?['name'] as String? ?? '',
        ),
      );
    }
    return samples;
  }

  (double?, double?) _competitionAverages(List<Map<String, dynamic>> rows) {
    final home = <double>[];
    final away = <double>[];
    for (final row in rows) {
      final homeGoals = _number(row['home_score']);
      final awayGoals = _number(row['away_score']);
      if (homeGoals != null && awayGoals != null) {
        home.add(homeGoals);
        away.add(awayGoals);
      }
    }
    if (home.isEmpty) return (null, null);
    return (
      home.reduce((a, b) => a + b) / home.length,
      away.reduce((a, b) => a + b) / away.length,
    );
  }

  ({double? homeGoals, double? awayGoals, int sampleCount}) _headToHeadAverages(
    List<Map<String, dynamic>> rows,
    String homeTeamId,
    String awayTeamId,
  ) {
    final homeGoals = <double>[];
    final awayGoals = <double>[];
    for (final row in rows) {
      final scoredHome = _number(row['home_score']);
      final scoredAway = _number(row['away_score']);
      if (scoredHome == null || scoredAway == null) continue;
      if (row['home_team_id'] == homeTeamId) {
        homeGoals.add(scoredHome);
        awayGoals.add(scoredAway);
      } else {
        homeGoals.add(scoredAway);
        awayGoals.add(scoredHome);
      }
    }
    if (homeGoals.isEmpty) {
      return (homeGoals: null, awayGoals: null, sampleCount: 0);
    }
    return (
      homeGoals: homeGoals.reduce((a, b) => a + b) / homeGoals.length,
      awayGoals: awayGoals.reduce((a, b) => a + b) / awayGoals.length,
      sampleCount: homeGoals.length,
    );
  }

  Future<List<PlayerForecast>> _loadPlayerForecasts(
    String teamId,
    String teamName,
    List<Map<String, dynamic>> history,
    String targetCompetition,
    Map<String, _PlayerEventMinutes> eventMinutes,
  ) async {
    final matchIds = history
        .map((row) => row['id'])
        .whereType<String>()
        .toList();
    if (matchIds.isEmpty) return [];

    final rows = await _client
        .from('player_match_stats')
        .select(
          'player_id,team_id,minutes_played,goals,assists,raw_stats,'
          'player:players(full_name,position),'
          'match:matches!inner(kickoff_at,competition:competitions(name))',
        )
        .eq('team_id', teamId)
        .inFilter('match_id', matchIds);
    final aggregates = <String, _PlayerAggregate>{};
    for (final rowValue in rows) {
      final row = Map<String, dynamic>.from(rowValue);
      final playerId = row['player_id'] as String?;
      final player = _asMap(row['player']);
      final name = player?['full_name'] as String?;
      final minutes = _number(row['minutes_played']) ?? 0;
      if (playerId == null || name == null || name.isEmpty || minutes <= 0) {
        continue;
      }
      final match = _asMap(row['match']);
      final kickoff = DateTime.tryParse(match?['kickoff_at'] as String? ?? '');
      final competition =
          _asMap(match?['competition'])?['name'] as String? ?? '';
      final recency = kickoff == null
          ? 0.5
          : math
                .pow(
                  0.5,
                  math.max(
                        0,
                        DateTime.now().difference(kickoff.toLocal()).inDays,
                      ) /
                      180,
                )
                .toDouble();
      final weight =
          recency * _competitionWeight(competition, targetCompetition);
      final rawStats = _asMap(row['raw_stats']) ?? const <String, dynamic>{};
      final xg = _firstNumber(rawStats, const [
        'expectedGoals',
        'expected_goals',
        'expected goals',
        'xG',
        'xg',
      ]);
      final xa = _firstNumber(rawStats, const [
        'expectedAssists',
        'expected_assists',
        'expected assists',
        'xA',
        'xa',
      ]);
      final shots = _firstNumber(rawStats, const [
        'totalShots',
        'total_shots',
        'shotsTotal',
        'shots',
      ]);
      final aggregate = aggregates.putIfAbsent(
        playerId,
        () => _PlayerAggregate(name: name, team: teamName),
      );
      aggregate.appearances++;
      aggregate.weightedMinutes += minutes * weight;
      aggregate.weight += weight;
      aggregate.minutesForXg += minutes * weight;
      aggregate.minutesForXa += minutes * weight;
      aggregate.goals += (_number(row['goals']) ?? 0) * weight;
      aggregate.assists += (_number(row['assists']) ?? 0) * weight;
      if (xg != null && xg >= 0) {
        aggregate.xg += xg * weight;
        aggregate.xgMinutes += minutes * weight;
        aggregate.xgSamples++;
      }
      if (xa != null && xa >= 0) {
        aggregate.xa += xa * weight;
        aggregate.xaMinutes += minutes * weight;
        aggregate.xaSamples++;
      }
      if (shots != null && shots >= 0) {
        aggregate.shots += shots * weight;
        aggregate.shotSamples++;
      }
    }

    return aggregates.entries
        .where((entry) => entry.value.appearances >= 2)
        .map((entry) {
          final aggregate = entry.value;
          final observedMinutes =
              eventMinutes[entry.key] ?? const _PlayerEventMinutes.empty();
          final projectedMinutes =
              (aggregate.weightedMinutes / math.max(aggregate.weight, 0.0001))
                  .clamp(10, 90)
                  .toDouble();
          final goalsPerMinute = aggregate.xgSamples > 0
              ? aggregate.xg / aggregate.xgMinutes
              : aggregate.goals / aggregate.minutesForXg;
          final assistsPerMinute = aggregate.xaSamples > 0
              ? aggregate.xa / aggregate.xaMinutes
              : aggregate.assists / aggregate.minutesForXa;
          final expectedGoals = goalsPerMinute * projectedMinutes;
          final expectedAssists = assistsPerMinute * projectedMinutes;
          final expectedShots = aggregate.shotSamples == 0
              ? null
              : aggregate.shots / aggregate.weight * (projectedMinutes / 90);
          final basis = aggregate.xgSamples > 0 || aggregate.xaSamples > 0
              ? 'xG/xA et temps de jeu observés'
              : 'buts et passes décisives observés';
          return PlayerForecast(
            name: aggregate.name,
            team: aggregate.team,
            scoringProbability: _probabilityAtLeastOne(expectedGoals) * 100,
            assistProbability: _probabilityAtLeastOne(expectedAssists) * 100,
            decisiveIndex: expectedGoals + expectedAssists,
            expectedShots: expectedShots,
            basis: basis,
            estimatedGoalMinute: observedMinutes.goalMinutes.isEmpty
                ? _estimatedContributionMinute(expectedGoals, projectedMinutes)
                : _averageMinute(observedMinutes.goalMinutes),
            goalMinuteIsObserved: observedMinutes.goalMinutes.isNotEmpty,
            estimatedAssistMinute: observedMinutes.assistMinutes.isEmpty
                ? _estimatedContributionMinute(
                    expectedAssists,
                    projectedMinutes,
                  )
                : _averageMinute(observedMinutes.assistMinutes),
            assistMinuteIsObserved: observedMinutes.assistMinutes.isNotEmpty,
          );
        })
        .toList();
  }

  double? _weightedAverage(
    List<_TeamMatchSample> samples,
    double? Function(_TeamMatchSample) select, {
    required String targetCompetition,
    required bool targetHome,
  }) {
    var weightedTotal = 0.0;
    var totalWeight = 0.0;
    for (var index = 0; index < samples.length; index++) {
      final sample = samples[index];
      final value = select(sample);
      if (value == null || !value.isFinite || value < 0) continue;
      final recencyWeight = math.pow(0.94, index).toDouble();
      final venueWeight = sample.isHome == targetHome ? 1.15 : 1.0;
      final weight =
          recencyWeight *
          venueWeight *
          _competitionWeight(sample.competition, targetCompetition);
      weightedTotal += value * weight;
      totalWeight += weight;
    }
    return totalWeight == 0 ? null : weightedTotal / totalWeight;
  }

  static double _competitionWeight(String source, String target) {
    final normalizedSource = source.trim().toLowerCase();
    final normalizedTarget = target.trim().toLowerCase();
    if (normalizedSource.isEmpty || normalizedTarget.isEmpty) return 1;
    if (normalizedSource == normalizedTarget) return 1.35;
    return _competitionKind(source) == _competitionKind(target) ? 1.12 : 0.82;
  }

  static String _competitionKind(String value) {
    final normalized = value.toLowerCase();
    if (normalized.contains('champions') ||
        normalized.contains('europa') ||
        normalized.contains('conference league') ||
        normalized.contains('nations league') ||
        normalized.contains('european championship') ||
        normalized.contains('world cup')) {
      return 'international';
    }
    if (normalized.contains('cup') ||
        normalized.contains('coupe') ||
        normalized.contains('copa') ||
        normalized.contains('pokal')) {
      return 'cup';
    }
    if (normalized.contains('league') ||
        normalized.contains('ligue') ||
        normalized.contains('division') ||
        normalized.contains('serie')) {
      return 'league';
    }
    return 'other';
  }

  static List<Map<String, dynamic>> _asMapList(dynamic value) {
    if (value is! Iterable) return [];
    return value
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  static Map<String, dynamic>? _asMap(dynamic value) {
    return value is Map ? Map<String, dynamic>.from(value) : null;
  }

  static double? _number(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  static double? _firstNumber(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final value = _number(map[key]);
      if (value != null) return value;
    }
    return null;
  }
}

class MatchPredictionModel {
  static MatchForecast calculate({
    required String homeName,
    required String awayName,
    required String competition,
    double? homeAttack,
    double? awayDefense,
    double? homeDefense,
    double? awayAttack,
    double? competitionHomeGoals,
    double? competitionAwayGoals,
    double? homeFormPoints,
    double? awayFormPoints,
    double? headToHeadHomeGoals,
    double? headToHeadAwayGoals,
    required int homeSampleCount,
    required int awaySampleCount,
    required int h2hSampleCount,
    double? homeExpectedShots,
    double? awayExpectedShots,
    List<PlayerForecast> players = const [],
    String? playerDataError,
    bool usedCompetitionFallback = false,
    String dataNote = '',
  }) {
    const defaultHomeGoals = 1.45;
    const defaultAwayGoals = 1.15;
    final baselineHome = _validRate(competitionHomeGoals) ?? defaultHomeGoals;
    final baselineAway = _validRate(competitionAwayGoals) ?? defaultAwayGoals;
    var expectedHomeGoals = _weightedBlend([
      (homeAttack, 0.45),
      (awayDefense, 0.35),
      (baselineHome, 0.20),
    ]);
    var expectedAwayGoals = _weightedBlend([
      (awayAttack, 0.45),
      (homeDefense, 0.35),
      (baselineAway, 0.20),
    ]);

    if (h2hSampleCount > 0) {
      final h2hWeight = h2hSampleCount >= 4 ? 0.14 : 0.07;
      if (headToHeadHomeGoals != null) {
        expectedHomeGoals =
            expectedHomeGoals * (1 - h2hWeight) +
            headToHeadHomeGoals * h2hWeight;
      }
      if (headToHeadAwayGoals != null) {
        expectedAwayGoals =
            expectedAwayGoals * (1 - h2hWeight) +
            headToHeadAwayGoals * h2hWeight;
      }
    }

    if (homeFormPoints != null && awayFormPoints != null) {
      final formAdjustment = ((homeFormPoints - awayFormPoints) * 0.025).clamp(
        -0.09,
        0.09,
      );
      expectedHomeGoals *= 1 + formAdjustment;
      expectedAwayGoals *= 1 - formAdjustment;
    }
    expectedHomeGoals = expectedHomeGoals.clamp(0.15, 4.5).toDouble();
    expectedAwayGoals = expectedAwayGoals.clamp(0.15, 4.5).toDouble();

    final scoreProbabilities = <ExactScoreProbability>[];
    final homeGoalDistribution = _poissonDistribution(expectedHomeGoals, 9);
    final awayGoalDistribution = _poissonDistribution(expectedAwayGoals, 9);
    var homeWin = 0.0;
    var draw = 0.0;
    var awayWin = 0.0;
    var bothScore = 0.0;
    var overTwoAndHalf = 0.0;
    for (
      var homeGoals = 0;
      homeGoals < homeGoalDistribution.length;
      homeGoals++
    ) {
      for (
        var awayGoals = 0;
        awayGoals < awayGoalDistribution.length;
        awayGoals++
      ) {
        final probability =
            homeGoalDistribution[homeGoals] * awayGoalDistribution[awayGoals];
        scoreProbabilities.add(
          ExactScoreProbability(
            homeGoals: homeGoals,
            awayGoals: awayGoals,
            probability: probability * 100,
          ),
        );
        if (homeGoals > awayGoals) homeWin += probability;
        if (homeGoals == awayGoals) draw += probability;
        if (homeGoals < awayGoals) awayWin += probability;
        if (homeGoals > 0 && awayGoals > 0) bothScore += probability;
        if (homeGoals + awayGoals >= 3) overTwoAndHalf += probability;
      }
    }
    scoreProbabilities.sort((a, b) => b.probability.compareTo(a.probability));
    final topPlayers =
        players.where((player) => player.scoringProbability > 0).toList()..sort(
          (a, b) => b.scoringProbability.compareTo(a.scoringProbability),
        );
    final assistRanked =
        players.where((player) => player.assistProbability > 0).toList()
          ..sort((a, b) => b.assistProbability.compareTo(a.assistProbability));
    final decisiveRanked =
        players.where((player) => player.decisiveIndex > 0).toList()
          ..sort((a, b) => b.decisiveIndex.compareTo(a.decisiveIndex));
    final totalSampleCount = homeSampleCount + awaySampleCount;

    return MatchForecast(
      homeName: homeName,
      awayName: awayName,
      competition: competition,
      expectedHomeGoals: expectedHomeGoals,
      expectedAwayGoals: expectedAwayGoals,
      homeWinProbability: homeWin * 100,
      drawProbability: draw * 100,
      awayWinProbability: awayWin * 100,
      bothTeamsToScoreProbability: bothScore * 100,
      noBothTeamsToScoreProbability: 100 - bothScore * 100,
      overTwoAndHalfProbability: overTwoAndHalf * 100,
      underTwoAndHalfProbability: 100 - overTwoAndHalf * 100,
      exactScores: scoreProbabilities.take(7).toList(),
      homeExpectedShots: homeExpectedShots ?? expectedHomeGoals * 10,
      homeShotsAreDerived: homeExpectedShots == null,
      awayExpectedShots: awayExpectedShots ?? expectedAwayGoals * 10,
      awayShotsAreDerived: awayExpectedShots == null,
      topScorers: topPlayers.take(3).toList(),
      topAssisters: assistRanked.take(3).toList(),
      topScorer: topPlayers.isEmpty ? null : topPlayers.first,
      topAssist: assistRanked.isEmpty ? null : assistRanked.first,
      mostDecisive: decisiveRanked.isEmpty ? null : decisiveRanked.first,
      playerDataError: playerDataError,
      homeSampleCount: homeSampleCount,
      awaySampleCount: awaySampleCount,
      h2hSampleCount: h2hSampleCount,
      isFallback:
          totalSampleCount == 0 ||
          homeSampleCount < 3 ||
          awaySampleCount < 3 ||
          usedCompetitionFallback ||
          homeAttack == null ||
          awayAttack == null ||
          homeDefense == null ||
          awayDefense == null,
      dataNote: dataNote,
    );
  }

  static double _weightedBlend(List<(double?, double)> values) {
    var sum = 0.0;
    var weights = 0.0;
    for (final (value, weight) in values) {
      final valid = _validRate(value);
      if (valid == null) continue;
      sum += valid * weight;
      weights += weight;
    }
    return weights == 0 ? 1.3 : sum / weights;
  }

  static double? _validRate(double? value) {
    if (value == null || !value.isFinite || value < 0) return null;
    return value.clamp(0, 5).toDouble();
  }

  static List<double> _poissonDistribution(double lambda, int maxGoals) {
    final probabilities = <double>[];
    var probability = math.exp(-lambda);
    probabilities.add(probability);
    for (var goals = 1; goals <= maxGoals; goals++) {
      probability *= lambda / goals;
      probabilities.add(probability);
    }
    final mass = probabilities.reduce((a, b) => a + b);
    return probabilities.map((value) => value / mass).toList();
  }
}

class MatchForecast {
  const MatchForecast({
    required this.homeName,
    required this.awayName,
    required this.competition,
    required this.expectedHomeGoals,
    required this.expectedAwayGoals,
    required this.homeWinProbability,
    required this.drawProbability,
    required this.awayWinProbability,
    required this.bothTeamsToScoreProbability,
    required this.noBothTeamsToScoreProbability,
    required this.overTwoAndHalfProbability,
    required this.underTwoAndHalfProbability,
    required this.exactScores,
    required this.homeExpectedShots,
    required this.homeShotsAreDerived,
    required this.awayExpectedShots,
    required this.awayShotsAreDerived,
    required this.topScorers,
    required this.topAssisters,
    required this.topScorer,
    required this.topAssist,
    required this.mostDecisive,
    required this.playerDataError,
    required this.homeSampleCount,
    required this.awaySampleCount,
    required this.h2hSampleCount,
    required this.isFallback,
    required this.dataNote,
  });

  final String homeName;
  final String awayName;
  final String competition;
  final double expectedHomeGoals;
  final double expectedAwayGoals;
  final double homeWinProbability;
  final double drawProbability;
  final double awayWinProbability;
  final double bothTeamsToScoreProbability;
  final double noBothTeamsToScoreProbability;
  final double overTwoAndHalfProbability;
  final double underTwoAndHalfProbability;
  final List<ExactScoreProbability> exactScores;
  final double? homeExpectedShots;
  final bool homeShotsAreDerived;
  final double? awayExpectedShots;
  final bool awayShotsAreDerived;
  final List<PlayerForecast> topScorers;
  final List<PlayerForecast> topAssisters;
  final PlayerForecast? topScorer;
  final PlayerForecast? topAssist;
  final PlayerForecast? mostDecisive;
  final String? playerDataError;
  final int homeSampleCount;
  final int awaySampleCount;
  final int h2hSampleCount;
  final bool isFallback;
  final String dataNote;
  double get expectedTotalGoals => expectedHomeGoals + expectedAwayGoals;
}

class ExactScoreProbability {
  const ExactScoreProbability({
    required this.homeGoals,
    required this.awayGoals,
    required this.probability,
  });

  final int homeGoals;
  final int awayGoals;
  final double probability;
}

class PlayerForecast {
  const PlayerForecast({
    required this.name,
    required this.team,
    required this.scoringProbability,
    required this.assistProbability,
    required this.decisiveIndex,
    required this.expectedShots,
    required this.basis,
    this.estimatedGoalMinute = 45,
    this.estimatedAssistMinute = 45,
    this.goalMinuteIsObserved = false,
    this.assistMinuteIsObserved = false,
  });

  final String name;
  final String team;
  final double scoringProbability;
  final double assistProbability;
  final double decisiveIndex;
  final double? expectedShots;
  final String basis;
  final int estimatedGoalMinute;
  final int estimatedAssistMinute;
  final bool goalMinuteIsObserved;
  final bool assistMinuteIsObserved;
}

class _PlayerEventMinutes {
  _PlayerEventMinutes() : goalMinutes = [], assistMinutes = [];

  const _PlayerEventMinutes.empty()
    : goalMinutes = const [],
      assistMinutes = const [];

  final List<int> goalMinutes;
  final List<int> assistMinutes;
}

class _TeamMatchSample {
  const _TeamMatchSample({
    required this.goalsFor,
    required this.goalsAgainst,
    required this.expectedGoals,
    required this.shots,
    required this.isHome,
    required this.points,
    required this.competition,
  });

  final double goalsFor;
  final double goalsAgainst;
  final double? expectedGoals;
  final double? shots;
  final bool isHome;
  final double points;
  final String competition;
}

class _PlayerAggregate {
  _PlayerAggregate({required this.name, required this.team});

  final String name;
  final String team;
  int appearances = 0;
  int xgSamples = 0;
  int xaSamples = 0;
  int shotSamples = 0;
  double weightedMinutes = 0;
  double xgMinutes = 0;
  double xaMinutes = 0;
  double minutesForXg = 0;
  double minutesForXa = 0;
  double weight = 0;
  double xg = 0;
  double xa = 0;
  double goals = 0;
  double assists = 0;
  double shots = 0;
}

double _probabilityAtLeastOne(double expectedCount) {
  if (!expectedCount.isFinite || expectedCount <= 0) return 0;
  return 1 - math.exp(-expectedCount);
}

String _postgrestErrorCode(PostgrestException error) {
  try {
    final response = jsonDecode(error.message);
    if (response is Map<String, dynamic> && response['code'] is String) {
      return response['code'] as String;
    }
  } on FormatException {
    return error.code ?? '';
  }
  return error.code ?? '';
}

int? _parseEventMinute(String? eventTime) {
  if (eventTime == null) return null;
  final match = RegExp(
    r'(\d{1,3})(?:\s*\+\s*(\d{1,2}))?',
  ).firstMatch(eventTime);
  if (match == null) return null;
  final base = int.tryParse(match.group(1) ?? '');
  if (base == null) return null;
  final added = int.tryParse(match.group(2) ?? '') ?? 0;
  final minute = base + added;
  return minute < 1 || minute > 130 ? null : minute;
}

int _averageMinute(List<int> minutes) {
  final average =
      minutes.reduce((sum, minute) => sum + minute) / minutes.length;
  return average.round().clamp(1, 130).toInt();
}

int _estimatedContributionMinute(double expectedCount, double playingMinutes) {
  final minutes = playingMinutes.clamp(1, 90).toDouble();
  if (!expectedCount.isFinite || expectedCount < 0.001) {
    return (minutes / 2).round().clamp(1, 90).toInt();
  }
  final expectedEvents = expectedCount.clamp(0.001, 5).toDouble();
  final minute =
      minutes / expectedEvents - minutes / (math.exp(expectedEvents) - 1);
  return minute.round().clamp(1, minutes.round()).toInt();
}
