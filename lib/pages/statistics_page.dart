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

  Future<List<dynamic>> _loadMatchRows(DateTime start, DateTime end) async {
    const pageSize = 250;
    final rows = <dynamic>[];
    var offset = 0;
    while (true) {
      final page = await widget.client
          .from('matches')
          .select(
            'id,kickoff_at,status,home_score,away_score,'
            'home_team_id,away_team_id,'
            'home_team:teams!matches_home_team_id_fkey(id,name,short_name),'
            'away_team:teams!matches_away_team_id_fkey(id,name,short_name),'
            'competition:competitions(id,name),'
            'team_stats:team_match_stats(team_id,possession,shots,shots_on_target,xg,raw_stats),'
            'player_stats:player_match_stats(player_id,team_id,goals,assists,minutes_played,raw_stats,'
            'player:players(full_name,position))',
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
    return rows;
  }

  Future<_StatsSummary> _loadStats() async {
    final (periodStart, periodEnd) = _periodRange();
    final seasonStart = DateTime(_seasonYear, 7, 1);
    final seasonEnd = DateTime(_seasonYear + 1, 7, 1);
    final seasonRowsFuture = _loadMatchRows(seasonStart, seasonEnd);
    final periodRowsFuture = _period == 'Saison'
        ? seasonRowsFuture
        : _loadMatchRows(periodStart, periodEnd);
    final loadedRows = await Future.wait([seasonRowsFuture, periodRowsFuture]);
    final seasonRows = loadedRows[0];
    final rows = loadedRows[1];

    final competitionCounts = <String, int>{};
    final competitionIds = <String, String>{};
    for (final rowValue in seasonRows) {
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
    final seasonScopedRows = _selectedCompetition == null
        ? seasonRows
        : seasonRows.where((rowValue) {
            final row = Map<String, dynamic>.from(rowValue);
            final competition = row['competition'] as Map<String, dynamic>?;
            return (competition?['name'] as String? ?? 'Compétition') ==
                _selectedCompetition;
          }).toList();
    for (final rowValue in seasonScopedRows) {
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
    final teamSeasonStats = _aggregateTeamSeasonStats(seasonScopedRows);
    final recentMatchIds = seasonScopedRows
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
    }

    for (final rowValue in seasonScopedRows) {
      final row = Map<String, dynamic>.from(rowValue);
      if (row['status'] != 'finished') continue;
      final playerStats = row['player_stats'] as List<dynamic>? ?? const [];
      for (final statValue in playerStats) {
        final stat = Map<String, dynamic>.from(statValue);
        final player = stat['player'] as Map<String, dynamic>?;
        final name = player?['full_name'] as String?;
        if (name == null || name.isEmpty) continue;
        final aggregate = players.putIfAbsent(name, _PlayerSeasonStats.new);
        aggregate.position =
            player?['position'] as String? ?? aggregate.position;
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
        aggregate.position =
            player?['position'] as String? ??
            rawStats['position'] as String? ??
            aggregate.position;
        aggregate.saves += _rawStatValue(rawStats, const [
          'saves',
          'saves made',
          'savesMade',
          'goalkeeper saves',
          'goalkeeperSaves',
        ]).round();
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
        aggregate.keyPasses += _rawStatValue(rawStats, const [
          'keyPasses',
          'key_passes',
          'key passes',
        ]);
      }
    }

    final seasonPlayers = players.entries
        .where(
          (entry) =>
              entry.value.appearances > 0 ||
              entry.value.goals > 0 ||
              entry.value.assists > 0 ||
              entry.value.saves > 0,
        )
        .toList();
    final scorerCandidates = seasonPlayers.toList()
      ..sort((a, b) {
        final goalCompare = b.value.goals.compareTo(a.value.goals);
        if (goalCompare != 0) return goalCompare;
        final assistCompare = b.value.assists.compareTo(a.value.assists);
        if (assistCompare != 0) return assistCompare;
        return b.value.minutes.compareTo(a.value.minutes);
      });
    final positiveScorers = scorerCandidates
        .where((entry) => entry.value.goals > 0)
        .toList();
    final topScorers = positiveScorers.length >= 3
        ? positiveScorers
        : scorerCandidates.take(3).toList();
    final assisterCandidates = seasonPlayers.toList()
      ..sort((a, b) {
        final assistCompare = b.value.assists.compareTo(a.value.assists);
        if (assistCompare != 0) return assistCompare;
        final goalCompare = b.value.goals.compareTo(a.value.goals);
        if (goalCompare != 0) return goalCompare;
        return b.value.minutes.compareTo(a.value.minutes);
      });
    final positiveAssisters = assisterCandidates
        .where((entry) => entry.value.assists > 0)
        .toList();
    final topAssisters = positiveAssisters.length >= 3
        ? positiveAssisters
        : assisterCandidates.take(3).toList();
    final topGoalkeepers =
        seasonPlayers
            .where(
              (entry) =>
                  _isGoalkeeper(entry.value.position) && entry.value.saves > 0,
            )
            .toList()
          ..sort((a, b) => b.value.saves.compareTo(a.value.saves));
    final potentialScorers =
        seasonPlayers
            .where(
              (entry) =>
                  entry.value.minutes >= 45 &&
                  (entry.value.xg > 0 || entry.value.goals > 0),
            )
            .toList()
          ..sort(
            (a, b) =>
                b.value.scorerPotential.compareTo(a.value.scorerPotential),
          );
    final potentialAssisters =
        seasonPlayers
            .where(
              (entry) =>
                  entry.value.minutes >= 45 &&
                  (entry.value.xa > 0 ||
                      entry.value.assists > 0 ||
                      entry.value.keyPasses > 0),
            )
            .toList()
          ..sort(
            (a, b) =>
                b.value.assistPotential.compareTo(a.value.assistPotential),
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
      topGoalkeepers: topGoalkeepers.take(10).toList(),
      potentialScorers: potentialScorers.take(10).toList(),
      potentialAssisters: potentialAssisters.take(10).toList(),
      competitions: competitions,
      competitionIds: {
        for (final entry in competitionIds.entries)
          if (entry.value.isNotEmpty) entry.key: entry.value,
      },
      teamSeasonStats: teamSeasonStats.values.toList()
        ..sort((left, right) {
          final pointsCompare = right.points.compareTo(left.points);
          if (pointsCompare != 0) return pointsCompare;
          final goalDifferenceCompare = right.goalDifference.compareTo(
            left.goalDifference,
          );
          if (goalDifferenceCompare != 0) return goalDifferenceCompare;
          return right.goalsFor.compareTo(left.goalsFor);
        }),
    );
  }

  Map<String, _TeamSeasonStats> _aggregateTeamSeasonStats(
    List<dynamic> matchRows,
  ) {
    final totals = <String, _TeamSeasonStats>{};
    for (final rowValue in matchRows) {
      final row = Map<String, dynamic>.from(rowValue);
      if (row['status'] != 'finished' && row['status'] != 'awarded') continue;
      final homeScore = row['home_score'] as num?;
      final awayScore = row['away_score'] as num?;
      final homeId = row['home_team_id'] as String?;
      final awayId = row['away_team_id'] as String?;
      if (homeScore == null ||
          awayScore == null ||
          homeId == null ||
          awayId == null) {
        continue;
      }
      final homeTeam = row['home_team'] as Map<String, dynamic>?;
      final awayTeam = row['away_team'] as Map<String, dynamic>?;
      final home = totals.putIfAbsent(
        homeId,
        () => _TeamSeasonStats(
          id: homeId,
          name:
              homeTeam?['short_name'] as String? ??
              homeTeam?['name'] as String? ??
              'Équipe',
        ),
      );
      final away = totals.putIfAbsent(
        awayId,
        () => _TeamSeasonStats(
          id: awayId,
          name:
              awayTeam?['short_name'] as String? ??
              awayTeam?['name'] as String? ??
              'Équipe',
        ),
      );
      home.record(homeScore.toInt(), awayScore.toInt());
      away.record(awayScore.toInt(), homeScore.toInt());

      final teamStats = row['team_stats'] as List<dynamic>? ?? const [];
      for (final statValue in teamStats) {
        final stat = Map<String, dynamic>.from(statValue);
        final teamId = stat['team_id'] as String?;
        final team = teamId == homeId
            ? home
            : teamId == awayId
            ? away
            : null;
        team?.addStatistics(stat);
      }
    }
    return totals;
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
      if (seasonYear != null) {
        _seasonYear = seasonYear;
        _selectedCompetition = null;
      }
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
            final seasonLabel =
                '$_seasonYear/${(_seasonYear + 1).toString().substring(2)}';
            final rankingCompetition =
                _selectedCompetition ??
                (summary.competitions.isEmpty
                    ? null
                    : summary.competitions.first.key);
            final rankingCompetitionId = rankingCompetition == null
                ? null
                : summary.competitionIds[rankingCompetition];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (rankingCompetition == null)
                  const EmptyState(
                    icon: Icons.leaderboard_rounded,
                    title: 'Aucun classement disponible',
                    description:
                        'Aucune compétition n’a de match enregistré pour cette saison.',
                  )
                else ...[
                  SectionHeading(
                    title: 'Classement général · $rankingCompetition',
                  ),
                  const SizedBox(height: 8),
                  if (rankingCompetitionId == null)
                    const EmptyState(
                      icon: Icons.leaderboard_rounded,
                      title: 'Classement indisponible',
                      description:
                          'Cette compétition n’est pas reliée à un classement synchronisé.',
                    )
                  else
                    FutureBuilder<List<Map<String, dynamic>>>(
                      future: _loadStandings(rankingCompetitionId),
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
                        return rows.isEmpty
                            ? const EmptyState(
                                icon: Icons.leaderboard_rounded,
                                title: 'Classement pas encore synchronisé',
                                description:
                                    'Relance la synchronisation des classements pour cette compétition.',
                              )
                            : _StandingsTable(
                                rows: rows,
                                client: widget.client,
                              );
                      },
                    ),
                  const SizedBox(height: 16),
                  SectionHeading(
                    title: 'Statistiques des équipes · $rankingCompetition',
                  ),
                  const SizedBox(height: 8),
                  if (summary.teamSeasonStats.isEmpty)
                    const EmptyState(
                      icon: Icons.bar_chart_rounded,
                      title: 'Aucune statistique d’équipe disponible',
                      description:
                          'Les statistiques s’afficheront après synchronisation des résultats de la compétition.',
                    )
                  else
                    _TeamSeasonStatsTable(rows: summary.teamSeasonStats),
                  const SizedBox(height: 20),
                ],
                const SectionHeading(title: 'Filtres de période'),
                const SizedBox(height: 8),
                FilterChips(
                  values: _periods,
                  selected: _period,
                  onSelected: (period) => _refresh(period: period),
                ),
                const SizedBox(height: 8),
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
                            child: Text(
                              '$year/${(year + 1).toString().substring(2)}',
                            ),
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
                    'les chiffres ne représentent pas toute la saison tant que la collecte n’est pas complète. '
                    'Les classements joueurs couvrent toute la saison $seasonLabel, indépendamment du filtre de période.',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ),
                if (summary.playerStatMatches == 0) ...[
                  const SizedBox(height: 8),
                  const Panel(
                    child: Text(
                      'Aucune feuille de match avec statistiques joueurs n’est disponible. '
                      'Après le déploiement de highlightly-sync, lance son mode '
                      'player_stats_backfill pour remplir les buteurs, passeurs et effectifs observés.',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                _seasonLeaderSection(
                  'Buteurs · saison $seasonLabel',
                  summary.topScorers,
                ),
                const SizedBox(height: 16),
                _seasonLeaderSection(
                  'Passeurs · saison $seasonLabel',
                  summary.topAssisters,
                ),
                const SizedBox(height: 16),
                _goalkeeperLeaderSection(summary.topGoalkeepers, seasonLabel),
                const SizedBox(height: 16),
                _potentialLeaderSection(
                  'Buteurs potentiels',
                  summary.potentialScorers,
                  (entry) => entry.value.scorerPotential,
                  (entry) =>
                      'xG ${entry.value.xg.toStringAsFixed(2)} · '
                      '${entry.value.recentGoals} buts récents · '
                      '${entry.value.appearances} matchs / ${entry.value.minutes} min',
                ),
                const SizedBox(height: 16),
                _potentialLeaderSection(
                  'Passeurs potentiels',
                  summary.potentialAssisters,
                  (entry) => entry.value.assistPotential,
                  (entry) =>
                      'xA ${entry.value.xa.toStringAsFixed(2)} · '
                      '${entry.value.keyPasses.toStringAsFixed(0)} passes clés · '
                      '${entry.value.recentAssists} passes récentes · '
                      '${entry.value.appearances} matchs / ${entry.value.minutes} min',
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
    required this.topGoalkeepers,
    required this.potentialScorers,
    required this.potentialAssisters,
    required this.competitions,
    required this.competitionIds,
    required this.teamSeasonStats,
  });

  final int matchCount;
  final int finishedMatches;
  final int goals;
  final double totalXg;
  final int teamStatMatches;
  final int playerStatMatches;
  final List<MapEntry<String, _PlayerSeasonStats>> topScorers;
  final List<MapEntry<String, _PlayerSeasonStats>> topAssisters;
  final List<MapEntry<String, _PlayerSeasonStats>> topGoalkeepers;
  final List<MapEntry<String, _PlayerSeasonStats>> potentialScorers;
  final List<MapEntry<String, _PlayerSeasonStats>> potentialAssisters;
  final List<MapEntry<String, int>> competitions;
  final Map<String, String> competitionIds;
  final List<_TeamSeasonStats> teamSeasonStats;
}

class _TeamSeasonStats {
  _TeamSeasonStats({required this.id, required this.name});

  final String id;
  final String name;
  int played = 0;
  int wins = 0;
  int draws = 0;
  int losses = 0;
  int goalsFor = 0;
  int goalsAgainst = 0;
  double xg = 0;
  int xgSamples = 0;
  double possession = 0;
  int possessionSamples = 0;
  double shots = 0;
  int shotsSamples = 0;
  double shotsOnTarget = 0;
  int shotsOnTargetSamples = 0;
  final Map<String, _TeamRawStat> extraStats = {};

  int get points => wins * 3 + draws;
  int get goalDifference => goalsFor - goalsAgainst;

  void record(int scored, int conceded) {
    played++;
    goalsFor += scored;
    goalsAgainst += conceded;
    if (scored > conceded) {
      wins++;
    } else if (scored == conceded) {
      draws++;
    } else {
      losses++;
    }
  }

  void addStatistics(Map<String, dynamic> stat) {
    final statXg = stat['xg'];
    if (statXg is num) {
      xg += statXg.toDouble();
      xgSamples++;
    }
    final statPossession = stat['possession'];
    if (statPossession is num) {
      possession += statPossession.toDouble();
      possessionSamples++;
    }
    final statShots = stat['shots'];
    if (statShots is num) {
      shots += statShots.toDouble();
      shotsSamples++;
    }
    final statShotsOnTarget = stat['shots_on_target'];
    if (statShotsOnTarget is num) {
      shotsOnTarget += statShotsOnTarget.toDouble();
      shotsOnTargetSamples++;
    }
    final rawStats = stat['raw_stats'];
    if (rawStats is! Map) return;
    const coreStatKeys = {
      'expectedgoals',
      'xg',
      'possession',
      'possessionpercent',
      'shots',
      'totalshots',
      'shotsontarget',
      'goals',
      'goalsscored',
      'goalsconceded',
      'goalsagainst',
    };
    for (final entry in rawStats.entries) {
      final label = entry.key.toString().trim();
      if (label.isEmpty) continue;
      final key = _normalizeStatKey(label);
      if (coreStatKeys.contains(key)) continue;
      final value = entry.value is num
          ? (entry.value as num).toDouble()
          : double.tryParse(
              entry.value?.toString().replaceAll('%', '').trim() ?? '',
            );
      if (value == null || !value.isFinite) continue;
      final metric = extraStats.putIfAbsent(
        key,
        () => _TeamRawStat(label: label),
      );
      metric.total += value;
      metric.samples++;
    }
  }

  String average(double total, int count) =>
      count == 0 ? '—' : (total / count).toStringAsFixed(1);
}

class _TeamRawStat {
  _TeamRawStat({required this.label});

  final String label;
  double total = 0;
  int samples = 0;

  String get average =>
      samples == 0 ? '—' : (total / samples).toStringAsFixed(1);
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

class _TeamSeasonStatsTable extends StatelessWidget {
  const _TeamSeasonStatsTable({required this.rows});

  final List<_TeamSeasonStats> rows;

  @override
  Widget build(BuildContext context) {
    final extraStatNames = <String, String>{};
    for (final team in rows) {
      for (final entry in team.extraStats.entries) {
        extraStatNames.putIfAbsent(entry.key, () => entry.value.label);
      }
    }
    final extraStatKeys = extraStatNames.keys.toList()..sort();
    return Panel(
      padding: const EdgeInsets.all(8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowHeight: 38,
          dataRowMinHeight: 40,
          dataRowMaxHeight: 48,
          columnSpacing: 18,
          columns: [
            const DataColumn(label: Text('Équipe')),
            const DataColumn(label: Text('J')),
            const DataColumn(label: Text('V-N-D')),
            const DataColumn(label: Text('BP/BC')),
            const DataColumn(label: Text('Pts')),
            const DataColumn(label: Text('xG/m')),
            const DataColumn(label: Text('Poss.')),
            const DataColumn(label: Text('Tirs')),
            const DataColumn(label: Text('Cadrés')),
            for (final key in extraStatKeys)
              DataColumn(label: Text(extraStatNames[key]!)),
          ],
          rows: rows.map((team) {
            return DataRow(
              cells: [
                DataCell(
                  InkWell(
                    onTap: () => openTeamDetails(context, team.id),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        team.name,
                        style: const TextStyle(
                          color: AppColors.green,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
                DataCell(Text('${team.played}')),
                DataCell(Text('${team.wins}-${team.draws}-${team.losses}')),
                DataCell(Text('${team.goalsFor}/${team.goalsAgainst}')),
                DataCell(Text('${team.points}')),
                DataCell(Text(team.average(team.xg, team.xgSamples))),
                DataCell(
                  Text(team.average(team.possession, team.possessionSamples)),
                ),
                DataCell(Text(team.average(team.shots, team.shotsSamples))),
                DataCell(
                  Text(
                    team.average(team.shotsOnTarget, team.shotsOnTargetSamples),
                  ),
                ),
                for (final key in extraStatKeys)
                  DataCell(Text(team.extraStats[key]?.average ?? '—')),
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
  int saves = 0;
  int minutes = 0;
  int appearances = 0;
  int recentGoals = 0;
  int recentAssists = 0;
  double xg = 0;
  double xa = 0;
  double keyPasses = 0;
  String position = '';

  double get _expectedMinutes =>
      appearances == 0 ? 90 : (minutes / appearances).clamp(1, 90).toDouble();

  double get scorerPotential {
    if (minutes <= 0) return 0;
    final goalsPer90 = goals / minutes * 90;
    final xgPer90 = xg / minutes * 90;
    final ratePer90 = xg > 0 ? xgPer90 * 0.65 + goalsPer90 * 0.35 : goalsPer90;
    return ratePer90 * _expectedMinutes / 90 +
        recentGoals.clamp(0, 5).toDouble() * 0.05;
  }

  double get assistPotential {
    if (minutes <= 0) return 0;
    final assistsPer90 = assists / minutes * 90;
    final xAper90 = xa / minutes * 90;
    final assistRatePer90 = xa > 0
        ? xAper90 * 0.7 + assistsPer90 * 0.3
        : assistsPer90;
    final keyPassesPer90 = keyPasses / minutes * 90;
    return (assistRatePer90 + keyPassesPer90 * 0.15) * _expectedMinutes / 90 +
        recentAssists.clamp(0, 5).toDouble() * 0.05;
  }
}

class _PlayerStatRow extends StatelessWidget {
  const _PlayerStatRow({
    required this.rank,
    required this.name,
    required this.goals,
    required this.assists,
    required this.appearances,
  });

  final int rank;
  final String name;
  final int goals;
  final int assists;
  final int appearances;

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
            '$goals buts · $assists pd · $appearances matchs',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.muted, fontSize: 10),
          ),
        ],
      ),
    );
  }
}

class _GoalkeeperStatRow extends StatelessWidget {
  const _GoalkeeperStatRow({
    required this.rank,
    required this.name,
    required this.saves,
    required this.appearances,
  });

  final int rank;
  final String name;
  final int saves;
  final int appearances;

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
            '$saves arrêts · $appearances matchs',
            style: const TextStyle(color: AppColors.muted, fontSize: 10),
          ),
        ],
      ),
    );
  }
}

bool _isGoalkeeper(String position) {
  final normalized = position.trim().toLowerCase();
  return normalized.contains('goalkeeper') ||
      normalized.contains('goal keeper') ||
      normalized == 'keeper' ||
      normalized == 'gk' ||
      normalized == 'g' ||
      normalized == 'goalie';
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
            'Aucune statistique joueur disponible pour cette catégorie sur cette période.',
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
                  appearances: players[index].value.appearances,
                ),
            ],
          ),
        ),
    ],
  );
}

Widget _goalkeeperLeaderSection(
  List<MapEntry<String, _PlayerSeasonStats>> goalkeepers,
  String season,
) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SectionHeading(title: 'Arrêts des gardiens · saison $season'),
      const SizedBox(height: 8),
      if (goalkeepers.isEmpty)
        const Panel(
          child: Text(
            'Aucun total d’arrêts synchronisé pour les gardiens sur cette période.',
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        )
      else
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(
            children: [
              for (var index = 0; index < goalkeepers.length; index++)
                _GoalkeeperStatRow(
                  rank: index + 1,
                  name: goalkeepers[index].key,
                  saves: goalkeepers[index].value.saves,
                  appearances: goalkeepers[index].value.appearances,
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
                        'Indice ${score(players[index]).toStringAsFixed(2)}',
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
  final normalizedKeys = keys.map(_normalizeStatKey).toSet();
  for (final entry in stats.entries) {
    if (!normalizedKeys.contains(_normalizeStatKey(entry.key))) continue;
    if (entry.value is num) return (entry.value as num).toDouble();
    if (entry.value is String) {
      final parsed = double.tryParse(entry.value as String);
      if (parsed != null) return parsed;
    }
  }
  return 0;
}

String _normalizeStatKey(String key) =>
    key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
