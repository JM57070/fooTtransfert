import 'dart:convert';
import 'dart:math' as math;

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/match.dart';

class MatchPredictionService {
  MatchPredictionService(this._client);

  static const _historyPageSize = 250;
  static const _matchIdBatchSize = 100;
  final SupabaseClient _client;

  Future<MatchSeasonPlayerLeaders> loadCurrentSeasonPlayerLeaders(
    Match match,
  ) async {
    final kickoff = match.kickoffAt;
    final homeTeamId = match.homeTeamId;
    final awayTeamId = match.awayTeamId;
    if (kickoff == null || homeTeamId == null || awayTeamId == null) {
      return MatchSeasonPlayerLeaders.empty(match.competitionSeason ?? '');
    }

    final seasonStartYear = _seasonStartYear(match.competitionSeason, kickoff);
    final seasonStart = DateTime.utc(seasonStartYear, 7);
    final nextSeasonStart = DateTime.utc(seasonStartYear + 1, 7);
    final seasonLabel = match.competitionSeason?.trim().isNotEmpty == true
        ? match.competitionSeason!.trim()
        : '$seasonStartYear/${(seasonStartYear + 1).toString().substring(2)}';
    final teams = await Future.wait([
      _loadSeasonPlayerLeaders(
        homeTeamId,
        match.competitionId,
        seasonStart,
        nextSeasonStart,
      ),
      _loadSeasonPlayerLeaders(
        awayTeamId,
        match.competitionId,
        seasonStart,
        nextSeasonStart,
      ),
    ]);
    return MatchSeasonPlayerLeaders(
      season: seasonLabel,
      home: teams[0],
      away: teams[1],
    );
  }

  Future<TeamSeasonPlayerLeaders> _loadSeasonPlayerLeaders(
    String teamId,
    String? competitionId,
    DateTime seasonStart,
    DateTime nextSeasonStart,
  ) async {
    var query = _client
        .from('player_match_stats')
        .select(
          'match_id,player_id,goals,assists,minutes_played,'
          'player:players(full_name),'
          'match:matches!inner(kickoff_at,competition_id,status)',
        )
        .eq('team_id', teamId)
        .eq('match.status', 'finished')
        .gte('match.kickoff_at', seasonStart.toIso8601String())
        .lt('match.kickoff_at', nextSeasonStart.toIso8601String());
    if (competitionId != null) {
      query = query.eq('match.competition_id', competitionId);
    }
    final rows = await query;
    final aggregates = <String, _SeasonPlayerAggregate>{};
    final matchIds = <String>{};
    for (final value in rows) {
      final row = Map<String, dynamic>.from(value);
      final playerId = row['player_id'] as String?;
      final name = _asMap(row['player'])?['full_name'] as String?;
      final matchId = row['match_id'] as String?;
      final minutes = _number(row['minutes_played']) ?? 0;
      if (playerId == null ||
          name == null ||
          name.isEmpty ||
          matchId == null ||
          minutes <= 0) {
        continue;
      }
      matchIds.add(matchId);
      final aggregate = aggregates.putIfAbsent(
        playerId,
        () => _SeasonPlayerAggregate(name: name),
      );
      aggregate.appearances++;
      aggregate.goals += _number(row['goals'])?.round() ?? 0;
      aggregate.assists += _number(row['assists'])?.round() ?? 0;
    }

    final scorers =
        aggregates.values.where((player) => player.goals > 0).toList()..sort((
          a,
          b,
        ) {
          final goalsOrder = b.goals.compareTo(a.goals);
          return goalsOrder != 0 ? goalsOrder : b.assists.compareTo(a.assists);
        });
    final assisters =
        aggregates.values.where((player) => player.assists > 0).toList()..sort((
          a,
          b,
        ) {
          final assistsOrder = b.assists.compareTo(a.assists);
          return assistsOrder != 0 ? assistsOrder : b.goals.compareTo(a.goals);
        });
    return TeamSeasonPlayerLeaders(
      matchCount: matchIds.length,
      scorers: scorers
          .take(3)
          .map(
            (player) => SeasonPlayerLeader(
              name: player.name,
              goals: player.goals,
              assists: player.assists,
              appearances: player.appearances,
            ),
          )
          .toList(),
      assisters: assisters
          .take(3)
          .map(
            (player) => SeasonPlayerLeader(
              name: player.name,
              goals: player.goals,
              assists: player.assists,
              appearances: player.appearances,
            ),
          )
          .toList(),
    );
  }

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
    final playerContext = await Future.wait([
      _loadPlayerEventMinutes([
        ...homeHistory,
        ...awayHistory,
      ], match.competitionId),
      _loadHeadToHeadPlayerRates(headToHeadRows),
    ]);
    final eventMinutes = playerContext[0] as Map<String, _PlayerEventMinutes>;
    final headToHeadPlayerRates = playerContext[1] as Map<String, double>;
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
    final homeCorners = _weightedAverage(
      homeSamples,
      (sample) => sample.corners,
      targetCompetition: match.league,
      targetHome: true,
    );
    final awayCorners = _weightedAverage(
      awaySamples,
      (sample) => sample.corners,
      targetCompetition: match.league,
      targetHome: false,
    );
    final homeCards = _weightedAverage(
      homeSamples,
      (sample) => sample.totalCards,
      targetCompetition: match.league,
      targetHome: true,
    );
    final awayCards = _weightedAverage(
      awaySamples,
      (sample) => sample.totalCards,
      targetCompetition: match.league,
      targetHome: false,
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

    MatchForecast buildForecast({
      List<PlayerForecast> players = const [],
      String? playerDataError,
    }) {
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
        homeExpectedCorners: homeCorners,
        awayExpectedCorners: awayCorners,
        homeExpectedCards: homeCards,
        awayExpectedCards: awayCards,
        players: players,
        playerDataError: playerDataError,
        usedCompetitionFallback: competitionRows.isEmpty,
        dataNote: dataNote,
      );
    }

