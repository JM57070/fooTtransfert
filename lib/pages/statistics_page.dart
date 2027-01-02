import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../navigation/route_names.dart';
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
  String? _selectedCompetition;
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
            'competition:competitions(id,name),'
            'team_stats:team_match_stats(xg,shots,shots_on_target),'
            'player_stats:player_match_stats(goals,assists,minutes_played,raw_stats,'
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

    final competitionCounts = <String, int>{};
    final competitionIds = <String, String>{};
    for (final rowValue in rows) {
      final row = Map<String, dynamic>.from(rowValue);
      final competition = row['competition'] as Map<String, dynamic>?;
      final name = competition?['name'] as String? ?? 'Compétition';
      competitionCounts.update(name, (count) => count + 1, ifAbsent: () => 1);
    }
    final scopedRows = _selectedCompetition == null
        ? rows
        : rows.where((rowValue) {
            final row = Map<String, dynamic>.from(rowValue);
            final competition = row['competition'] as Map<String, dynamic>?;
            return (competition?['name'] as String? ?? 'Compétition') ==
                _selectedCompetition;
          }).toList();
    for (final rowValue in scopedRows) {
      final row = Map<String, dynamic>.from(rowValue);
      final competition = row['competition'] as Map<String, dynamic>?;
      final name = competition?['name'] as String? ?? 'Compétition';
      final competitionId = competition?['id'] as String?;
      if (competitionId != null) {
        competitionIds.update(
          name,
          (current) => current == competitionId ? current : '',
          ifAbsent: () => competitionId,
        );
      }
    }

    var finishedMatches = 0;
    var goals = 0;
    var totalXg = 0.0;
    var teamStatMatches = 0;
    var playerStatMatches = 0;
    final players = <String, _PlayerSeasonStats>{};
    final recentMatchIds = scopedRows
        .map((rowValue) => Map<String, dynamic>.from(rowValue))
        .where((row) => row['status'] == 'finished')
        .toList()
        .reversed
        .take(5)
        .map((row) => row['id'] as String?)
        .whereType<String>()
        .toSet();

    for (final rowValue in scopedRows) {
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

      final teamStats = row['team_stats'] as List<dynamic>? ?? const [];
      if (teamStats.isNotEmpty) teamStatMatches++;
      for (final statValue in teamStats) {
        final stat = Map<String, dynamic>.from(statValue);
        final xg = stat['xg'];
        if (xg is num) totalXg += xg.toDouble();
      }

      final playerStats = row['player_stats'] as List<dynamic>? ?? const [];
      if (playerStats.isNotEmpty) playerStatMatches++;
      if (status != 'finished') continue;
      for (final statValue in playerStats) {
        final stat = Map<String, dynamic>.from(statValue);
        final player = stat['player'] as Map<String, dynamic>?;
        final name = player?['full_name'] as String?;
        if (name == null || name.isEmpty) continue;
        final aggregate = players.putIfAbsent(name, _PlayerSeasonStats.new);
        final goals = (stat['goals'] as num? ?? 0).toInt();
        final assists = (stat['assists'] as num? ?? 0).toInt();
        final minutes = (stat['minutes_played'] as num? ?? 0).toInt();
        aggregate.goals += goals;
        aggregate.assists += assists;
        aggregate.minutes += minutes;
        if (minutes > 0) aggregate.appearances++;
        if (recentMatchIds.contains(row['id'])) {
          aggregate.recentGoals += goals;
          aggregate.recentAssists += assists;
        }
        final rawStats = stat['raw_stats'] as Map<String, dynamic>? ?? const {};
        aggregate.xg += _rawStatValue(rawStats, const [
          'expectedGoals',
          'expected_goals',
          'expected goals',
          'xG',
          'xg',
        ]);
        aggregate.xa += _rawStatValue(rawStats, const [
          'expectedAssists',
          'expected_assists',
          'expected assists',
          'xA',
          'xa',
        ]);
      }
    }

    final seasonPlayers = players.entries
        .where((entry) => entry.value.appearances >= 2)
        .toList();
    final topScorers = [...seasonPlayers]
      ..sort((a, b) {
        final goalCompare = b.value.goals.compareTo(a.value.goals);
        if (goalCompare != 0) return goalCompare;
        return b.value.assists.compareTo(a.value.assists);
      });
    final topAssisters = [...seasonPlayers]
      ..sort((a, b) {
        final assistCompare = b.value.assists.compareTo(a.value.assists);
        if (assistCompare != 0) return assistCompare;
        return b.value.goals.compareTo(a.value.goals);
      });
    final potentialScorers = seasonPlayers
        .where(
          (entry) =>
              entry.value.minutes >= 180 &&
              (entry.value.xg > 0 || entry.value.goals > 0),
        )
        .toList()
      ..sort(
        (a, b) => b.value.scorerPotential.compareTo(a.value.scorerPotential),
      );
    final potentialAssisters = seasonPlayers
        .where(
          (entry) =>
              entry.value.minutes >= 180 &&
              (entry.value.xa > 0 || entry.value.assists > 0),
        )
        .toList()
      ..sort(
        (a, b) => b.value.assistPotential.compareTo(a.value.assistPotential),
      );
    final competitions = competitionCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return _StatsSummary(
      matchCount: scopedRows.length,
      finishedMatches: finishedMatches,
      goals: goals,
      totalXg: totalXg,
      teamStatMatches: teamStatMatches,
      playerStatMatches: playerStatMatches,
      topScorers: topScorers.take(10).toList(),
      topAssisters: topAssisters.take(10).toList(),
      potentialScorers: potentialScorers.take(10).toList(),
      potentialAssisters: potentialAssisters.take(10).toList(),
      competitions: competitions,
      competitionIds: {
        for (final entry in competitionIds.entries)
          if (entry.value.isNotEmpty) entry.key: entry.value,
      },
    );
  }

  Future<List<Map<String, dynamic>>> _loadStandings(
    String competitionId,
  ) async {
    final rows = await widget.client
        .from('league_standings')
        .select(
          'group_name,position,points,games,wins,draws,losses,goals_for,'
          'goals_against,team:teams(id,name,short_name)',
        )
        .eq('competition_id', competitionId)
        .eq('season', _seasonYear)
        .order('group_name', ascending: true)
        .order('position', ascending: true);
    final standings = rows.map((row) => Map<String, dynamic>.from(row)).toList()
      ..sort((left, right) {
        final groupCompare = (left['group_name'] as String? ?? '').compareTo(
          right['group_name'] as String? ?? '',
        );
        if (groupCompare != 0) return groupCompare;
        return ((left['position'] as num?)?.toInt() ?? 9999).compareTo(
          (right['position'] as num?)?.toInt() ?? 9999,
        );
      });
    return standings;
  }

  void _refresh({String? period, int? seasonYear, int? month}) {
    setState(() {
      if (period != null) _period = period;
      if (seasonYear != null) _seasonYear = seasonYear;
      if (month != null) _month = month;
      _statsFuture = _loadStats();
    });
  }

  void _selectCompetition(String name) {
    setState(() {
      _selectedCompetition = _selectedCompetition == name ? null : name;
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
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => _refresh(),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Actualiser'),
          ),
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
                    'stats individuelles : ${summary.playerStatMatches} matchs. '
                    'Les statistiques détaillées ne couvrent que les matchs dont la fiche a été synchronisée : '
                    'les chiffres ne représentent pas toute la saison tant que la collecte n’est pas complète.',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                _seasonLeaderSection(
                  'Buteurs de la saison',
                  summary.topScorers,
                ),
                const SizedBox(height: 16),
                _seasonLeaderSection(
                  'Passeurs de la saison',
                  summary.topAssisters,
                ),
                const SizedBox(height: 16),
                _potentialLeaderSection(
                  'Buteurs potentiels',
                  summary.potentialScorers,
                  (entry) => entry.value.scorerPotential,
                  (entry) =>
                      'xG ${entry.value.xg.toStringAsFixed(2)} · '
                      '${entry.value.recentGoals} buts sur les 5 dernières feuilles',
                ),
                const SizedBox(height: 16),
                _potentialLeaderSection(
                  'Passeurs potentiels',
                  summary.potentialAssisters,
                  (entry) => entry.value.assistPotential,
                  (entry) =>
                      'xA ${entry.value.xa.toStringAsFixed(2)} · '
                      '${entry.value.recentAssists} passes sur les 5 dernières feuilles',
                ),
                const SizedBox(height: 20),
                const SectionHeading(title: 'Filtrer par compétition'),
                if (_selectedCompetition != null)
                  TextButton.icon(
                    onPressed: () => _selectCompetition(_selectedCompetition!),
                    icon: const Icon(Icons.clear_rounded),
                    label: Text(
                      'Filtre : $_selectedCompetition · Tout afficher',
                    ),
                  ),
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
                      child: InkWell(
                        onTap: () => _selectCompetition(competition.key),
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: _selectedCompetition == competition.key
                                  ? AppColors.green
                                  : AppColors.border,
                            ),
                          ),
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
                              const SizedBox(width: 8),
                              Icon(
                                _selectedCompetition == competition.key
                                    ? Icons.check_circle_rounded
                                    : Icons.chevron_right_rounded,
                                color: _selectedCompetition == competition.key
                                    ? AppColors.green
                                    : AppColors.muted,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                if (_selectedCompetition != null &&
                    summary.competitionIds[_selectedCompetition] != null) ...[
                  const SizedBox(height: 20),
                  SectionHeading(
                    title: 'Classement général · $_selectedCompetition',
                  ),
                  const SizedBox(height: 10),
                  FutureBuilder<List<Map<String, dynamic>>>(
                    future: _loadStandings(
                      summary.competitionIds[_selectedCompetition]!,
                    ),
                    builder: (context, standingsSnapshot) {
                      if (standingsSnapshot.connectionState ==
                          ConnectionState.waiting) {
                        return const Center(
                          child: CircularProgressIndicator(
                            color: AppColors.green,
                          ),
                        );
                      }
                      if (standingsSnapshot.hasError) {
                        return EmptyState(
                          icon: Icons.cloud_off_rounded,
                          title: 'Classement indisponible',
                          description: '${standingsSnapshot.error}',
                        );
                      }
                      final rows = standingsSnapshot.data ?? const [];
                      if (rows.isEmpty) {
                        return const EmptyState(
                          icon: Icons.leaderboard_rounded,
                          title: 'Classement pas encore synchronisé',
                          description:
                              'Relance la synchronisation des classements pour cette compétition.',
                        );
                      }
                      return _StandingsTable(
                        rows: rows,
                        client: widget.client,
                      );
                    },
                  ),
                ],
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
    required this.topScorers,
    required this.topAssisters,
    required this.potentialScorers,
    required this.potentialAssisters,
    required this.competitions,
    required this.competitionIds,
  });

  final int matchCount;
  final int finishedMatches;
  final int goals;
  final double totalXg;
  final int teamStatMatches;
  final int playerStatMatches;
  final List<MapEntry<String, _PlayerSeasonStats>> topScorers;
  final List<MapEntry<String, _PlayerSeasonStats>> topAssisters;
  final List<MapEntry<String, _PlayerSeasonStats>> potentialScorers;
  final List<MapEntry<String, _PlayerSeasonStats>> potentialAssisters;
  final List<MapEntry<String, int>> competitions;
  final Map<String, String> competitionIds;
}

