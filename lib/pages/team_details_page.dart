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
        .select('possession,shots,shots_on_target,xg,goals,goals_conceded')
        .eq('team_id', widget.teamId)
        .order('updated_at', ascending: false)
        .limit(100);
    return {
      'team': Map<String, dynamic>.from(team),
      'matches': matchRows,
      'stats': statRows,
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
    final finished = matches.where(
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
    final averageXg = _average(stats, 'xg');
    final averagePossession = _average(stats, 'possession');
    final averageShots = _average(stats, 'shots');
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
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            StatCard(
              label: 'Victoires',
              value: '$wins',
              icon: Icons.check_circle_outline_rounded,
            ),
            StatCard(
              label: 'Nuls',
              value: '$draws',
              icon: Icons.remove_circle_outline_rounded,
            ),
            StatCard(
              label: 'Défaites',
              value: '$losses',
              icon: Icons.cancel_outlined,
            ),
            StatCard(
              label: 'Buts',
              value: '$goalsFor - $goalsAgainst',
              icon: Icons.sports_score_rounded,
            ),
          ],
        ),
        const SizedBox(height: 16),
        const SectionHeading(title: 'Statistiques enregistrées'),
        const SizedBox(height: 9),
        Panel(
          child: Column(
            children: [
              CompareStatRow(
                label: 'xG moyen',
                home: averageXg == null ? '—' : averageXg.toStringAsFixed(2),
                away: '${stats.where((row) => row['xg'] is num).length} matchs',
              ),
              CompareStatRow(
                label: 'Possession moyenne',
                home: averagePossession == null
                    ? '—'
                    : '${averagePossession.toStringAsFixed(1)}%',
                away:
                    '${stats.where((row) => row['possession'] is num).length} matchs',
              ),
              CompareStatRow(
                label: 'Tirs moyens',
                home: averageShots == null
                    ? '—'
                    : averageShots.toStringAsFixed(1),
                away:
                    '${stats.where((row) => row['shots'] is num).length} matchs',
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

double? _average(List<Map<String, dynamic>> rows, String key) {
  final values = rows.map((row) => row[key]).whereType<num>().toList();
  if (values.isEmpty) return null;
  return values.fold<double>(0, (sum, value) => sum + value.toDouble()) /
      values.length;
}
