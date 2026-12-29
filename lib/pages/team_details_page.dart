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
  String _period = 'Saison';

  Future<Map<String, dynamic>?> _loadTeam() async {
    final team = await widget.client
        .from('teams')
        .select('id,external_id,name,short_name,logo_url')
        .eq('id', widget.teamId)
        .maybeSingle();
    if (team == null) return null;

    final matchRows = await widget.client
        .from('matches')
        .select(
          'id,external_id,kickoff_at,status,home_score,away_score,'
          'competition:competitions(name),'
          'home_team:teams!matches_home_team_id_fkey(id,external_id,name,short_name,logo_url),'
          'away_team:teams!matches_away_team_id_fkey(id,external_id,name,short_name,logo_url),'
          'predictions(market,pick,confidence,model_version,computed_at)',
        )
        .or('home_team_id.eq.${widget.teamId},away_team_id.eq.${widget.teamId}')
        .order('kickoff_at', ascending: false)
        .limit(100);
    final statRows = await widget.client
        .from('team_match_stats')
        .select(
          'match_id,possession,shots,shots_on_target,xg,goals,goals_conceded,'
          'match:matches!inner(kickoff_at)',
        )
        .eq('team_id', widget.teamId)
        .order('updated_at', ascending: false)
        .limit(100);
    final recentMatchIds = asMapList(matchRows)
        .take(100)
        .map((row) => row['id'])
        .whereType<String>()
        .toList();
    final playerRows = recentMatchIds.isEmpty
        ? <Map<String, dynamic>>[]
        : asMapList(await widget.client
            .from('player_match_stats')
            .select(
              'player_id,goals,assists,minutes_played,raw_stats,'
              'player:players(full_name,photo_url),'
              'match:matches!inner(kickoff_at,home_team_id,away_team_id)',
            )
            .inFilter('match_id', recentMatchIds)
            .order('updated_at', ascending: false)
            .limit(1000));
    List<Map<String, dynamic>> standingRows = [];
    try {
      standingRows = asMapList(await widget.client
          .from('league_standings')
          .select(
            'season,group_name,position,points,games,wins,draws,losses,'
            'goals_for,goals_against,home_stats,away_stats,'
            'competition:competitions(name,logo_url)',
          )
          .eq('team_id', widget.teamId)
          .order('season', ascending: false)
          .order('position'));
    } on PostgrestException catch (error) {
      if (error.code != 'PGRST205' && error.code != '42P01') rethrow;
    }
    return {
      'team': Map<String, dynamic>.from(team),
      'matches': matchRows,
      'stats': statRows,
      'players': playerRows,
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
    final matches = asMapList(data['matches']).map(Match.fromSupabase).toList();
    final stats = asMapList(data['stats']);
    final playerRows = asMapList(data['players']);
    final standings = asMapList(data['standings']);
    final seasonStanding = standings.isEmpty ? null : standings.first;
    final cutoff = switch (_period) {
      '30 jours' => DateTime.now().subtract(const Duration(days: 30)),
      '6 mois' => DateTime.now().subtract(const Duration(days: 183)),
      'Saison' => DateTime(DateTime.now().month >= 7
          ? DateTime.now().year
          : DateTime.now().year - 1, 7),
      _ => null,
    };
    final finished = matches.where(
      (match) =>
          match.status == 'finished' &&
          match.homeScore != null &&
          match.awayScore != null &&
          (cutoff == null ||
              (match.kickoffAt != null && !match.kickoffAt!.isBefore(cutoff))),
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
    final periodStats = stats.where((row) {
      if (cutoff == null) return true;
      final match = asMap(row['match']);
      final kickoffAt = DateTime.tryParse(match?['kickoff_at'] as String? ?? '');
      return kickoffAt != null && !kickoffAt.isBefore(cutoff);
    }).toList();
    final playerTotals = <String, Map<String, dynamic>>{};
    for (final row in playerRows) {
      final match = asMap(row['match']);
      final kickoffAt = DateTime.tryParse(match?['kickoff_at'] as String? ?? '');
      final belongsToTeam = match?['home_team_id'] == widget.teamId ||
          match?['away_team_id'] == widget.teamId;
      if (!belongsToTeam ||
          (cutoff != null && (kickoffAt == null || kickoffAt.isBefore(cutoff)))) {
        continue;
      }
      final playerId = row['player_id'] as String?;
      final player = asMap(row['player']);
      if (playerId == null || player == null) continue;
      final total = playerTotals.putIfAbsent(playerId, () => {
            'name': player['full_name'] ?? 'Joueur',
            'goals': 0,
            'assists': 0,
            'minutes': 0,
            'xg': 0.0,
            'xa': 0.0,
          });
      total['goals'] = (total['goals'] as int) + ((row['goals'] as num?)?.toInt() ?? 0);
      total['assists'] =
          (total['assists'] as int) + ((row['assists'] as num?)?.toInt() ?? 0);
      total['minutes'] = (total['minutes'] as int) +
          ((row['minutes_played'] as num?)?.toInt() ?? 0);
      final rawStats = asMap(row['raw_stats']) ?? const {};
      total['xg'] = (total['xg'] as double) +
          ((rawStats['expectedGoals'] as num?)?.toDouble() ?? 0);
      total['xa'] = (total['xa'] as double) +
          ((rawStats['expectedAssists'] as num?)?.toDouble() ?? 0);
    }
    final topPlayers = playerTotals.values.toList()
      ..sort((a, b) {
        final goalsOrder = (b['goals'] as int).compareTo(a['goals'] as int);
        return goalsOrder != 0
            ? goalsOrder
            : (b['assists'] as int).compareTo(a['assists'] as int);
      });
    final averageXg = _average(periodStats, 'xg');
    final averagePossession = _average(periodStats, 'possession');
    final averageShots = _average(periodStats, 'shots');
    final displayedWins = (seasonStanding?['wins'] as num?)?.toInt() ?? wins;
    final displayedDraws = (seasonStanding?['draws'] as num?)?.toInt() ?? draws;
    final displayedLosses = (seasonStanding?['losses'] as num?)?.toInt() ?? losses;
    final displayedGoalsFor =
        (seasonStanding?['goals_for'] as num?)?.toInt() ?? goalsFor;
    final displayedGoalsAgainst =
        (seasonStanding?['goals_against'] as num?)?.toInt() ?? goalsAgainst;
    final gamesPlayed = (seasonStanding?['games'] as num?)?.toInt() ?? 0;
    final points = (seasonStanding?['points'] as num?)?.toInt() ?? 0;
    final pointsPerMatch = gamesPlayed == 0 ? null : points / gamesPlayed;
    final goalsForPerMatch = gamesPlayed == 0
        ? null
        : displayedGoalsFor / gamesPlayed;
    final goalsAgainstPerMatch = gamesPlayed == 0
        ? null
        : displayedGoalsAgainst / gamesPlayed;
    final winRate = gamesPlayed == 0
        ? null
        : displayedWins * 100 / gamesPlayed;
    final recent = matches.where((match) => match.status == 'finished').take(5);
    final upcoming =
        matches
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
                subtitle: '${matches.length} matchs récents enregistrés',
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        const SectionHeading(title: 'Classement et saison'),
        const SizedBox(height: 9),
        if (standings.isEmpty)
          const Panel(
            child: Text(
              'Le classement apparaîtra après la prochaine synchronisation des compétitions.',
              style: TextStyle(color: AppColors.muted),
            ),
          )
        else
          for (final standing in standings)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: _StandingCard(standing: standing),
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
        const SectionHeading(title: 'Statistiques enregistrées'),
        const SizedBox(height: 7),
        Align(
          alignment: Alignment.centerLeft,
          child: DropdownButton<String>(
            value: _period,
            underline: const SizedBox.shrink(),
            dropdownColor: AppColors.raised,
            items: const ['Saison', '6 mois', '30 jours', 'Tout']
                .map((period) => DropdownMenuItem(
                      value: period,
                      child: Text(period),
                    ))
                .toList(),
            onChanged: (period) {
              if (period != null) setState(() => _period = period);
            },
          ),
        ),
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
                away: '${periodStats.where((row) => row['xg'] is num).length} matchs',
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
        const SectionHeading(title: 'Joueurs · buts et passes décisives'),
        const SizedBox(height: 9),
        if (topPlayers.isEmpty)
          const Panel(
            child: Text(
              'Les statistiques individuelles apparaîtront pour les matchs dont la feuille de match a été synchronisée.',
              style: TextStyle(color: AppColors.muted),
            ),
          )
        else
          Panel(
            child: Column(
              children: [
                for (final player in topPlayers.take(5))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            player['name'] as String,
                            style: const TextStyle(color: AppColors.white),
                          ),
                        ),
                        Text(
                          '${player['goals']} buts · ${player['assists']} passes · '
                          '${player['minutes']} min · '
                          'xG ${(player['xg'] as double).toStringAsFixed(2)} · '
                          'xA ${(player['xa'] as double).toStringAsFixed(2)}',
                          style: const TextStyle(
                            color: AppColors.green,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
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
    final goalDifference = (goalsFor is num ? goalsFor : 0) -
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
            Text(standing['group_name'] as String,
                style: const TextStyle(color: AppColors.muted, fontSize: 12)),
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