class _StandingsTable extends StatelessWidget {
  const _StandingsTable({required this.rows, required this.client});

  final List<Map<String, dynamic>> rows;
  final SupabaseClient client;

  @override
  Widget build(BuildContext context) {
    int number(Map<String, dynamic> row, String key) =>
        (row[key] as num?)?.toInt() ?? 0;

    return Panel(
      padding: const EdgeInsets.all(8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowHeight: 38,
          dataRowMinHeight: 40,
          dataRowMaxHeight: 48,
          columnSpacing: 18,
          columns: const [
            DataColumn(label: Text('#')),
            DataColumn(label: Text('Équipe')),
            DataColumn(label: Text('Pts')),
            DataColumn(label: Text('J')),
            DataColumn(label: Text('V')),
            DataColumn(label: Text('N')),
            DataColumn(label: Text('D')),
            DataColumn(label: Text('BP')),
            DataColumn(label: Text('BC')),
            DataColumn(label: Text('+/-')),
          ],
          rows: rows.map((row) {
            final team = row['team'] as Map<String, dynamic>?;
            final scored = number(row, 'goals_for');
            final conceded = number(row, 'goals_against');
            final teamId = team?['id'] as String?;
            return DataRow(
              cells: [
                DataCell(Text('${number(row, 'position')}')),
                DataCell(
                  InkWell(
                    onTap: teamId == null
                        ? null
                        : () => openTeamDetails(context, teamId),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        team?['short_name'] as String? ??
                            team?['name'] as String? ??
                            'Équipe',
                        style: TextStyle(
                          color: teamId == null
                              ? AppColors.white
                              : AppColors.green,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
                DataCell(Text('${number(row, 'points')}')),
                DataCell(Text('${number(row, 'games')}')),
                DataCell(Text('${number(row, 'wins')}')),
                DataCell(Text('${number(row, 'draws')}')),
                DataCell(Text('${number(row, 'losses')}')),
                DataCell(Text('$scored')),
                DataCell(Text('$conceded')),
                DataCell(Text('${scored - conceded}')),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _PlayerSeasonStats {
  int goals = 0;
  int assists = 0;
  int minutes = 0;
  int appearances = 0;
  int recentGoals = 0;
  int recentAssists = 0;
  double xg = 0;
  double xa = 0;

  double get scorerPotential =>
      (xg > 0 ? xg : goals.toDouble()) / minutes * 90 +
      recentGoals.clamp(0, 5).toDouble() * 0.1;

  double get assistPotential =>
      (xa > 0 ? xa : assists.toDouble()) / minutes * 90 +
      recentAssists.clamp(0, 5).toDouble() * 0.1;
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

Widget _seasonLeaderSection(
  String title,
  List<MapEntry<String, _PlayerSeasonStats>> players,
) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SectionHeading(title: title),
      const SizedBox(height: 8),
      if (players.isEmpty)
        const Panel(
          child: Text(
            'Classement indisponible : il faut au moins deux feuilles de match '
            'synchronisées par joueur pour établir un total de saison.',
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        )
      else
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(
            children: [
              for (var index = 0; index < players.length; index++)
                _PlayerStatRow(
                  rank: index + 1,
                  name: players[index].key,
                  goals: players[index].value.goals,
                  assists: players[index].value.assists,
                  minutes: players[index].value.minutes,
                ),
            ],
          ),
        ),
    ],
  );
}

Widget _potentialLeaderSection(
  String title,
  List<MapEntry<String, _PlayerSeasonStats>> players,
  double Function(MapEntry<String, _PlayerSeasonStats>) score,
  String Function(MapEntry<String, _PlayerSeasonStats>) detail,
) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SectionHeading(title: title),
      const SizedBox(height: 8),
      if (players.isEmpty)
        const Panel(
          child: Text(
            'Données insuffisantes : xG/xA ou statistiques de saison et minutes '
            'de jeu ne sont pas encore synchronisés.',
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        )
      else
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(
            children: [
              for (var index = 0; index < players.length; index++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 25,
                        child: Text(
                          '${index + 1}',
                          style: const TextStyle(
                            color: AppColors.green,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              players[index].key,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                            Text(
                              detail(players[index]),
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        score(players[index]).toStringAsFixed(2),
                        style: const TextStyle(
                          color: AppColors.green,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
    ],
  );
}

double _rawStatValue(Map<String, dynamic> stats, List<String> keys) {
  for (final key in keys) {
    final value = stats[key];
    if (value is num) return value.toDouble();
    if (value is String) {
      final parsed = double.tryParse(value);
      if (parsed != null) return parsed;
    }
  }
  return 0;
}
