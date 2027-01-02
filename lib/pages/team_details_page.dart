import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/match.dart';
import '../navigation/route_names.dart';
import '../theme/app_colors.dart';
import '../utils/football_formatters.dart';
import '../widgets/common_widgets.dart';
import '../widgets/match_card.dart';

class TeamDetailsPage extends StatefulWidget {
  const TeamDetailsPage({
    super.key,
    required this.client,
    required this.teamId,
  });

  final SupabaseClient client;
  final String teamId;

  @override
  State<TeamDetailsPage> createState() => _TeamDetailsPageState();
}

class _TeamDetailsPageState extends State<TeamDetailsPage> {
  late final Future<Map<String, dynamic>?> _teamFuture = _loadTeam();
  int? _selectedSeasonYear = DateTime.now().month >= 7
      ? DateTime.now().year
      : DateTime.now().year - 1;
  String? _selectedCompetitionId;

  Future<Map<String, dynamic>?> _loadTeam() async {
    Map<String, dynamic>? team;
    try {
      final row = await widget.client
          .from('teams')
          .select(
            'id,external_id,name,short_name,logo_url,stadium,city,coach,president',
          )
          .eq('id', widget.teamId)
          .maybeSingle();
      team = row == null ? null : Map<String, dynamic>.from(row);
    } on PostgrestException catch (error) {
      if (!_isUnknownColumn(error)) rethrow;
      final row = await widget.client
          .from('teams')
          .select('id,external_id,name,short_name,logo_url')
          .eq('id', widget.teamId)
          .maybeSingle();
      team = row == null ? null : Map<String, dynamic>.from(row);
    }
    if (team == null) return null;

    const pageSize = 500;
    final matchRows = <dynamic>[];
    var matchOffset = 0;
    while (true) {
      final page = await widget.client
          .from('matches')
          .select(
            'id,external_id,competition_id,kickoff_at,status,home_score,away_score,'
            'competition:competitions(id,name,season),'
            'home_team:teams!matches_home_team_id_fkey(id,external_id,name,short_name,logo_url),'
            'away_team:teams!matches_away_team_id_fkey(id,external_id,name,short_name,logo_url),'
            'predictions(market,pick,confidence,model_version,computed_at)',
          )
          .or(
            'home_team_id.eq.${widget.teamId},away_team_id.eq.${widget.teamId}',
          )
          .order('kickoff_at', ascending: false)
          .range(matchOffset, matchOffset + pageSize - 1);
      matchRows.addAll(page);
      if (page.length < pageSize) break;
      matchOffset += pageSize;
    }

    final statRows = <dynamic>[];
    var statsOffset = 0;
    while (true) {
      final page = await widget.client
          .from('team_match_stats')
          .select(
            'match_id,possession,shots,shots_on_target,xg,goals,goals_conceded,'
            'match:matches!inner(kickoff_at,competition_id)',
          )
          .eq('team_id', widget.teamId)
          .range(statsOffset, statsOffset + pageSize - 1);
      statRows.addAll(page);
      if (page.length < pageSize) break;
      statsOffset += pageSize;
    }

    final playerRows = <dynamic>[];
    var playersOffset = 0;
    var playerStatsAvailable = true;
    try {
      while (true) {
        final page = await widget.client
            .from('player_match_stats')
            .select(
              'player_id,team_id,goals,assists,minutes_played,raw_stats,'
              'player:players(full_name,photo_url,position),'
              'match:matches!inner(kickoff_at,competition_id)',
            )
            .eq('team_id', widget.teamId)
            .order('updated_at', ascending: false)
            .range(playersOffset, playersOffset + pageSize - 1);
        playerRows.addAll(page);
        if (page.length < pageSize) break;
        playersOffset += pageSize;
      }
    } on PostgrestException catch (error) {
      if (!_isUnknownColumn(error)) rethrow;
      playerRows.clear();
      playerStatsAvailable = false;
    }
    List<Map<String, dynamic>> standingRows = [];
    try {
      standingRows = asMapList(
        await widget.client
            .from('league_standings')
            .select(
              'season,group_name,position,points,games,wins,draws,losses,'
              'goals_for,goals_against,home_stats,away_stats,'
              'competition:competitions(id,name,logo_url)',
            )
            .eq('team_id', widget.teamId)
            .order('season', ascending: false)
            .order('position'),
      );
    } on PostgrestException catch (error) {
      if (error.code != 'PGRST205' && error.code != '42P01') rethrow;
    }
    return {
      'team': team,
      'matches': matchRows,
      'stats': statRows,
      'players': playerRows,
      'playerStatsAvailable': playerStatsAvailable,
      'standings': standingRows,
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Équipe')),
      body: FutureBuilder<Map<String, dynamic>?>(
        future: _teamFuture,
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
                  title: 'Équipe indisponible',
                  description: '${snapshot.error}',
                ),
              ],
            );
          }
          final data = snapshot.data;
          if (data == null) {
            return const PageScaffold(
              children: [
                EmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'Équipe introuvable',
                  description:
                      'Cette équipe n’est plus disponible dans FooTransfert.',
                ),
              ],
            );
          }
          return _buildTeam(data);
        },
      ),
    );
  }

  Widget _buildTeam(Map<String, dynamic> data) {
    final team = asMap(data['team'])!;
    final matchRows = asMapList(data['matches']);
    final matches = matchRows.map(Match.fromSupabase).toList()
      ..sort(
        (a, b) =>
            (b.kickoffAt ?? DateTime(1)).compareTo(a.kickoffAt ?? DateTime(1)),
      );
    final stats = asMapList(data['stats']);
    final playerRows = asMapList(data['players']);
    final playerStatsAvailable = data['playerStatsAvailable'] as bool? ?? true;
    final standings = asMapList(data['standings']);
    final seasonYears =
        matches
            .map((match) => _seasonStartYear(match.kickoffAt))
            .whereType<int>()
            .toSet()
            .toList()
          ..sort((a, b) => b.compareTo(a));
    if (_selectedSeasonYear != null &&
        !seasonYears.contains(_selectedSeasonYear)) {
      seasonYears.add(_selectedSeasonYear!);
      seasonYears.sort((a, b) => b.compareTo(a));
    }
    final competitionOptions = <String, String>{};
    for (final row in matchRows) {
      final competitionId = row['competition_id'] as String?;
      final competition = asMap(row['competition']);
      final competitionName = competition?['name'] as String?;
      if (competitionId != null && competitionName != null) {
        competitionOptions[competitionId] = competitionName;
      }
    }

    bool matchInScope(Match match) {
      if (_selectedSeasonYear != null &&
          _seasonStartYear(match.kickoffAt) != _selectedSeasonYear) {
        return false;
      }
      if (_selectedCompetitionId != null &&
          match.competitionId != _selectedCompetitionId) {
        return false;
      }
      return true;
    }

    bool rowInScope(Map<String, dynamic> row) {
      final match = asMap(row['match']);
      final kickoffAt = DateTime.tryParse(
        match?['kickoff_at'] as String? ?? '',
      );
      if (_selectedSeasonYear != null &&
          _seasonStartYear(kickoffAt) != _selectedSeasonYear) {
        return false;
      }
      return _selectedCompetitionId == null ||
          match?['competition_id'] == _selectedCompetitionId;
    }

    final scopedMatches = matches.where(matchInScope).toList();
    final scopedStandings =
        standings.where((standing) {
          if (_selectedSeasonYear != null &&
              (standing['season'] as num?)?.toInt() != _selectedSeasonYear) {
            return false;
          }
          final competition = asMap(standing['competition']);
          return _selectedCompetitionId == null ||
              competition?['id'] == _selectedCompetitionId;
        }).toList()..sort((a, b) {
          final seasonCompare = ((b['season'] as num?)?.toInt() ?? 0).compareTo(
            (a['season'] as num?)?.toInt() ?? 0,
          );
          if (seasonCompare != 0) return seasonCompare;
          return ((a['position'] as num?)?.toInt() ?? 9999).compareTo(
            (b['position'] as num?)?.toInt() ?? 9999,
          );
        });
    final seasonStanding = scopedStandings.isEmpty
        ? null
        : scopedStandings.first;
    final finished = scopedMatches.where(
      (match) =>
          match.status == 'finished' &&
          match.homeScore != null &&
          match.awayScore != null,
    );
    var wins = 0;
    var draws = 0;
    var losses = 0;
    var goalsFor = 0;
    var goalsAgainst = 0;
    for (final match in finished) {
      final isHome = match.homeTeamId == widget.teamId;
      final forGoals = isHome ? match.homeScore! : match.awayScore!;
      final againstGoals = isHome ? match.awayScore! : match.homeScore!;
      goalsFor += forGoals;
      goalsAgainst += againstGoals;
      if (forGoals > againstGoals) {
        wins++;
      } else if (forGoals == againstGoals) {
        draws++;
      } else {
        losses++;
      }
    }

    final periodStats = stats.where(rowInScope).toList();
    final rosterTotals = _aggregatePlayerRows(playerRows, widget.teamId);
    final playerTotals = _aggregatePlayerRows(
      playerRows.where(rowInScope).toList(),
      widget.teamId,
    );
    final scorerCandidates =
        playerTotals.values
            .where((player) => (player['appearances'] as int) > 0)
            .toList()
          ..sort((a, b) {
            final goalOrder = (b['goals'] as int).compareTo(a['goals'] as int);
            if (goalOrder != 0) return goalOrder;
            final assistOrder = (b['assists'] as int).compareTo(
              a['assists'] as int,
            );
            return assistOrder != 0
                ? assistOrder
                : (b['minutes'] as int).compareTo(a['minutes'] as int);
          });
    final positiveScorers = scorerCandidates
        .where((player) => (player['goals'] as int) > 0)
        .toList();
    final topScorers = (positiveScorers.length >= 3
            ? positiveScorers
            : scorerCandidates)
        .take(3)
        .toList();
    final assisterCandidates =
        playerTotals.values
            .where((player) => (player['appearances'] as int) > 0)
            .toList()
          ..sort((a, b) {
            final assistOrder = (b['assists'] as int).compareTo(
              a['assists'] as int,
            );
            if (assistOrder != 0) return assistOrder;
            final goalOrder = (b['goals'] as int).compareTo(a['goals'] as int);
            return goalOrder != 0
                ? goalOrder
                : (b['minutes'] as int).compareTo(a['minutes'] as int);
          });
    final positiveAssisters = assisterCandidates
        .where((player) => (player['assists'] as int) > 0)
        .toList();
    final topAssisters = (positiveAssisters.length >= 3
            ? positiveAssisters
            : assisterCandidates)
        .take(3)
        .toList();
    final rosterByPosition = <String, List<Map<String, dynamic>>>{
      'Gardiens': [],
      'Défenseurs': [],
      'Milieux': [],
      'Attaquants': [],
      'Autres postes': [],
    };
    for (final player in rosterTotals.values) {
      rosterByPosition[_positionGroup(player['position'] as String? ?? '')]!
          .add(player);
    }
    for (final players in rosterByPosition.values) {
      players.sort(
        (a, b) => (a['name'] as String).compareTo(b['name'] as String),
      );
    }
    final averageXg = _average(periodStats, 'xg');
    final averagePossession = _average(periodStats, 'possession');
    final averageShots = _average(periodStats, 'shots');
    final displayedWins = (seasonStanding?['wins'] as num?)?.toInt() ?? wins;
    final displayedDraws = (seasonStanding?['draws'] as num?)?.toInt() ?? draws;
    final displayedLosses =
        (seasonStanding?['losses'] as num?)?.toInt() ?? losses;
    final displayedGoalsFor =
        (seasonStanding?['goals_for'] as num?)?.toInt() ?? goalsFor;
    final displayedGoalsAgainst =
        (seasonStanding?['goals_against'] as num?)?.toInt() ?? goalsAgainst;
    final gamesPlayed =
        (seasonStanding?['games'] as num?)?.toInt() ?? finished.length;
    final points =
        (seasonStanding?['points'] as num?)?.toInt() ?? wins * 3 + draws;
    final pointsPerMatch = gamesPlayed == 0 ? null : points / gamesPlayed;
    final goalsForPerMatch = gamesPlayed == 0
        ? null
        : displayedGoalsFor / gamesPlayed;
    final goalsAgainstPerMatch = gamesPlayed == 0
        ? null
        : displayedGoalsAgainst / gamesPlayed;
    final winRate = gamesPlayed == 0 ? null : displayedWins * 100 / gamesPlayed;
    final recent = scopedMatches
        .where((match) => match.status == 'finished')
        .take(5);
    final upcoming =
        scopedMatches
            .where(
              (match) =>
                  (match.status == 'scheduled' ||
                      match.status == 'postponed') &&
                  match.kickoffAt != null &&
                  match.kickoffAt!.isAfter(DateTime.now()),
            )
            .toList()
          ..sort((a, b) => a.kickoffAt!.compareTo(b.kickoffAt!));
    final teamName = team['name'] as String? ?? 'Équipe';
    final clubFields = <String, String?>{
      'Stade': _optionalClubText(team['stadium']),
      'Ville': _optionalClubText(team['city']),
      'Entraîneur': _optionalClubText(team['coach']),
      'Président': _optionalClubText(team['president']),
    };

    return PageScaffold(
      children: [
        Row(
          children: [
            TeamBadge(
              code: Match.teamCode(team['short_name'] as String?, teamName),
              logoUrl: team['logo_url'] as String?,
              large: true,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: PageHeading(
                eyebrow: 'FICHE ÉQUIPE',
                title: teamName,
                subtitle: '${matches.length} matchs enregistrés',
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        if (clubFields.values.any((value) => value != null)) ...[
          const SectionHeading(title: 'Informations du club'),
          const SizedBox(height: 9),
          Panel(
            child: Column(
              children: [
                for (final entry in clubFields.entries)
                  if (entry.value != null)
                    _ClubInfoRow(label: entry.key, value: entry.value!),
              ],
            ),
          ),
        ],
        const SizedBox(height: 18),
        const SectionHeading(title: 'Classement et saison'),
        const SizedBox(height: 9),
        if (scopedStandings.isEmpty)
          const Panel(
            child: Text(
              'Aucun classement pour cette saison/compétition. '
              'Les informations disponibles seront calculées depuis les feuilles de match.',
              style: TextStyle(color: AppColors.muted),
            ),
          )
        else
          for (final standing in scopedStandings)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: _StandingCard(standing: standing),
            ),
        const SizedBox(height: 18),
        const SectionHeading(title: 'Filtres des statistiques'),
        const SizedBox(height: 7),
        Wrap(
          spacing: 16,
          runSpacing: 8,
          children: [
            DropdownButton<String>(
              value: _selectedSeasonYear?.toString() ?? 'all',
              underline: const SizedBox.shrink(),
              dropdownColor: AppColors.raised,
              items: [
                const DropdownMenuItem<String>(
                  value: 'all',
                  child: Text('Toutes saisons'),
                ),
                for (final year in seasonYears)
                  DropdownMenuItem<String>(
                    value: year.toString(),
                    child: Text('$year/${(year + 1).toString().substring(2)}'),
                  ),
              ],
              onChanged: (year) {
                setState(() {
                  _selectedSeasonYear = year == null || year == 'all'
                      ? null
                      : int.parse(year);
                });
              },
            ),
            DropdownButton<String>(
              value: _selectedCompetitionId ?? 'all',
              underline: const SizedBox.shrink(),
              dropdownColor: AppColors.raised,
              items: [
                const DropdownMenuItem<String>(
                  value: 'all',
                  child: Text('Toutes compétitions'),
                ),
                for (final entry in competitionOptions.entries)
                  DropdownMenuItem<String>(
                    value: entry.key,
                    child: Text(entry.value),
                  ),
              ],
              onChanged: (competitionId) {
                setState(() {
                  _selectedCompetitionId = competitionId == 'all'
                      ? null
                      : competitionId;
                });
              },
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            StatCard(
              label: 'Victoires',
              value: '$displayedWins',
              icon: Icons.check_circle_outline_rounded,
            ),
            StatCard(
              label: 'Nuls',
              value: '$displayedDraws',
              icon: Icons.remove_circle_outline_rounded,
            ),
            StatCard(
              label: 'Défaites',
              value: '$displayedLosses',
              icon: Icons.cancel_outlined,
            ),
            StatCard(
              label: 'Buts',
              value: '$displayedGoalsFor - $displayedGoalsAgainst',
              icon: Icons.sports_score_rounded,
            ),
          ],
        ),
        const SizedBox(height: 16),
        const SectionHeading(title: 'Indicateurs de saison calculés'),
        const SizedBox(height: 9),
        Panel(
          child: Column(
            children: [
              CompareStatRow(
                label: 'Points par match',
                home: pointsPerMatch?.toStringAsFixed(2) ?? '—',
                away: '$points points · $gamesPlayed matchs',
              ),
              CompareStatRow(
                label: 'Buts marqués / match',
                home: goalsForPerMatch?.toStringAsFixed(2) ?? '—',
                away: '$displayedGoalsFor au total',
              ),
              CompareStatRow(
                label: 'Buts encaissés / match',
                home: goalsAgainstPerMatch?.toStringAsFixed(2) ?? '—',
                away: '$displayedGoalsAgainst au total',
              ),
              CompareStatRow(
                label: 'Taux de victoire',
                home: winRate == null ? '—' : '${winRate.toStringAsFixed(1)}%',
                away: '$displayedWins victoires',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const SectionHeading(title: 'Statistiques avancées · saison choisie'),
        const SizedBox(height: 7),
        const SizedBox(height: 9),
        Panel(
          child: Column(
            children: [
              if (periodStats.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Aucune statistique avancée enregistrée sur cette période. '
                    'Les xG, tirs et la possession sont disponibles seulement '
                    'pour les matchs dont le détail a été synchronisé.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ),
              CompareStatRow(
                label: 'xG moyen',
                home: averageXg == null ? '—' : averageXg.toStringAsFixed(2),
                away:
                    '${periodStats.where((row) => row['xg'] is num).length} matchs',
              ),
              CompareStatRow(
                label: 'Possession moyenne',
                home: averagePossession == null
                    ? '—'
                    : '${averagePossession.toStringAsFixed(1)}%',
                away:
                    '${periodStats.where((row) => row['possession'] is num).length} matchs',
              ),
              CompareStatRow(
                label: 'Tirs moyens',
                home: averageShots == null
                    ? '—'
                    : averageShots.toStringAsFixed(1),
                away:
                    '${periodStats.where((row) => row['shots'] is num).length} matchs',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionHeading(
          title: 'Effectif observé · ${rosterTotals.length} joueurs',
        ),
        const SizedBox(height: 6),
        const Text(
          'Regroupé par poste à partir des joueurs présents dans les feuilles de match synchronisées.',
          style: TextStyle(color: AppColors.muted, fontSize: 11),
        ),
        const SizedBox(height: 9),
        if (!playerStatsAvailable || rosterTotals.isEmpty)
          Panel(
            child: Text(
              playerStatsAvailable
                  ? 'Aucune statistique joueur n’a encore été reçue pour cette équipe. '
                        'Déploie highlightly-sync, puis lance son mode '
                        'player_stats_backfill. L’effectif affiché dépend des joueurs '
                        'présents dans les feuilles retournées par l’API.'
                  : 'Effectif non disponible : applique la migration '
                        '20261230100000_player_match_stats_team.sql, puis synchronise '
                        'les feuilles de match.',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          )
        else
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final group in rosterByPosition.entries) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 4),
                    child: Text(
                      '${group.key} · ${group.value.length}',
                      style: const TextStyle(
                        color: AppColors.green,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  if (group.value.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 6),
                      child: Text(
                        'Aucun joueur synchronisé dans ce poste.',
                        style: TextStyle(color: AppColors.muted, fontSize: 10),
                      ),
                    )
                  else
                    for (final player in group.value)
                      _RosterPlayerRow(player: player),
                ],
              ],
            ),
          ),
        const SizedBox(height: 16),
        const SectionHeading(
          title:
              'Meilleurs buteurs / passeurs · saison et compétition choisies',
        ),
        const SizedBox(height: 9),
        if (!playerStatsAvailable)
          const Panel(
            child: Text(
              'Statistiques joueur indisponibles : vérifie la migration '
              'player_match_stats.team_id et le backfill des feuilles de match.',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          )
        else ...[
          _TeamPlayerLeaderPanel(
            title: '3 meilleurs buteurs',
            metric: 'buts',
            players: topScorers.take(3).toList(),
          ),
          const SizedBox(height: 8),
          _TeamPlayerLeaderPanel(
            title: '3 meilleurs passeurs',
            metric: 'passes décisives',
            players: topAssisters.take(3).toList(),
          ),
        ],
        const SizedBox(height: 16),
        const SectionHeading(title: 'Forme récente'),
        const SizedBox(height: 9),
        if (recent.isEmpty)
          const EmptyState(
            icon: Icons.sports_soccer_rounded,
            title: 'Aucun match enregistré',
            description:
                'Les résultats apparaîtront ici après synchronisation.',
          )
        else
          for (final match in recent)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: MatchCard(
                league: match.league,
                time: formatMatchDate(match.kickoffAt),
                home: match.home,
                away: match.away,
                homeCode: match.homeCode,
                awayCode: match.awayCode,
                probability: match.homeScore == null || match.awayScore == null
                    ? match.probability
                    : '${match.homeScore} - ${match.awayScore}',
                homeLogoUrl: match.homeLogoUrl,
                awayLogoUrl: match.awayLogoUrl,
                homeTeamId: match.homeTeamId,
                awayTeamId: match.awayTeamId,
                onTap: match.id == null
                    ? null
                    : () => openMatchDetails(context, match.id),
                onOpenTeam: (teamId) => openTeamDetails(context, teamId),
              ),
            ),
        if (upcoming.isNotEmpty) ...[
          const SizedBox(height: 16),
          const SectionHeading(title: 'Prochains matchs'),
          const SizedBox(height: 9),
          for (final match in upcoming.take(5))
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: MatchCard(
                league: match.league,
                time: formatMatchDate(match.kickoffAt),
                home: match.home,
                away: match.away,
                homeCode: match.homeCode,
                awayCode: match.awayCode,
                probability: match.probability,
                homeLogoUrl: match.homeLogoUrl,
                awayLogoUrl: match.awayLogoUrl,
                homeTeamId: match.homeTeamId,
                awayTeamId: match.awayTeamId,
                onTap: match.id == null
                    ? null
                    : () => openMatchDetails(context, match.id),
                onOpenTeam: (teamId) => openTeamDetails(context, teamId),
              ),
            ),
        ],
        if (stats.isEmpty) ...[
          const SizedBox(height: 6),
          const Text(
            'Les statistiques avancées reflètent les matchs pour lesquels Highlightly a fourni des données.',
            style: TextStyle(color: AppColors.muted, fontSize: 11),
          ),
        ],
      ],
    );
  }
}

class _StandingCard extends StatelessWidget {
  const _StandingCard({required this.standing});

  final Map<String, dynamic> standing;

  @override
  Widget build(BuildContext context) {
    final competition = asMap(standing['competition']) ?? const {};
    final position = standing['position'] ?? '—';
    final points = standing['points'] ?? '—';
    final games = standing['games'] ?? 0;
    final wins = standing['wins'] ?? 0;
    final draws = standing['draws'] ?? 0;
    final losses = standing['losses'] ?? 0;
    final goalsFor = standing['goals_for'] ?? 0;
    final goalsAgainst = standing['goals_against'] ?? 0;
    final home = asMap(standing['home_stats']) ?? const {};
    final away = asMap(standing['away_stats']) ?? const {};
    final homeGames = asMap(home['games']) ?? const {};
    final awayGames = asMap(away['games']) ?? const {};
    final homeGoals = asMap(home['goals']) ?? const {};
    final awayGoals = asMap(away['goals']) ?? const {};
    final goalDifference =
        (goalsFor is num ? goalsFor : 0) -
        (goalsAgainst is num ? goalsAgainst : 0);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${competition['name'] ?? 'Compétition'} · ${standing['season'] ?? ''}',
                  style: const TextStyle(
                    color: AppColors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '$position${position == 1 ? 'er' : 'e'} · $points pts',
                style: const TextStyle(
                  color: AppColors.green,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          if ((standing['group_name'] as String? ?? '').isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              standing['group_name'] as String,
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            '$games matchs  ·  $wins V  $draws N  $losses D  ·  '
            '$goalsFor buts marqués  ·  $goalsAgainst encaissés  ·  '
            'Diff. ${goalDifference >= 0 ? '+' : ''}$goalDifference',
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
          const SizedBox(height: 7),
          Text(
            'Domicile : ${homeGames['played'] ?? 0} matchs, '
            '${homeGames['wins'] ?? 0} V · ${homeGames['draws'] ?? 0} N · '
            '${homeGames['loses'] ?? 0} D, '
            '${homeGoals['scored'] ?? 0}-${homeGoals['received'] ?? 0} buts',
            style: const TextStyle(color: AppColors.muted, fontSize: 11),
          ),
          Text(
            'Extérieur : ${awayGames['played'] ?? 0} matchs, '
            '${awayGames['wins'] ?? 0} V · ${awayGames['draws'] ?? 0} N · '
            '${awayGames['loses'] ?? 0} D, '
            '${awayGoals['scored'] ?? 0}-${awayGoals['received'] ?? 0} buts',
            style: const TextStyle(color: AppColors.muted, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

double? _average(List<Map<String, dynamic>> rows, String key) {
  final values = rows.map((row) => row[key]).whereType<num>().toList();
  if (values.isEmpty) return null;
  return values.fold<double>(0, (sum, value) => sum + value.toDouble()) /
      values.length;
}

bool _isUnknownColumn(PostgrestException error) {
  if (error.code == '42703' || error.code == 'PGRST204') return true;
  try {
    final response = jsonDecode(error.message);
    if (response is Map<String, dynamic>) {
      return response['code'] == '42703' || response['code'] == 'PGRST204';
    }
  } on FormatException {
    return false;
  }
  return false;
}

Map<String, Map<String, dynamic>> _aggregatePlayerRows(
  List<Map<String, dynamic>> rows,
  String teamId,
) {
  final totals = <String, Map<String, dynamic>>{};
  for (final row in rows) {
    if (row['team_id'] != teamId) continue;
    final playerId = row['player_id'] as String?;
    final player = asMap(row['player']);
    if (playerId == null || player == null) continue;
    final playerPosition = player['position'] as String?;
    final rawPosition = (asMap(row['raw_stats'])?['position'] as String?);
    final total = totals.putIfAbsent(
      playerId,
      () => {
        'name': player['full_name'] as String? ?? 'Joueur',
        'position': playerPosition != null && playerPosition.trim().isNotEmpty
            ? playerPosition
            : rawPosition ?? '',
        'photo': player['photo_url'] as String?,
        'goals': 0,
        'assists': 0,
        'minutes': 0,
        'appearances': 0,
        'xg': 0.0,
        'xa': 0.0,
      },
    );
    final minutes = (row['minutes_played'] as num?)?.toInt() ?? 0;
    total['goals'] =
        (total['goals'] as int) + ((row['goals'] as num?)?.toInt() ?? 0);
    total['assists'] =
        (total['assists'] as int) + ((row['assists'] as num?)?.toInt() ?? 0);
    total['minutes'] = (total['minutes'] as int) + minutes;
    if (minutes > 0) {
      total['appearances'] = (total['appearances'] as int) + 1;
    }
    final rawStats = asMap(row['raw_stats']) ?? const {};
    total['xg'] =
        (total['xg'] as double) +
        _firstStat(rawStats, const [
          'expectedGoals',
          'expected_goals',
          'expected goals',
          'xG',
          'xg',
        ]);
    total['xa'] =
        (total['xa'] as double) +
        _firstStat(rawStats, const [
          'expectedAssists',
          'expected_assists',
          'expected assists',
          'xA',
          'xa',
        ]);
  }
  return totals;
}

double _firstStat(Map<String, dynamic> stats, List<String> keys) {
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

int? _seasonStartYear(DateTime? date) {
  if (date == null) return null;
  return date.month >= 7 ? date.year : date.year - 1;
}

String _positionGroup(String position) {
  final normalized = position.trim().toLowerCase();
  if (normalized.contains('goalkeeper') ||
      normalized.contains('goal keeper') ||
      normalized == 'keeper' ||
      normalized == 'gk' ||
      normalized == 'g' ||
      normalized == 'goalie') {
    return 'Gardiens';
  }
  if (normalized.contains('defend') ||
      normalized.contains('back') ||
      normalized == 'def' ||
      normalized == 'df' ||
      normalized == 'd' ||
      normalized == 'cb' ||
      normalized == 'lb' ||
      normalized == 'rb') {
    return 'Défenseurs';
  }
  if (normalized.contains('midfield') ||
      normalized == 'mid' ||
      normalized == 'mf' ||
      normalized == 'm' ||
      normalized == 'cm' ||
      normalized == 'dm' ||
      normalized == 'am') {
    return 'Milieux';
  }
  if (normalized.contains('forward') ||
      normalized.contains('striker') ||
      normalized.contains('attack') ||
      normalized == 'fw' ||
      normalized == 'f' ||
      normalized == 'a' ||
      normalized == 'st' ||
      normalized == 'cf') {
    return 'Attaquants';
  }
  return 'Autres postes';
}

String? _optionalClubText(dynamic value) {
  if (value is! String) return null;
  final text = value.trim();
  if (text.isEmpty ||
      const {
        'null',
        'n/a',
        'na',
        'unknown',
        'not available',
      }.contains(text.toLowerCase())) {
    return null;
  }
  return text;
}

class _ClubInfoRow extends StatelessWidget {
  const _ClubInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          SizedBox(
            width: 105,
            child: Text(
              label,
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _RosterPlayerRow extends StatelessWidget {
  const _RosterPlayerRow({required this.player});

  final Map<String, dynamic> player;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: const CircleAvatar(
        radius: 16,
        backgroundColor: AppColors.raised,
        child: Icon(Icons.person_outline_rounded, size: 17),
      ),
      title: Text(
        player['name'] as String? ?? 'Joueur',
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        '${player['appearances']} matchs · ${player['minutes']} min',
        style: const TextStyle(color: AppColors.muted, fontSize: 10),
      ),
      trailing: Text(
        '${player['goals']} buts · ${player['assists']} pd',
        style: const TextStyle(color: AppColors.green, fontSize: 10),
      ),
    );
  }
}

class _TeamPlayerLeaderPanel extends StatelessWidget {
  const _TeamPlayerLeaderPanel({
    required this.title,
    required this.metric,
    required this.players,
  });

  final String title;
  final String metric;
  final List<Map<String, dynamic>> players;

  @override
  Widget build(BuildContext context) {
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          if (players.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 7),
              child: Text(
                'Aucune donnée synchronisée pour cette catégorie.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, fontSize: 11),
              ),
            )
          else
            for (var index = 0; index < players.length; index++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${index + 1}. ${players[index]['name']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    Text(
                      '${players[index][metric == 'buts' ? 'goals' : 'assists']} '
                      '$metric · ${players[index]['appearances']} matchs',
                      style: const TextStyle(
                        color: AppColors.green,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
