import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_colors.dart';
import '../widgets/common_widgets.dart';

class StatisticsPage extends StatefulWidget {
  const StatisticsPage({super.key, required this.client});

  final SupabaseClient client;

  @override
  State<StatisticsPage> createState() => _StatisticsPageState();
}

class _StatisticsPageState extends State<StatisticsPage> {
  static const _periods = ['Saison', '1re moitié', '2e moitié', 'Mois'];
  static const _monthNames = [
    'Janvier',
    'Février',
    'Mars',
    'Avril',
    'Mai',
    'Juin',
    'Juillet',
    'Août',
    'Septembre',
    'Octobre',
    'Novembre',
    'Décembre',
  ];

  late int _seasonYear;
  late int _month;
  String _period = 'Saison';
  late Future<_StatsSummary> _statsFuture;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _seasonYear = now.month >= 7 ? now.year : now.year - 1;
    _month = now.month;
    _statsFuture = _loadStats();
  }

  (DateTime, DateTime) _periodRange() {
    final seasonStart = DateTime(_seasonYear, 7, 1);
    final midSeason = DateTime(_seasonYear + 1, 1, 1);
    final seasonEnd = DateTime(_seasonYear + 1, 7, 1);
    if (_period == '1re moitié') return (seasonStart, midSeason);
    if (_period == '2e moitié') return (midSeason, seasonEnd);
    if (_period == 'Mois') {
      final year = _month >= 7 ? _seasonYear : _seasonYear + 1;
      return (DateTime(year, _month, 1), DateTime(year, _month + 1, 1));
    }
    return (seasonStart, seasonEnd);
  }

  Future<_StatsSummary> _loadStats() async {
    final (start, end) = _periodRange();
    const pageSize = 250;
    final rows = <dynamic>[];
    var offset = 0;

    while (true) {
      final page = await widget.client
          .from('matches')
          .select(
            'id,kickoff_at,status,home_score,away_score,'
            'competition:competitions(name),'
            'team_stats:team_match_stats(xg,shots,shots_on_target),'
            'player_stats:player_match_stats(goals,assists,minutes_played,'
            'player:players(full_name))',
          )
          .gte('kickoff_at', start.toUtc().toIso8601String())
          .lt('kickoff_at', end.toUtc().toIso8601String())
          .neq('status', 'cancelled')
          .order('kickoff_at')
          .range(offset, offset + pageSize - 1);
      rows.addAll(page);
      if (page.length < pageSize) break;
      offset += pageSize;
    }

    var finishedMatches = 0;
    var goals = 0;
    var totalXg = 0.0;
    var teamStatMatches = 0;
    var playerStatMatches = 0;
    final competitionCounts = <String, int>{};
    final players = <String, _PlayerSeasonStats>{};

    for (final rowValue in rows) {
      final row = Map<String, dynamic>.from(rowValue);
      final status = row['status'] as String? ?? '';
      final homeScore = row['home_score'] as num?;
      final awayScore = row['away_score'] as num?;
      if ((status == 'finished' || status == 'awarded') &&
          homeScore != null &&
          awayScore != null) {
        finishedMatches++;
        goals += homeScore.toInt() + awayScore.toInt();
      }

      final competition = row['competition'] as Map<String, dynamic>?;
      final competitionName = competition?['name'] as String? ?? 'Compétition';
      competitionCounts.update(
        competitionName,
        (count) => count + 1,
        ifAbsent: () => 1,
      );

      final teamStats = row['team_stats'] as List<dynamic>? ?? const [];
      if (teamStats.isNotEmpty) teamStatMatches++;
      for (final statValue in teamStats) {
        final stat = Map<String, dynamic>.from(statValue);
        final xg = stat['xg'];
        if (xg is num) totalXg += xg.toDouble();
      }

      final playerStats = row['player_stats'] as List<dynamic>? ?? const [];
      if (playerStats.isNotEmpty) playerStatMatches++;
      for (final statValue in playerStats) {
        final stat = Map<String, dynamic>.from(statValue);
        final player = stat['player'] as Map<String, dynamic>?;
        final name = player?['full_name'] as String?;
        if (name == null || name.isEmpty) continue;
        final aggregate = players.putIfAbsent(name, _PlayerSeasonStats.new);
        aggregate.goals += (stat['goals'] as num? ?? 0).toInt();
        aggregate.assists += (stat['assists'] as num? ?? 0).toInt();
        aggregate.minutes += (stat['minutes_played'] as num? ?? 0).toInt();
      }
    }

    final topPlayers = players.entries.toList()
      ..sort((a, b) {
        final goalCompare = b.value.goals.compareTo(a.value.goals);
        if (goalCompare != 0) return goalCompare;
        return b.value.assists.compareTo(a.value.assists);
      });
    final competitions = competitionCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return _StatsSummary(
      matchCount: rows.length,
      finishedMatches: finishedMatches,
      goals: goals,
      totalXg: totalXg,
      teamStatMatches: teamStatMatches,
      playerStatMatches: playerStatMatches,
      topPlayers: topPlayers.take(10).toList(),
      competitions: competitions.take(8).toList(),
    );
  }

  void _refresh({String? period, int? seasonYear, int? month}) {
    setState(() {
      if (period != null) _period = period;
      if (seasonYear != null) _seasonYear = seasonYear;
      if (month != null) _month = month;
      _statsFuture = _loadStats();
    });
  }

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      children: [
        const PageHeading(
          eyebrow: 'DONNÉES DE MATCH',
          title: 'Les chiffres.',
          subtitle: 'Les statistiques synchronisées pour la période choisie.',
        ),
        const SizedBox(height: 18),
        FilterChips(
          values: _periods,
          selected: _period,
          onSelected: (period) => _refresh(period: period),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            DropdownButton<int>(
              value: _seasonYear,
              underline: const SizedBox.shrink(),
              items: [
                for (
                  var year = DateTime.now().year;
                  year >= DateTime.now().year - 3;
                  year--
                )
                  DropdownMenuItem(
                    value: year,
                    child: Text('$year/${(year + 1).toString().substring(2)}'),
                  ),
              ],
              onChanged: (year) {
                if (year != null) _refresh(seasonYear: year);
              },
            ),
            if (_period == 'Mois')
              DropdownButton<int>(
                value: _month,
                underline: const SizedBox.shrink(),
                items: [
                  for (var month = 1; month <= 12; month++)
                    DropdownMenuItem(
                      value: month,
                      child: Text(_monthNames[month - 1]),
                    ),
                ],
                onChanged: (month) {
                  if (month != null) _refresh(month: month);
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        FutureBuilder<_StatsSummary>(
          future: _statsFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(28),
                  child: CircularProgressIndicator(color: AppColors.green),
                ),
              );
            }
            if (snapshot.hasError) {
              return EmptyState(
                icon: Icons.cloud_off_rounded,
                title: 'Impossible de charger les statistiques',
                description: '${snapshot.error}',
              );
            }

            final summary = snapshot.data!;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    StatCard(
                      label: 'Matchs terminés',
                      value: '${summary.finishedMatches}',
                      icon: Icons.sports_soccer_rounded,
                    ),
                    StatCard(
                      label: 'Buts enregistrés',
                      value: '${summary.goals}',
                      icon: Icons.sports_score_rounded,
                    ),
                    StatCard(
                      label: 'xG équipes',
                      value: summary.totalXg.toStringAsFixed(2),
                      icon: Icons.insights_rounded,
                    ),
                    StatCard(
                      label: 'Matchs avec stats joueurs',
                      value: '${summary.playerStatMatches}',
                      icon: Icons.groups_rounded,
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Panel(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Données disponibles pour ${summary.matchCount} matchs. '
                    'Stats d’équipe : ${summary.teamStatMatches} matchs · '
                    'stats individuelles : ${summary.playerStatMatches} matchs.',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const SectionHeading(title: 'Meilleurs buteurs synchronisés'),
                const SizedBox(height: 10),
                if (summary.topPlayers.isEmpty)
                  const EmptyState(
                    icon: Icons.person_search_rounded,
                    title: 'Pas encore de statistiques joueurs',
                    description:
                        'Les fiches individuelles apparaîtront après la synchronisation des matchs terminés.',
                  )
                else
                  Panel(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Column(
                      children: [
                        for (
                          var index = 0;
                          index < summary.topPlayers.length;
                          index++
                        )
                          _PlayerStatRow(
                            rank: index + 1,
                            name: summary.topPlayers[index].key,
                            goals: summary.topPlayers[index].value.goals,
                            assists: summary.topPlayers[index].value.assists,
                            minutes: summary.topPlayers[index].value.minutes,
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 20),
                const SectionHeading(title: 'Compétitions présentes'),
                const SizedBox(height: 10),
                if (summary.competitions.isEmpty)
                  const Text(
                    'Aucune compétition dans cette période.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  )
                else
                  for (final competition in summary.competitions)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Panel(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        child: Row(
                          children: [
                            Expanded(child: Text(competition.key)),
                            Text(
                              '${competition.value} matchs',
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _StatsSummary {
  const _StatsSummary({
    required this.matchCount,
    required this.finishedMatches,
    required this.goals,
    required this.totalXg,
    required this.teamStatMatches,
    required this.playerStatMatches,
    required this.topPlayers,
    required this.competitions,
  });

  final int matchCount;
  final int finishedMatches;
  final int goals;
  final double totalXg;
  final int teamStatMatches;
  final int playerStatMatches;
  final List<MapEntry<String, _PlayerSeasonStats>> topPlayers;
  final List<MapEntry<String, int>> competitions;
}

class _PlayerSeasonStats {
  int goals = 0;
  int assists = 0;
  int minutes = 0;
}

class _PlayerStatRow extends StatelessWidget {
  const _PlayerStatRow({
    required this.rank,
    required this.name,
    required this.goals,
    required this.assists,
    required this.minutes,
  });

  final int rank;
  final String name;
  final int goals;
  final int assists;
  final int minutes;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          SizedBox(
            width: 25,
            child: Text(
              '$rank',
              style: const TextStyle(
                color: AppColors.green,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
            ),
          ),
          Text(
            '$goals buts · $assists passes · $minutes′',
            style: const TextStyle(color: AppColors.muted, fontSize: 10),
          ),
        ],
      ),
    );
  }
}
