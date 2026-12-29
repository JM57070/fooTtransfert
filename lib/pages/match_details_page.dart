import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

  Future<Map<String, dynamic>?> _loadMatch() async {
    final row = await widget.client
        .from('matches')
        .select(
          'id,external_id,kickoff_at,status,home_score,away_score,'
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
        SectionHeading(title: 'Tendance 1 · N · 2'),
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
        const SectionHeading(title: 'Joueurs'),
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