    final baseForecast = buildForecast();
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
          headToHeadPlayerRates,
          baseForecast.expectedHomeGoals,
        ),
        _loadPlayerForecasts(
          awayTeamId,
          match.away,
          awayHistory,
          match.league,
          eventMinutes,
          headToHeadPlayerRates,
          baseForecast.expectedAwayGoals,
        ),
      ]);
      players = playerForecasts.expand((items) => items).toList();
    } on PostgrestException catch (error) {
      playerDataError = error.message;
    }
    players.sort(
      (a, b) => b.scoringProbability.compareTo(a.scoringProbability),
    );
    return buildForecast(players: players, playerDataError: playerDataError);
  }

  Future<List<Map<String, dynamic>>> _loadTeamHistory(
    String teamId,
    String cutoff,
  ) async {
    final rows = <dynamic>[];
    var offset = 0;
    while (true) {
      final page = await _client
          .from('matches')
          .select(
            'id,kickoff_at,competition_id,competition:competitions(name),'
            'home_team_id,away_team_id,home_score,away_score,'
            'team_stats:team_match_stats(team_id,goals,goals_conceded,xg,shots,raw_stats)',
          )
          .or('home_team_id.eq.$teamId,away_team_id.eq.$teamId')
          .eq('status', 'finished')
          .lt('kickoff_at', cutoff)
          .order('kickoff_at', ascending: false)
          .range(offset, offset + _historyPageSize - 1);
      rows.addAll(page);
      if (page.length < _historyPageSize) break;
      offset += _historyPageSize;
    }
    return _asMapList(rows);
  }

  Future<List<Map<String, dynamic>>> _loadHeadToHead(
    String homeTeamId,
    String awayTeamId,
    String cutoff,
  ) async {
    final rows = <dynamic>[];
    var offset = 0;
    while (true) {
      final page = await _client
          .from('matches')
          .select(
            'id,kickoff_at,home_team_id,away_team_id,home_score,away_score',
          )
          .or(
            'and(home_team_id.eq.$homeTeamId,away_team_id.eq.$awayTeamId),'
            'and(home_team_id.eq.$awayTeamId,away_team_id.eq.$homeTeamId)',
          )
          .eq('status', 'finished')
          .lt('kickoff_at', cutoff)
          .order('kickoff_at', ascending: false)
          .range(offset, offset + _historyPageSize - 1);
      rows.addAll(page);
      if (page.length < _historyPageSize) break;
      offset += _historyPageSize;
    }
    return _asMapList(rows);
  }

  Future<List<Map<String, dynamic>>> _loadCompetitionHistory(
    String? competitionId,
    String cutoff,
  ) async {
    if (competitionId == null) return [];
    final rows = <dynamic>[];
    var offset = 0;
    while (true) {
      final page = await _client
          .from('matches')
          .select('home_score,away_score')
          .eq('competition_id', competitionId)
          .eq('status', 'finished')
          .lt('kickoff_at', cutoff)
          .order('kickoff_at', ascending: false)
          .range(offset, offset + _historyPageSize - 1);
      rows.addAll(page);
      if (page.length < _historyPageSize) break;
      offset += _historyPageSize;
    }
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
    try {
      for (var start = 0; start < matchIds.length; start += _matchIdBatchSize) {
        final batch = matchIds.skip(start).take(_matchIdBatchSize).toList();
        var offset = 0;
        while (true) {
          final page = await _client
              .from('match_events')
              .select(
                'match_id,player_id,assisting_player_id,event_time,event_type',
              )
              .inFilter('match_id', batch)
              .range(offset, offset + 499);
          rows.addAll(page);
          if (page.length < 500) break;
          offset += 500;
        }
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

  Future<Map<String, double>> _loadHeadToHeadPlayerRates(
    List<Map<String, dynamic>> history,
  ) async {
    final matchIds = history
        .map((row) => row['id'])
        .whereType<String>()
        .toSet()
        .toList();
    if (matchIds.isEmpty) return {};
    final rows = <dynamic>[];
    try {
      for (var start = 0; start < matchIds.length; start += _matchIdBatchSize) {
        final batch = matchIds.skip(start).take(_matchIdBatchSize).toList();
        var offset = 0;
        while (true) {
          final page = await _client
              .from('player_match_stats')
              .select('player_id,goals,minutes_played')
              .inFilter('match_id', batch)
              .range(offset, offset + 499);
          rows.addAll(page);
          if (page.length < 500) break;
          offset += 500;
        }
      }
    } on PostgrestException catch (error) {
      final code = _postgrestErrorCode(error);
      if (code != '42P01' && code != 'PGRST205') rethrow;
      return {};
    }

    final totals = <String, (double goals, double minutes)>{};
    for (final value in rows) {
      final row = Map<String, dynamic>.from(value);
      final playerId = row['player_id'] as String?;
      final minutes = _number(row['minutes_played']) ?? 0;
      if (playerId == null || minutes <= 0) continue;
      final previous = totals[playerId] ?? (0.0, 0.0);
      totals[playerId] = (
        previous.$1 + (_number(row['goals']) ?? 0),
        previous.$2 + minutes,
      );
    }
    return {
      for (final entry in totals.entries)
        if (entry.value.$2 > 0)
          entry.key: (entry.value.$1 / entry.value.$2 * 90)
              .clamp(0, 5)
              .toDouble(),
    };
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
      final rawStats = _asMap(stats['raw_stats']) ?? const <String, dynamic>{};
      final yellowCards = _firstNumber(rawStats, const [
        'yellow cards',
        'yellowCards',
        'yellow_cards',
      ]);
      final redCards = _firstNumber(rawStats, const [
        'red cards',
        'redCards',
        'red_cards',
      ]);
      final totalCards =
          _firstNumber(rawStats, const [
            'total cards',
            'totalCards',
            'cards',
          ]) ??
          (yellowCards != null && redCards != null
              ? yellowCards + redCards
              : null);
      samples.add(
        _TeamMatchSample(
          goalsFor: goalsFor,
          goalsAgainst: goalsAgainst,
          expectedGoals: _number(stats['xg']),
          shots: _number(stats['shots']),
          corners: _firstNumber(rawStats, const [
            'corner kicks',
            'cornerKicks',
            'corners',
          ]),
          totalCards: totalCards,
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
    Map<String, double> headToHeadPlayerRates,
    double expectedTeamGoals,
  ) async {
    final matchIds = history
        .map((row) => row['id'])
        .whereType<String>()
        .toList();
    if (matchIds.isEmpty) return [];

    final rows = <dynamic>[];
    for (var start = 0; start < matchIds.length; start += _matchIdBatchSize) {
      final batch = matchIds.skip(start).take(_matchIdBatchSize).toList();
      var offset = 0;
      while (true) {
        final page = await _client
            .from('player_match_stats')
            .select(
              'player_id,team_id,minutes_played,goals,assists,raw_stats,'
              'player:players(full_name,position),'
              'match:matches!inner(kickoff_at,competition:competitions(name))',
            )
            .eq('team_id', teamId)
            .inFilter('match_id', batch)
            .range(offset, offset + 499);
        rows.addAll(page);
        if (page.length < 500) break;
        offset += 500;
      }
    }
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
      final shotsOnTarget = _firstNumber(rawStats, const [
        'shotsOnTarget',
        'shots_on_target',
        'shots on target',
      ]);
      final keyPasses = _firstNumber(rawStats, const [
        'keyPasses',
        'key_passes',
        'key passes',
      ]);
      final aggregate = aggregates.putIfAbsent(
        playerId,
        () => _PlayerAggregate(
          name: name,
          team: teamName,
          position: player?['position'] as String? ?? '',
        ),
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
      if (shotsOnTarget != null && shotsOnTarget >= 0) {
        aggregate.shotsOnTarget += shotsOnTarget * weight;
        aggregate.shotsOnTargetMinutes += minutes * weight;
        aggregate.shotsOnTargetSamples++;
      }
      if (keyPasses != null && keyPasses >= 0) {
        aggregate.keyPasses += keyPasses * weight;
        aggregate.keyPassesMinutes += minutes * weight;
        aggregate.keyPassesSamples++;
      }
    }

    final positionTotals = <String, (double goals, double minutes)>{};
    var teamGoals = 0.0;
    var teamShotsOnTarget = 0.0;
    for (final aggregate in aggregates.values) {
      final position = _playerPositionCategory(aggregate.position);
      final previous = positionTotals[position] ?? (0.0, 0.0);
      positionTotals[position] = (
        previous.$1 + aggregate.goals,
        previous.$2 + aggregate.minutesForXg,
      );
      teamGoals += aggregate.goals;
      teamShotsOnTarget += aggregate.shotsOnTarget;
    }
    final positionRates = {
      for (final entry in positionTotals.entries)
        if (entry.value.$2 > 0) entry.key: entry.value.$1 / entry.value.$2 * 90,
    };
    final teamGoalConversion = teamShotsOnTarget > 0
        ? (teamGoals / teamShotsOnTarget).clamp(0.05, 0.45).toDouble()
        : null;

    final drafts = <_PlayerForecastDraft>[];
    for (final entry in aggregates.entries) {
      final aggregate = entry.value;
      if (aggregate.appearances == 0 ||
          aggregate.minutesForXg <= 0 ||
          aggregate.minutesForXa <= 0) {
        continue;
      }
      final observedMinutes =
          eventMinutes[entry.key] ?? const _PlayerEventMinutes.empty();
      final projectedMinutes =
          (aggregate.weightedMinutes / math.max(aggregate.weight, 0.0001))
              .clamp(1, 90)
              .toDouble();
      final goalsPer90 = aggregate.goals / aggregate.minutesForXg * 90;
      final positionRate =
          positionRates[_playerPositionCategory(aggregate.position)] ??
          goalsPer90;
      final shrunkGoalsPer90 = MatchPredictionModel.shrinkGoalsRate(
        observedGoalsPer90: goalsPer90,
        positionAverageGoalsPer90: positionRate,
        observedMinutes: aggregate.minutesForXg,
      );
      final shotBasedGoalsPer90 =
          aggregate.shotsOnTargetSamples >= 2 && teamGoalConversion != null
          ? aggregate.shotsOnTarget / aggregate.shotsOnTargetMinutes *
                90 *
                teamGoalConversion
          : null;
      final fallbackGoalsPer90 = shotBasedGoalsPer90 == null
          ? shrunkGoalsPer90
          : shrunkGoalsPer90 * 0.75 + shotBasedGoalsPer90 * 0.25;
      final xgPer90 = aggregate.xgSamples >= 2
          ? aggregate.xg / aggregate.xgMinutes * 90
          : null;
      var scoringRatePer90 = xgPer90 == null
          ? fallbackGoalsPer90
          : xgPer90 * 0.65 + fallbackGoalsPer90 * 0.35;
      final headToHeadRate = headToHeadPlayerRates[entry.key];
      if (headToHeadRate != null &&
          headToHeadRate.isFinite &&
          headToHeadRate >= 0) {
        scoringRatePer90 = scoringRatePer90 * 0.9 + headToHeadRate * 0.1;
      }

      final assistsPer90 = aggregate.xaSamples >= 2
          ? (aggregate.xa / aggregate.xaMinutes * 90) * 0.7 +
                (aggregate.assists / aggregate.minutesForXa * 90) * 0.3
          : aggregate.assists / aggregate.minutesForXa * 90;
      final keyPassesPer90 = aggregate.keyPassesSamples >= 2
          ? aggregate.keyPasses / aggregate.keyPassesMinutes * 90
          : 0.0;
      final assistRatePer90 = assistsPer90 + keyPassesPer90 * 0.15;
      final expectedShots = aggregate.shotSamples == 0
          ? null
          : aggregate.shots / aggregate.weight * (projectedMinutes / 90);
      drafts.add(
        _PlayerForecastDraft(
          aggregate: aggregate,
          observedMinutes: observedMinutes,
          expectedMinutes: projectedMinutes,
          scoringWeight:
              math.max(0.0, scoringRatePer90) * projectedMinutes / 90,
          assistWeight: math.max(0.0, assistRatePer90) * projectedMinutes / 90,
          expectedShots: expectedShots,
          hasHeadToHead: headToHeadRate != null,
          scoringBasis: xgPer90 == null
              ? 'buts/90 lissés par poste'
                    '${shotBasedGoalsPer90 == null ? '' : ' + tirs cadrés'}'
              : 'xG/90 65% + buts/90 35%',
        ),
      );
    }

    final totalAssists = aggregates.values.fold<double>(
      0,
      (sum, aggregate) => sum + aggregate.assists,
    );
    final assistShare = teamGoals > 0 && totalAssists > 0
        ? (totalAssists / teamGoals).clamp(0.65, 0.80).toDouble()
        : 0.72;
    final scoringLambdas = MatchPredictionModel.allocateScoringLambdas(
      playerWeights: drafts.map((draft) => draft.scoringWeight).toList(),
      teamLambda: expectedTeamGoals,
    );
    final assistLambdas = MatchPredictionModel.allocateAssistLambdas(
      playerWeights: drafts.map((draft) => draft.assistWeight).toList(),
      teamLambda: expectedTeamGoals,
      assistedGoalShare: assistShare,
    );
    return [
      for (var index = 0; index < drafts.length; index++)
        _playerForecastFromDraft(
          drafts[index],
          scoringLambdas[index],
          assistLambdas[index],
        ),
    ];
  }

  PlayerForecast _playerForecastFromDraft(
    _PlayerForecastDraft draft,
    double expectedGoals,
    double expectedAssists,
  ) {
    final aggregate = draft.aggregate;
    final observedMinutes = draft.observedMinutes;
    final basis = [
      draft.scoringBasis,
      'λ joueur réparti sur 95% des buts attendus',
      'passeur : xA/90 ou passes décisives/90 + 15% passes clés',
      '${draft.expectedMinutes.round()} min moy.',
      'échantillon ${aggregate.appearances} matchs',
      if (draft.hasHeadToHead) 'H2H pondéré 10%',
    ].join(' · ');
    return PlayerForecast(
      name: aggregate.name,
      team: aggregate.team,
      scoringProbability: _probabilityAtLeastOne(expectedGoals) * 100,
      assistProbability: _probabilityAtLeastOne(expectedAssists) * 100,
      decisiveIndex: expectedGoals + expectedAssists,
      expectedShots: draft.expectedShots,
      basis: basis,
      appearances: aggregate.appearances,
      xgSamples: aggregate.xgSamples,
      xaSamples: aggregate.xaSamples,
      expectedMinutes: draft.expectedMinutes,
      expectedGoals: expectedGoals,
      expectedAssists: expectedAssists,
      estimatedGoalMinute: observedMinutes.goalMinutes.isEmpty
          ? _estimatedContributionMinute(expectedGoals, draft.expectedMinutes)
          : _averageMinute(observedMinutes.goalMinutes),
      goalMinuteIsObserved: observedMinutes.goalMinutes.isNotEmpty,
      estimatedAssistMinute: observedMinutes.assistMinutes.isEmpty
          ? _estimatedContributionMinute(expectedAssists, draft.expectedMinutes)
          : _averageMinute(observedMinutes.assistMinutes),
      assistMinuteIsObserved: observedMinutes.assistMinutes.isNotEmpty,
    );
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

  static String _playerPositionCategory(String position) {
    final normalized = position.trim().toLowerCase();
    if (normalized.contains('goalkeeper') ||
        normalized.contains('goal keeper') ||
        normalized == 'gk' ||
        normalized == 'g' ||
        normalized.contains('keeper')) {
      return 'goalkeeper';
    }
    if (normalized.contains('defend') ||
        normalized.contains('back') ||
        const {'d', 'df', 'def', 'cb', 'lb', 'rb'}.contains(normalized)) {
      return 'defender';
    }
    if (normalized.contains('midfield') ||
        const {'m', 'mf', 'mid', 'cm', 'dm', 'am'}.contains(normalized)) {
      return 'midfielder';
    }
    if (normalized.contains('forward') ||
        normalized.contains('striker') ||
        normalized.contains('attack') ||
        const {'a', 'f', 'fw', 'st', 'cf'}.contains(normalized)) {
      return 'forward';
    }
    return 'unknown';
  }

  static int _seasonStartYear(String? season, DateTime kickoff) {
    final year = RegExp(r'\b(?:19|20)\d{2}\b').firstMatch(season ?? '');
    return year == null
        ? (kickoff.month >= 7 ? kickoff.year : kickoff.year - 1)
        : int.parse(year.group(0)!);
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
    final normalizedKeys = keys.map(_normalizeStatKey).toSet();
    for (final entry in map.entries) {
      if (!normalizedKeys.contains(_normalizeStatKey(entry.key))) continue;
      final value = _number(entry.value);
      if (value != null) return value;
    }
    return null;
  }

  static String _normalizeStatKey(String key) =>
      key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
}

class MatchPredictionModel {
  static List<double> allocateScoringLambdas({
    required List<double> playerWeights,
    required double teamLambda,
    double playerGoalShare = 0.95,
  }) {
    final budget = teamLambda.isFinite && teamLambda > 0
        ? teamLambda * playerGoalShare.clamp(0, 1).toDouble()
        : 0.0;
    return _allocateLambdas(playerWeights, budget);
  }

  static List<double> allocateAssistLambdas({
    required List<double> playerWeights,
    required double teamLambda,
    double assistedGoalShare = 0.72,
  }) {
    final budget = teamLambda.isFinite && teamLambda > 0
        ? teamLambda * assistedGoalShare.clamp(0, 1).toDouble()
        : 0.0;
    return _allocateLambdas(playerWeights, budget);
  }

  static List<double> _allocateLambdas(List<double> weights, double budget) {
    final safeWeights = weights
        .map((weight) => weight.isFinite && weight > 0 ? weight : 0.0)
        .toList();
    final totalWeight = safeWeights.fold<double>(0, (sum, weight) => sum + weight);
    if (totalWeight <= 0) return List.filled(weights.length, 0);
    return safeWeights.map((weight) => budget * weight / totalWeight).toList();
  }

  static double shrinkGoalsRate({
    required double observedGoalsPer90,
    required double positionAverageGoalsPer90,
    required double observedMinutes,
  }) {
    final observedRate = observedGoalsPer90.isFinite
        ? observedGoalsPer90.clamp(0, 5).toDouble()
        : 0;
    final positionRate = positionAverageGoalsPer90.isFinite
        ? positionAverageGoalsPer90.clamp(0, 5).toDouble()
        : 0;
    final minutes = observedMinutes.isFinite
        ? observedMinutes.clamp(0, 100000).toDouble()
        : 0;
    final observedMatchEquivalents = minutes / 90;
    const priorMatchEquivalents = 3.0;
    return (observedRate * observedMatchEquivalents +
            positionRate * priorMatchEquivalents) /
        (observedMatchEquivalents + priorMatchEquivalents);
  }

  static PlayerGoalEstimate? estimatePlayerGoals({
    required double? xgPer90,
    required int xgSamples,
    required double? goalsPer90,
    required double expectedMinutes,
    required double expectedTeamGoals,
    required double? historicalTeamGoals,
    double? headToHeadGoalsPer90,
  }) {
    if (!expectedMinutes.isFinite || expectedMinutes <= 0) return null;
    final reliableXg = xgPer90 != null && xgSamples >= 2 && xgPer90.isFinite;
    final observedGoalsRate = goalsPer90 != null && goalsPer90.isFinite
        ? goalsPer90
        : null;
    final xgRate = xgPer90 != null && xgPer90.isFinite ? xgPer90 : null;
    final basePer90 = reliableXg
        ? 0.65 * xgRate! + 0.35 * (observedGoalsRate ?? xgRate)
        : observedGoalsRate ?? xgRate;
    if (basePer90 == null || basePer90 < 0) return null;

    final expectedTeamRate = _validRate(expectedTeamGoals) ?? 1.3;
    final historicalTeamRate =
        _validRate(historicalTeamGoals) ?? expectedTeamRate;
    final teamFactor = (expectedTeamRate / math.max(historicalTeamRate, 0.2))
        .clamp(0.5, 1.5)
        .toDouble();
    final hasHeadToHeadAdjustment =
        headToHeadGoalsPer90 != null && headToHeadGoalsPer90.isFinite;
    final adjustedPer90 = hasHeadToHeadAdjustment
        ? basePer90 * 0.9 + headToHeadGoalsPer90.clamp(0, 5) * 0.1
        : basePer90;
    final expectedGoals =
        (adjustedPer90.clamp(0, 5) * expectedMinutes / 90 * teamFactor)
            .clamp(0, 4)
            .toDouble();
    return PlayerGoalEstimate(
      expectedGoals: expectedGoals,
      probability: 1 - math.exp(-expectedGoals),
      teamFactor: teamFactor,
      usesXg: reliableXg,
      hasHeadToHeadAdjustment: hasHeadToHeadAdjustment,
    );
  }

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
    double? homeExpectedCorners,
    double? awayExpectedCorners,
    double? homeExpectedCards,
    double? awayExpectedCards,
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
    var overOneHalf = 0.0;
    var overTwoAndHalf = 0.0;
    var overThreeHalf = 0.0;
    var homeMinusOne = 0.0;
    var awayPlusOneHalf = 0.0;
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
        if (homeGoals + awayGoals >= 2) overOneHalf += probability;
        if (homeGoals + awayGoals >= 3) overTwoAndHalf += probability;
        if (homeGoals + awayGoals >= 4) overThreeHalf += probability;
        if (homeGoals - awayGoals >= 2) homeMinusOne += probability;
        if (homeGoals - awayGoals <= 1) awayPlusOneHalf += probability;
      }
    }
    scoreProbabilities.sort((a, b) => b.probability.compareTo(a.probability));
    const firstHalfShare = 0.44;
    final firstHalfOutcomes = _resultProbabilities(
      _poissonDistribution(expectedHomeGoals * firstHalfShare, 9),
      _poissonDistribution(expectedAwayGoals * firstHalfShare, 9),
    );
    final halfTimeFullTime = _halfTimeFullTimeProbabilities(
      expectedHomeGoals,
      expectedAwayGoals,
      firstHalfShare,
    );
    final expectedCorners =
        homeExpectedCorners == null || awayExpectedCorners == null
        ? null
        : homeExpectedCorners + awayExpectedCorners;
    final expectedCards = homeExpectedCards == null || awayExpectedCards == null
        ? null
        : homeExpectedCards + awayExpectedCards;
    final underHalfProbability =
        homeGoalDistribution.first * awayGoalDistribution.first * 100;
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
      homeDoubleChanceProbability: (homeWin + draw) * 100,
      drawAwayDoubleChanceProbability: (draw + awayWin) * 100,
      homeAwayDoubleChanceProbability: (homeWin + awayWin) * 100,
      bothTeamsToScoreProbability: bothScore * 100,
      noBothTeamsToScoreProbability: 100 - bothScore * 100,
      overHalfProbability: 100 - underHalfProbability,
      overOneAndHalfProbability: overOneHalf * 100,
      overTwoAndHalfProbability: overTwoAndHalf * 100,
      underTwoAndHalfProbability: 100 - overTwoAndHalf * 100,
      overThreeAndHalfProbability: overThreeHalf * 100,
      underThreeAndHalfProbability: 100 - overThreeHalf * 100,
      underOneAndHalfProbability: 100 - overOneHalf * 100,
      underHalfProbability: underHalfProbability,
      exactScores: scoreProbabilities.take(7).toList(),
      firstHalfHomeWinProbability: firstHalfOutcomes.home * 100,
      firstHalfDrawProbability: firstHalfOutcomes.draw * 100,
      firstHalfAwayWinProbability: firstHalfOutcomes.away * 100,
      halfTimeFullTimeProbabilities: halfTimeFullTime,
      homeMinusOneProbability: homeMinusOne * 100,
      awayPlusOneAndHalfProbability: awayPlusOneHalf * 100,
      expectedCorners: expectedCorners,
      overNineAndHalfCornersProbability: expectedCorners == null
          ? null
          : _poissonTail(expectedCorners, 10) * 100,
      expectedCards: expectedCards,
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

  static ({double home, double draw, double away}) _resultProbabilities(
    List<double> homeGoals,
    List<double> awayGoals,
  ) {
    var home = 0.0;
    var draw = 0.0;
    var away = 0.0;
    for (var homeScore = 0; homeScore < homeGoals.length; homeScore++) {
      for (var awayScore = 0; awayScore < awayGoals.length; awayScore++) {
        final probability = homeGoals[homeScore] * awayGoals[awayScore];
        if (homeScore > awayScore) {
          home += probability;
        } else if (homeScore == awayScore) {
          draw += probability;
        } else {
          away += probability;
        }
      }
    }
    return (home: home, draw: draw, away: away);
  }

  static List<HalfTimeFullTimeProbability> _halfTimeFullTimeProbabilities(
    double homeLambda,
    double awayLambda,
    double firstHalfShare,
  ) {
    final firstHome = _poissonDistribution(homeLambda * firstHalfShare, 9);
    final firstAway = _poissonDistribution(awayLambda * firstHalfShare, 9);
    final secondHome = _poissonDistribution(
      homeLambda * (1 - firstHalfShare),
      9,
    );
    final secondAway = _poissonDistribution(
      awayLambda * (1 - firstHalfShare),
      9,
    );
    final probabilities = <String, double>{
      for (final half in const ['1', 'X', '2'])
        for (final full in const ['1', 'X', '2']) '$half/$full': 0,
    };
    for (
      var firstHomeGoals = 0;
      firstHomeGoals < firstHome.length;
      firstHomeGoals++
    ) {
      for (
        var firstAwayGoals = 0;
        firstAwayGoals < firstAway.length;
        firstAwayGoals++
      ) {
        for (
          var secondHomeGoals = 0;
          secondHomeGoals < secondHome.length;
          secondHomeGoals++
        ) {
          for (
            var secondAwayGoals = 0;
            secondAwayGoals < secondAway.length;
            secondAwayGoals++
          ) {
            final probability =
                firstHome[firstHomeGoals] *
                firstAway[firstAwayGoals] *
                secondHome[secondHomeGoals] *
                secondAway[secondAwayGoals];
            final halfResult = _resultCode(firstHomeGoals, firstAwayGoals);
            final fullResult = _resultCode(
              firstHomeGoals + secondHomeGoals,
              firstAwayGoals + secondAwayGoals,
            );
            final key = '$halfResult/$fullResult';
            probabilities[key] = probabilities[key]! + probability;
          }
        }
      }
    }
    final ranked =
        probabilities.entries
            .map(
              (entry) => HalfTimeFullTimeProbability(
                selection: entry.key,
                probability: entry.value * 100,
              ),
            )
            .toList()
          ..sort((a, b) => b.probability.compareTo(a.probability));
    return ranked;
  }

  static String _resultCode(int homeGoals, int awayGoals) {
    if (homeGoals > awayGoals) return '1';
    if (homeGoals < awayGoals) return '2';
    return 'X';
  }

  static double _poissonTail(double lambda, int firstIncluded) {
    var probability = math.exp(-lambda);
    var belowThreshold = probability;
    for (var goals = 1; goals < firstIncluded; goals++) {
      probability *= lambda / goals;
      belowThreshold += probability;
    }
    return (1 - belowThreshold).clamp(0, 1).toDouble();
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
    required this.homeDoubleChanceProbability,
    required this.drawAwayDoubleChanceProbability,
    required this.homeAwayDoubleChanceProbability,
    required this.bothTeamsToScoreProbability,
    required this.noBothTeamsToScoreProbability,
    required this.overHalfProbability,
    required this.underHalfProbability,
    required this.overOneAndHalfProbability,
    required this.underOneAndHalfProbability,
    required this.overTwoAndHalfProbability,
    required this.underTwoAndHalfProbability,
    required this.overThreeAndHalfProbability,
    required this.underThreeAndHalfProbability,
    required this.exactScores,
    required this.firstHalfHomeWinProbability,
    required this.firstHalfDrawProbability,
    required this.firstHalfAwayWinProbability,
    required this.halfTimeFullTimeProbabilities,
    required this.homeMinusOneProbability,
    required this.awayPlusOneAndHalfProbability,
    required this.expectedCorners,
    required this.overNineAndHalfCornersProbability,
    required this.expectedCards,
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
  final double homeDoubleChanceProbability;
  final double drawAwayDoubleChanceProbability;
  final double homeAwayDoubleChanceProbability;
  final double bothTeamsToScoreProbability;
  final double noBothTeamsToScoreProbability;
  final double overHalfProbability;
  final double underHalfProbability;
  final double overOneAndHalfProbability;
  final double underOneAndHalfProbability;
  final double overTwoAndHalfProbability;
  final double underTwoAndHalfProbability;
  final double overThreeAndHalfProbability;
  final double underThreeAndHalfProbability;
  final List<ExactScoreProbability> exactScores;
  final double firstHalfHomeWinProbability;
  final double firstHalfDrawProbability;
  final double firstHalfAwayWinProbability;
  final List<HalfTimeFullTimeProbability> halfTimeFullTimeProbabilities;
  final double homeMinusOneProbability;
  final double awayPlusOneAndHalfProbability;
  final double? expectedCorners;
  final double? overNineAndHalfCornersProbability;
  final double? expectedCards;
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

class HalfTimeFullTimeProbability {
  const HalfTimeFullTimeProbability({
    required this.selection,
    required this.probability,
  });

  final String selection;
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
    this.appearances = 0,
    this.xgSamples = 0,
    this.xaSamples = 0,
    this.expectedMinutes = 0,
    this.expectedGoals = 0,
    this.expectedAssists = 0,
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
  final int appearances;
  final int xgSamples;
  final int xaSamples;
  final double expectedMinutes;
  final double expectedGoals;
  final double expectedAssists;
  final int estimatedGoalMinute;
  final int estimatedAssistMinute;
  final bool goalMinuteIsObserved;
  final bool assistMinuteIsObserved;

}

class PlayerGoalEstimate {
  const PlayerGoalEstimate({
    required this.expectedGoals,
    required this.probability,
    required this.teamFactor,
    required this.usesXg,
    required this.hasHeadToHeadAdjustment,
  });

  final double expectedGoals;
  final double probability;
  final double teamFactor;
  final bool usesXg;
  final bool hasHeadToHeadAdjustment;
}

class MatchSeasonPlayerLeaders {
  const MatchSeasonPlayerLeaders({
    required this.season,
    required this.home,
    required this.away,
  });

  const MatchSeasonPlayerLeaders.empty(String season)
    : this(
        season: season,
        home: const TeamSeasonPlayerLeaders.empty(),
        away: const TeamSeasonPlayerLeaders.empty(),
      );

  final String season;
  final TeamSeasonPlayerLeaders home;
  final TeamSeasonPlayerLeaders away;
}

class TeamSeasonPlayerLeaders {
  const TeamSeasonPlayerLeaders({
    required this.matchCount,
    required this.scorers,
    required this.assisters,
  });

  const TeamSeasonPlayerLeaders.empty()
    : matchCount = 0,
      scorers = const [],
      assisters = const [];

  final int matchCount;
  final List<SeasonPlayerLeader> scorers;
  final List<SeasonPlayerLeader> assisters;
}

class SeasonPlayerLeader {
  const SeasonPlayerLeader({
    required this.name,
    required this.goals,
    required this.assists,
    required this.appearances,
  });

  final String name;
  final int goals;
  final int assists;
  final int appearances;
}

class _PlayerEventMinutes {
  _PlayerEventMinutes() : goalMinutes = [], assistMinutes = [];

  const _PlayerEventMinutes.empty()
    : goalMinutes = const [],
      assistMinutes = const [];

  final List<int> goalMinutes;
  final List<int> assistMinutes;
}

class _PlayerForecastDraft {
  const _PlayerForecastDraft({
    required this.aggregate,
    required this.observedMinutes,
    required this.expectedMinutes,
    required this.scoringWeight,
    required this.assistWeight,
    required this.expectedShots,
    required this.hasHeadToHead,
    required this.scoringBasis,
  });

  final _PlayerAggregate aggregate;
  final _PlayerEventMinutes observedMinutes;
  final double expectedMinutes;
  final double scoringWeight;
  final double assistWeight;
  final double? expectedShots;
  final bool hasHeadToHead;
  final String scoringBasis;
}

class _TeamMatchSample {
  const _TeamMatchSample({
    required this.goalsFor,
    required this.goalsAgainst,
    required this.expectedGoals,
    required this.shots,
    required this.corners,
    required this.totalCards,
    required this.isHome,
    required this.points,
    required this.competition,
  });

  final double goalsFor;
  final double goalsAgainst;
  final double? expectedGoals;
  final double? shots;
  final double? corners;
  final double? totalCards;
  final bool isHome;
  final double points;
  final String competition;
}

class _PlayerAggregate {
  _PlayerAggregate({
    required this.name,
    required this.team,
    required this.position,
  });

  final String name;
  final String team;
  final String position;
  int appearances = 0;
  int xgSamples = 0;
  int xaSamples = 0;
  int shotSamples = 0;
  int keyPassesSamples = 0;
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
  double keyPasses = 0;
  double keyPassesMinutes = 0;
  int shotsOnTargetSamples = 0;
  double shotsOnTarget = 0;
  double shotsOnTargetMinutes = 0;
}

class _SeasonPlayerAggregate {
  _SeasonPlayerAggregate({required this.name});

  final String name;
  int goals = 0;
  int assists = 0;
  int appearances = 0;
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
