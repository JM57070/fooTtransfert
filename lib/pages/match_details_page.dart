import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/match_prediction_service.dart';
import '../models/match.dart';
import '../navigation/route_names.dart';
import '../theme/app_colors.dart';
import '../utils/football_formatters.dart';
import '../widgets/common_widgets.dart';
import '../widgets/match_card.dart';

class MatchDetailsPage extends StatefulWidget {
  const MatchDetailsPage({
    super.key,
    required this.client,
    required this.matchId,
  });

  final SupabaseClient client;
  final String matchId;

  @override
  State<MatchDetailsPage> createState() => _MatchDetailsPageState();
}

class _MatchDetailsPageState extends State<MatchDetailsPage> {
  late final Future<Map<String, dynamic>?> _matchFuture = _loadMatch();
  late final MatchPredictionService _predictionService = MatchPredictionService(
    widget.client,
  );
  final Map<String, Future<MatchForecast>> _predictionFutures = {};
  final Map<String, Future<_HeadToHeadSummary>> _headToHeadFutures = {};
  final Map<String, Future<MatchSeasonPlayerLeaders>> _seasonPlayerFutures = {};

  Future<Map<String, dynamic>?> _loadMatch() async {
    final row = await widget.client
        .from('matches')
        .select(
          'id,external_id,competition_id,kickoff_at,status,home_score,away_score,'
          'competition:competitions(name,country,season,logo_url),'
          'home_team:teams!matches_home_team_id_fkey(id,external_id,name,short_name,logo_url),'
          'away_team:teams!matches_away_team_id_fkey(id,external_id,name,short_name,logo_url),'
          'predictions(market,pick,confidence,model_version,computed_at),'
          'team_stats:team_match_stats(team_id,possession,shots,shots_on_target,xg),'
          'player_stats:player_match_stats(minutes_played,goals,assists,rating,player:players(full_name)),'
          'events:match_events(event_time,event_type,player_name,assisting_player_name,substituted_player_name,team_id)',
        )
        .eq('id', widget.matchId)
        .maybeSingle();
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  Future<MatchForecast> _cachedForecast(Match match) {
    return _predictionFutures.putIfAbsent(
      match.id!,
      () => _predictionService.predict(match),
    );
  }

  Future<_HeadToHeadSummary> _loadHeadToHead(Match match) async {
    final homeTeamId = match.homeTeamId;
    final awayTeamId = match.awayTeamId;
    final kickoff = match.kickoffAt;
    if (homeTeamId == null || awayTeamId == null || kickoff == null) {
      return const _HeadToHeadSummary.empty();
    }

    final matchRows = <dynamic>[];
    var matchOffset = 0;
    while (true) {
      final page = await widget.client
          .from('matches')
          .select('id')
          .or(
            'and(home_team_id.eq.$homeTeamId,away_team_id.eq.$awayTeamId),'
            'and(home_team_id.eq.$awayTeamId,away_team_id.eq.$homeTeamId)',
          )
          .eq('status', 'finished')
          .lt('kickoff_at', kickoff.toUtc().toIso8601String())
          .order('kickoff_at', ascending: false)
          .range(matchOffset, matchOffset + 249);
      matchRows.addAll(page);
      if (page.length < 250) break;
      matchOffset += 250;
    }
    final matchIds = matchRows
        .map((row) => row['id'])
        .whereType<String>()
        .toList();
    if (matchIds.isEmpty) return const _HeadToHeadSummary.empty();

    final statRows = <dynamic>[];
    for (var start = 0; start < matchIds.length; start += 100) {
      final batch = matchIds.skip(start).take(100).toList();
      var statsOffset = 0;
      while (true) {
        final page = await widget.client
            .from('player_match_stats')
            .select('player_id,goals,assists,player:players(full_name)')
            .inFilter('match_id', batch)
            .range(statsOffset, statsOffset + 499);
        statRows.addAll(page);
        if (page.length < 500) break;
        statsOffset += 500;
      }
    }
    final players = <String, _HeadToHeadPlayer>{};
    for (final statValue in statRows) {
      final stat = Map<String, dynamic>.from(statValue);
      final playerId = stat['player_id'] as String?;
      final player = asMap(stat['player']);
      final name = player?['full_name'] as String?;
      if (playerId == null || name == null || name.isEmpty) continue;
      final aggregate = players.putIfAbsent(
        playerId,
        () => _HeadToHeadPlayer(name: name),
      );
      aggregate.goals += intValue(stat['goals']);
      aggregate.assists += intValue(stat['assists']);
      aggregate.appearances++;
    }
    final scorers = players.values.where((player) => player.goals > 0).toList()
      ..sort((a, b) => b.goals.compareTo(a.goals));
    final assisters =
        players.values.where((player) => player.assists > 0).toList()
          ..sort((a, b) => b.assists.compareTo(a.assists));
    return _HeadToHeadSummary(
      matchCount: matchIds.length,
      scorers: scorers.take(5).toList(),
      assisters: assisters.take(5).toList(),
    );
  }

  Future<_HeadToHeadSummary> _cachedHeadToHead(Match match) {
    return _headToHeadFutures.putIfAbsent(
      match.id!,
      () => _loadHeadToHead(match),
    );
  }

  Future<MatchSeasonPlayerLeaders> _cachedSeasonPlayers(Match match) {
    return _seasonPlayerFutures.putIfAbsent(
      match.id!,
      () => _predictionService.loadCurrentSeasonPlayerLeaders(match),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Avant-match')),
      body: FutureBuilder<Map<String, dynamic>?>(
        future: _matchFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: AppColors.green),
            );
          }
          if (snapshot.hasError) {
            return PageScaffold(
              children: [
                EmptyState(
                  icon: Icons.cloud_off_rounded,
                  title: 'Fiche indisponible',
                  description: '${snapshot.error}',
                ),
              ],
            );
          }
          final row = snapshot.data;
          if (row == null) {
            return const PageScaffold(
              children: [
                EmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'Match introuvable',
                  description:
                      'Ce match n’est plus disponible dans FooTransfert.',
                ),
              ],
            );
          }
          return _buildDetails(context, row);
        },
      ),
    );
  }

  Widget _buildDetails(BuildContext context, Map<String, dynamic> row) {
    final match = Match.fromSupabase(row);
    final teamStats = asMapList(row['team_stats']);
    final playerStats = asMapList(row['player_stats'])
      ..sort((a, b) {
        final goals = intValue(b['goals']).compareTo(intValue(a['goals']));
        return goals != 0
            ? goals
            : intValue(b['assists']).compareTo(intValue(a['assists']));
      });
    final events = asMapList(row['events']);
    final homeTeam = asMap(row['home_team']);
    final awayTeam = asMap(row['away_team']);
    final status = matchStatusLabel(match.status);
    final hasScore = match.homeScore != null && match.awayScore != null;

    return PageScaffold(
      children: [
        PageHeading(
          eyebrow: match.league.toUpperCase(),
          title: 'La fiche du match',
          subtitle: '${formatMatchDate(match.kickoffAt)} · $status',
        ),
        const SizedBox(height: 18),
        Panel(
          padding: const EdgeInsets.all(18),
          child: Column(
            children: [
              Row(
                children: [
                  LiveBadge(label: status.toUpperCase()),
                  const Spacer(),
                  Text(
                    match.time,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: TeamColumn(
                      code: match.homeCode,
                      name: match.home,
                      logoUrl: match.homeLogoUrl,
                      onTap: match.homeTeamId == null
                          ? null
                          : () => openTeamDetails(context, match.homeTeamId!),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      hasScore
                          ? '${match.homeScore} - ${match.awayScore}'
                          : 'VS',
                      style: TextStyle(
                        color: hasScore ? AppColors.white : AppColors.muted,
                        fontSize: hasScore ? 25 : 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Expanded(
                    child: TeamColumn(
                      code: match.awayCode,
                      name: match.away,
                      logoUrl: match.awayLogoUrl,
                      alignEnd: true,
                      onTap: match.awayTeamId == null
                          ? null
                          : () => openTeamDetails(context, match.awayTeamId!),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                '${match.league} · ${formatMatchDate(match.kickoffAt)}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (match.status != 'finished' && match.status != 'cancelled') ...[
          const SectionHeading(title: 'Pronostics et probabilités estimées'),
          const SizedBox(height: 9),
          FutureBuilder<MatchForecast>(
            future: _cachedForecast(match),
            builder: (context, forecastSnapshot) {
              if (forecastSnapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: CircularProgressIndicator(color: AppColors.green),
                );
              }
              if (forecastSnapshot.hasError) {
                return Panel(
                  child: Text(
                    'Calcul des pronostics impossible : ${forecastSnapshot.error}',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                );
              }
              return _MatchForecastPanel(forecast: forecastSnapshot.data!);
            },
          ),
          const SizedBox(height: 18),
        ],
        SectionHeading(title: 'Tendance enregistrée 1 · N · 2'),
        const SizedBox(height: 9),
        Panel(
          child: Text(
            match.probability,
            style: const TextStyle(
              color: AppColors.green,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 18),
        const SectionHeading(title: 'Statistiques des équipes'),
        const SizedBox(height: 9),
        if (teamStats.isEmpty)
          const EmptyState(
            icon: Icons.insights_rounded,
            title: 'Statistiques pas encore disponibles',
            description:
                'La fiche est consultable avant le coup d’envoi. Les statistiques apparaîtront après leur synchronisation.',
          )
        else
          _TeamMatchStatsPanel(
            homeTeam: homeTeam,
            awayTeam: awayTeam,
            stats: teamStats,
          ),
        const SizedBox(height: 18),
        const SectionHeading(
          title: 'Meilleurs buteurs / passeurs · H2H toutes saisons',
        ),
        const SizedBox(height: 9),
        FutureBuilder<_HeadToHeadSummary>(
          future: _cachedHeadToHead(match),
          builder: (context, h2hSnapshot) {
            if (h2hSnapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(color: AppColors.green),
              );
            }
            if (h2hSnapshot.hasError) {
              return Panel(
                child: Text(
                  'Impossible de charger les statistiques H2H: ${h2hSnapshot.error}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              );
            }
            final summary = h2hSnapshot.data!;
            if (summary.matchCount == 0) {
              return const Panel(
                child: Text(
                  'Aucune confrontation directe terminée n’est enregistrée avant ce match.',
                  style: TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              );
            }
            if (summary.scorers.isEmpty && summary.assisters.isEmpty) {
              return Panel(
                child: Text(
                  '${summary.matchCount} confrontations directes trouvées, '
                  'mais leurs box-scores joueurs ne sont pas synchronisés.',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              );
            }
            return Panel(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sur les ${summary.matchCount} dernières confrontations terminées, '
                    'toutes saisons confondues',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 10,
                    ),
                  ),
                  if (summary.scorers.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Buteurs',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    for (final player in summary.scorers)
                      _HeadToHeadPlayerRow(player: player, isScorer: true),
                  ],
                  if (summary.assisters.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Passeurs',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    for (final player in summary.assisters)
                      _HeadToHeadPlayerRow(player: player, isScorer: false),
                  ],
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 18),
        SectionHeading(
          title:
              'Buteurs / passeurs · saison ${match.competitionSeason ?? 'en cours'}',
        ),
        const SizedBox(height: 9),
        FutureBuilder<MatchSeasonPlayerLeaders>(
          future: _cachedSeasonPlayers(match),
          builder: (context, seasonSnapshot) {
            if (seasonSnapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(color: AppColors.green),
              );
            }
            if (seasonSnapshot.hasError) {
              return Panel(
                child: Text(
                  'Impossible de charger les statistiques de saison : ${seasonSnapshot.error}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              );
            }
            final leaders = seasonSnapshot.data!;
            return Column(
              children: [
                _TeamSeasonLeadersPanel(
                  teamName: match.home,
                  season: leaders.season,
                  competition: match.league,
                  leaders: leaders.home,
                ),
                const SizedBox(height: 8),
                _TeamSeasonLeadersPanel(
                  teamName: match.away,
                  season: leaders.season,
                  competition: match.league,
                  leaders: leaders.away,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        const SectionHeading(title: 'Joueurs · match affiché'),
        const SizedBox(height: 9),
        if (playerStats.isEmpty)
          const Panel(
            child: Text(
              'Les minutes, buts et passes décisives seront affichés lorsque la feuille de match sera disponible.',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          )
        else
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(
              children: [
                for (final playerRow in playerStats.take(12))
                  _MatchPlayerRow(row: playerRow),
              ],
            ),
          ),
        const SizedBox(height: 18),
        const SectionHeading(title: 'Événements'),
        const SizedBox(height: 9),
        if (events.isEmpty)
          const Panel(
            child: Text(
              'Aucun événement enregistré pour le moment.',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          )
        else
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(
              children: [
                for (final event in events) _MatchEventRow(event: event),
              ],
            ),
          ),
      ],
    );
  }
}

class _TeamMatchStatsPanel extends StatelessWidget {
  const _TeamMatchStatsPanel({
    required this.homeTeam,
    required this.awayTeam,
    required this.stats,
  });

  final Map<String, dynamic>? homeTeam;
  final Map<String, dynamic>? awayTeam;
  final List<Map<String, dynamic>> stats;

  @override
  Widget build(BuildContext context) {
    final homeId = homeTeam?['id'];
    final awayId = awayTeam?['id'];
    Map<String, dynamic>? forTeam(dynamic id) {
      for (final row in stats) {
        if (row['team_id'] == id) return row;
      }
      return null;
    }

    final homeStats = forTeam(homeId);
    final awayStats = forTeam(awayId);
    String format(dynamic value, {String suffix = ''}) {
      if (value is! num) return '—';
      return '${value % 1 == 0 ? value.toInt() : value.toStringAsFixed(2)}$suffix';
    }

    return Panel(
      child: Column(
        children: [
          CompareStatRow(
            label: 'Possession',
            home: format(homeStats?['possession'], suffix: '%'),
            away: format(awayStats?['possession'], suffix: '%'),
          ),
          CompareStatRow(
            label: 'Tirs',
            home: format(homeStats?['shots']),
            away: format(awayStats?['shots']),
          ),
          CompareStatRow(
            label: 'Tirs cadrés',
            home: format(homeStats?['shots_on_target']),
            away: format(awayStats?['shots_on_target']),
          ),
          CompareStatRow(
            label: 'xG',
            home: format(homeStats?['xg']),
            away: format(awayStats?['xg']),
          ),
        ],
      ),
    );
  }
}

class _MatchPlayerRow extends StatelessWidget {
  const _MatchPlayerRow({required this.row});

  final Map<String, dynamic> row;

  @override
  Widget build(BuildContext context) {
    final player = asMap(row['player']);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(player?['full_name'] as String? ?? 'Joueur'),
      subtitle: Text('${intValue(row['minutes_played'])} min'),
      trailing: Text(
        '${intValue(row['goals'])} buts · ${intValue(row['assists'])} pd',
        style: const TextStyle(color: AppColors.green, fontSize: 11),
      ),
    );
  }
}

class _MatchEventRow extends StatelessWidget {
  const _MatchEventRow({required this.event});

  final Map<String, dynamic> event;

  @override
  Widget build(BuildContext context) {
    final player = event['player_name'] as String?;
    final assist = event['assisting_player_name'] as String?;
    final detail = [
      player,
      assist == null ? null : 'passe de $assist',
    ].whereType<String>().where((value) => value.isNotEmpty).join(' · ');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Text(
        event['event_time'] as String? ?? '',
        style: const TextStyle(
          color: AppColors.green,
          fontWeight: FontWeight.w800,
        ),
      ),
      title: Text(event['event_type'] as String? ?? 'Événement'),
      subtitle: detail.isEmpty ? null : Text(detail),
    );
  }
}

class _MatchForecastPanel extends StatelessWidget {
  const _MatchForecastPanel({required this.forecast});

  final MatchForecast forecast;

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(
                child: Text(
                  'Buts attendus',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              if (forecast.isFallback)
                const Text(
                  'DONNÉES LIMITÉES',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              Expanded(
                child: _ForecastValue(
                  label: forecast.homeName,
                  value: forecast.expectedHomeGoals.toStringAsFixed(2),
                  detail: _shotText(
                    forecast.homeExpectedShots,
                    forecast.homeShotsAreDerived,
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text('·', style: TextStyle(color: AppColors.muted)),
              ),
              Expanded(
                child: _ForecastValue(
                  label: forecast.awayName,
                  value: forecast.expectedAwayGoals.toStringAsFixed(2),
                  detail: _shotText(
                    forecast.awayExpectedShots,
                    forecast.awayShotsAreDerived,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              'Total estimé : ${forecast.expectedTotalGoals.toStringAsFixed(2)} buts',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.green,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const Divider(height: 22),
          const Center(
            child: Text(
              '1X2',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _ForecastValue(
                  label: '1 · ${forecast.homeName}',
                  value: _percent(forecast.homeWinProbability),
                ),
              ),
              Expanded(
                child: _ForecastValue(
                  label: 'N · Nul',
                  value: _percent(forecast.drawProbability),
                ),
              ),
              Expanded(
                child: _ForecastValue(
                  label: '2 · ${forecast.awayName}',
                  value: _percent(forecast.awayWinProbability),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Center(
            child: Text(
              'Double chance',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11),
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Expanded(
                child: _ForecastValue(
                  label: '1X',
                  value: _percent(forecast.homeDoubleChanceProbability),
                ),
              ),
              Expanded(
                child: _ForecastValue(
                  label: 'X2',
                  value: _percent(forecast.drawAwayDoubleChanceProbability),
                ),
              ),
              Expanded(
                child: _ForecastValue(
                  label: '12',
                  value: _percent(forecast.homeAwayDoubleChanceProbability),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Center(
            child: Text(
              'Les deux équipes marquent (BTTS)',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: _ForecastValue(
                  label: 'Oui',
                  value: _percent(forecast.bothTeamsToScoreProbability),
                ),
              ),
              Expanded(
                child: _ForecastValue(
                  label: 'Non',
                  value: _percent(forecast.noBothTeamsToScoreProbability),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Center(
            child: Text(
              'Total de buts',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11),
            ),
          ),
          const SizedBox(height: 5),
          for (final (label, over, under) in <(String, double, double)>[
            (
              '0,5',
              forecast.overHalfProbability,
              forecast.underHalfProbability,
            ),
            (
              '1,5',
              forecast.overOneAndHalfProbability,
              forecast.underOneAndHalfProbability,
            ),
            (
              '2,5',
              forecast.overTwoAndHalfProbability,
              forecast.underTwoAndHalfProbability,
            ),
            (
              '3,5',
              forecast.overThreeAndHalfProbability,
              forecast.underThreeAndHalfProbability,
            ),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: _ForecastValue(
                      label: 'Plus de $label',
                      value: _percent(over),
                    ),
                  ),
                  Expanded(
                    child: _ForecastValue(
                      label: 'Moins de $label',
                      value: _percent(under),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          const Center(
            child: Text(
              'Mi-temps · 1X2',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11),
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Expanded(
                child: _ForecastValue(
                  label: '1',
                  value: _percent(forecast.firstHalfHomeWinProbability),
                ),
              ),
              Expanded(
                child: _ForecastValue(
                  label: 'N',
                  value: _percent(forecast.firstHalfDrawProbability),
                ),
              ),
              Expanded(
                child: _ForecastValue(
                  label: '2',
                  value: _percent(forecast.firstHalfAwayWinProbability),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(
              'Part estimée de buts en 1re mi-temps : 44%.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, fontSize: 9),
            ),
          ),
          const SizedBox(height: 10),
          const Center(
            child: Text(
              'Mi-temps / résultat final · top 3',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11),
            ),
          ),
          const SizedBox(height: 5),
          Center(
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final outcome in forecast.halfTimeFullTimeProbabilities
                    .take(3))
                  Chip(
                    label: Text(
                      '${outcome.selection} · ${_percent(outcome.probability)}',
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const Center(
            child: Text(
              'Handicaps',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11),
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Expanded(
                child: _ForecastValue(
                  label: 'Domicile -1 européen',
                  value: _percent(forecast.homeMinusOneProbability),
                ),
              ),
              Expanded(
                child: _ForecastValue(
                  label: 'Extérieur +1,5 asiatique',
                  value: _percent(forecast.awayPlusOneAndHalfProbability),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Center(
            child: Text(
              'Corners et cartons',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11),
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Expanded(
                child: _ForecastValue(
                  label: 'Corners · total estimé',
                  value: forecast.expectedCorners?.toStringAsFixed(1) ?? '—',
                  detail: forecast.overNineAndHalfCornersProbability == null
                      ? 'historique manquant'
                      : 'Plus de 9,5 · ${_percent(forecast.overNineAndHalfCornersProbability!)}',
                ),
              ),
              Expanded(
                child: _ForecastValue(
                  label: 'Cartons · total estimé',
                  value: forecast.expectedCards?.toStringAsFixed(1) ?? '—',
                  detail: forecast.expectedCards == null
                      ? 'historique manquant'
                      : 'jaunes + rouges',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Center(
            child: Text(
              'Valeurs (EV)',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11),
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Non calculées : aucune cote bookmaker synchronisée. '
            'La formule EV = (probabilité modèle × cote) − 1 nécessite une cote réelle.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, fontSize: 9),
          ),
          const SizedBox(height: 16),
          const Center(
            child: Text(
              '7 scores exacts les plus probables',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            runAlignment: WrapAlignment.center,
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final score in forecast.exactScores)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    '${score.homeGoals}-${score.awayGoals} · '
                    '${_percent(score.probability)}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Probabilités joueurs',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
          ),
          const SizedBox(height: 5),
          if (forecast.topScorers.isEmpty &&
              forecast.topAssisters.isEmpty &&
              forecast.mostDecisive == null)
            Text(
              forecast.playerDataError == null
                  ? 'Indices indisponibles : aucun box-score joueur lié à ces équipes. '
                        'Déploie highlightly-sync, puis lance son mode player_stats_backfill.'
                  : 'Indices indisponibles : ${forecast.playerDataError}',
              style: TextStyle(color: AppColors.muted, fontSize: 11),
            )
          else ...[
            if (forecast.topScorers.isNotEmpty) ...[
              const SizedBox(height: 7),
              const Text(
                'Buteurs possibles · probabilité de marquer au moins 1 but',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11),
              ),
              for (final entry in forecast.topScorers.asMap().entries)
                _PlayerProbabilityRow(
                  rank: entry.key + 1,
                  player: entry.value,
                  probability: entry.value.scoringProbability,
                  estimatedMinute: entry.value.estimatedGoalMinute,
                  minuteIsObserved: entry.value.goalMinuteIsObserved,
                  isScorer: true,
                ),
            ],
            if (forecast.topAssisters.isNotEmpty) ...[
              const SizedBox(height: 7),
              const Text(
                '3 passeurs potentiels · au moins 1 passe décisive',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11),
              ),
              for (final entry in forecast.topAssisters.asMap().entries)
                _PlayerProbabilityRow(
                  rank: entry.key + 1,
                  player: entry.value,
                  probability: entry.value.assistProbability,
                  estimatedMinute: entry.value.estimatedAssistMinute,
                  minuteIsObserved: entry.value.assistMinuteIsObserved,
                  isScorer: false,
                ),
            ],
            _PlayerForecastRow(
              label: 'Indice du joueur le plus décisif',
              player: forecast.mostDecisive,
              value: forecast.mostDecisive == null
                  ? null
                  : '${forecast.mostDecisive!.decisiveIndex.toStringAsFixed(2)} '
                        'contributions attendues',
            ),
          ],
          const SizedBox(height: 12),
          Text(
            '${forecast.dataNote} Les tirs sans relevé historique sont '
            'approximés à 10 par but attendu. Les minutes moyennes sont '
            'estimées à partir des taux observés et du temps de jeu, pas '
            'd’événements horodatés. Probabilité buteur : loi de Poisson '
            'P(≥1) = 1 − e⁻λ, xG/90 pondéré avec buts/90, minutes observées, '
            'contexte équipe et H2H faiblement pondéré lorsqu’ils existent. '
            'Sans xG, les buts/90 sont lissés vers la moyenne du poste (prior '
            'équivalent à 3 matchs) et les tirs cadrés sont utilisés si fournis. '
            'Les λ joueurs sont réduits si leur somme dépasse 95% de λ équipe; '
            'les données limitées ne sont pas artificiellement gonflées. '
            'Modèle indicatif, compositions non confirmées.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 10,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  static String _percent(double value) => '${value.round()}%';

  static String _shotText(double? shots, bool derived) {
    final value = shots?.toStringAsFixed(1) ?? '—';
    return derived ? '≈ $value tirs · approx.' : '≈ $value tirs';
  }
}

class _ForecastValue extends StatelessWidget {
  const _ForecastValue({required this.label, required this.value, this.detail});

  final String label;
  final String value;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.green,
            fontSize: 16,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.muted, fontSize: 10),
        ),
        if (detail != null) ...[
          const SizedBox(height: 2),
          Text(
            detail!,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted, fontSize: 9),
          ),
        ],
      ],
    );
  }
}

class _PlayerProbabilityRow extends StatelessWidget {
  const _PlayerProbabilityRow({
    required this.rank,
    required this.player,
    required this.probability,
    required this.estimatedMinute,
    required this.minuteIsObserved,
    required this.isScorer,
  });

  final int rank;
  final PlayerForecast player;
  final double probability;
  final int estimatedMinute;
  final bool minuteIsObserved;
  final bool isScorer;

  @override
  Widget build(BuildContext context) {
    final minute = estimatedMinute == 1 ? '1re' : '${estimatedMinute}e';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$rank. ${player.name} · ${player.team}\n'
              'λ ${(isScorer ? player.expectedGoals : player.expectedAssists).toStringAsFixed(2)} · '
              '${player.appearances} matchs · '
              '${isScorer ? player.xgSamples : player.xaSamples} relevés '
              '${isScorer ? 'xG' : 'xA'}'
              '${player.appearances < 3 ? ' · petit échantillon' : ''}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 9, height: 1.3),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 128,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${_MatchForecastPanel._percent(probability)} · '
                  'P(≥1 ${isScorer ? 'but' : 'passe décisive'})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    color: AppColors.green,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '~$minute min · ${minuteIsObserved ? 'moy. observée' : 'estimée'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: const TextStyle(color: AppColors.muted, fontSize: 9),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayerForecastRow extends StatelessWidget {
  const _PlayerForecastRow({
    required this.label,
    required this.player,
    required this.value,
  });

  final String label;
  final PlayerForecast? player;
  final String? value;

  @override
  Widget build(BuildContext context) {
    if (player == null || value == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: AppColors.muted, fontSize: 10),
                ),
                Text(
                  '${player!.name} · ${player!.team}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${player!.basis}'
                  '${player!.expectedShots == null ? '' : ' · ≈ ${player!.expectedShots!.toStringAsFixed(1)} tirs'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.muted, fontSize: 9),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value!,
            textAlign: TextAlign.right,
            style: const TextStyle(
              color: AppColors.green,
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeadToHeadSummary {
  const _HeadToHeadSummary({
    required this.matchCount,
    required this.scorers,
    required this.assisters,
  });

  const _HeadToHeadSummary.empty()
    : matchCount = 0,
      scorers = const [],
      assisters = const [];

  final int matchCount;
  final List<_HeadToHeadPlayer> scorers;
  final List<_HeadToHeadPlayer> assisters;
}

class _HeadToHeadPlayer {
  _HeadToHeadPlayer({required this.name});

  final String name;
  int goals = 0;
  int assists = 0;
  int appearances = 0;
}

class _HeadToHeadPlayerRow extends StatelessWidget {
  const _HeadToHeadPlayerRow({required this.player, required this.isScorer});

  final _HeadToHeadPlayer player;
  final bool isScorer;

  @override
  Widget build(BuildContext context) {
    final contribution = isScorer ? player.goals : player.assists;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              player.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          Text(
            '$contribution · ${player.appearances} feuilles',
            style: const TextStyle(
              color: AppColors.green,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _TeamSeasonLeadersPanel extends StatelessWidget {
  const _TeamSeasonLeadersPanel({
    required this.teamName,
    required this.season,
    required this.competition,
    required this.leaders,
  });

  final String teamName;
  final String season;
  final String competition;
  final TeamSeasonPlayerLeaders leaders;

  @override
  Widget build(BuildContext context) {
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            teamName,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          Text(
            'Saison $season · $competition · ${leaders.matchCount} matchs avec feuilles',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted, fontSize: 10),
          ),
          if (leaders.scorers.isEmpty && leaders.assisters.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Aucune statistique joueur disponible sur cette période.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, fontSize: 11),
              ),
            )
          else ...[
            if (leaders.scorers.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text('Buteurs', textAlign: TextAlign.center),
              for (final player in leaders.scorers)
                _SeasonPlayerLeaderRow(player: player, isScorer: true),
            ],
            if (leaders.assisters.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text('Passeurs', textAlign: TextAlign.center),
              for (final player in leaders.assisters)
                _SeasonPlayerLeaderRow(player: player, isScorer: false),
            ],
          ],
        ],
      ),
    );
  }
}

class _SeasonPlayerLeaderRow extends StatelessWidget {
  const _SeasonPlayerLeaderRow({required this.player, required this.isScorer});

  final SeasonPlayerLeader player;
  final bool isScorer;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              player.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Text(
            '${isScorer ? player.goals : player.assists} · ${player.appearances} matchs',
            style: const TextStyle(
              color: AppColors.green,
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
