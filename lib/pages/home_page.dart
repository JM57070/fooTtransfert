import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/demo_transfers.dart';
import '../models/match.dart';
import '../navigation/route_names.dart';
import '../theme/app_colors.dart';
import '../widgets/common_widgets.dart';
import '../widgets/match_card.dart';
import 'transfers_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.client,
    required this.onOpenMatches,
  });

  final SupabaseClient client;
  final VoidCallback onOpenMatches;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late Future<List<Match>> _upcomingMatches;

  @override
  void initState() {
    super.initState();
    _upcomingMatches = _loadUpcomingMatches();
  }

  Future<List<Match>> _loadUpcomingMatches() async {
    final rows = await widget.client
        .from('matches')
        .select(
          'id,external_id,kickoff_at,status,home_score,away_score,'
          'competition:competitions(name),'
          'home_team:teams!matches_home_team_id_fkey(id,external_id,name,short_name,logo_url),'
          'away_team:teams!matches_away_team_id_fkey(id,external_id,name,short_name,logo_url),'
          'predictions(market,pick,confidence,model_version,computed_at)',
        )
        .gte('kickoff_at', DateTime.now().toUtc().toIso8601String())
        .neq('status', 'cancelled')
        .order('kickoff_at')
        .limit(100);

    final matches =
        rows
            .map((row) => Match.fromSupabase(Map<String, dynamic>.from(row)))
            .toList()
          ..sort(compareMatches);
    return matches.take(3).toList();
  }

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      children: [
        const PageHeading(
          eyebrow: 'FOOTBALL EUROPÉEN',
          title: 'Le foot, en clair.',
          subtitle: 'Les prochaines rencontres et les informations du mercato.',
        ),
        const SizedBox(height: 22),
        FutureBuilder<List<Match>>(
          future: _upcomingMatches,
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
                title: 'Impossible de charger les prochains matchs',
                description: '${snapshot.error}',
              );
            }

            final matches = snapshot.data ?? const <Match>[];
            if (matches.isEmpty) {
              return const EmptyState(
                icon: Icons.sports_soccer_rounded,
                title: 'Aucun match à venir',
                description:
                    'Les prochaines rencontres apparaîtront après la synchronisation.',
              );
            }

            return Column(
              children: [
                _FeaturedMatch(
                  match: matches.first,
                  onOpenMatches: widget.onOpenMatches,
                  onOpenMatch: () =>
                      openMatchDetails(context, matches.first.id),
                  onOpenTeam: (teamId) => openTeamDetails(context, teamId),
                ),
                if (matches.length > 1) ...[
                  const SizedBox(height: 24),
                  SectionHeading(
                    title: 'Les rencontres suivantes',
                    action: 'Tous les matchs',
                    onTap: widget.onOpenMatches,
                  ),
                  const SizedBox(height: 12),
                  for (final match in matches.skip(1)) ...[
                    MatchCard(
                      league: match.league,
                      time:
                          '${_matchDayLabel(match.kickoffAt)} · ${match.time}',
                      home: match.home,
                      away: match.away,
                      homeCode: match.homeCode,
                      awayCode: match.awayCode,
                      homeLogoUrl: match.homeLogoUrl,
                      awayLogoUrl: match.awayLogoUrl,
                      probability: match.probability,
                      onTap: match.id == null
                          ? null
                          : () => openMatchDetails(context, match.id),
                      onOpenTeam: (teamId) => openTeamDetails(context, teamId),
                      homeTeamId: match.homeTeamId,
                      awayTeamId: match.awayTeamId,
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 26),
        const SectionHeading(title: 'Mercato : les dernières infos'),
        const SizedBox(height: 12),
        TransferCard(transfer: demoTransfers.first, compact: true),
        const SizedBox(height: 24),
        const DemoNotice(),
        const SizedBox(height: 12),
      ],
    );
  }
}

String _matchDayLabel(DateTime? kickoff) {
  if (kickoff == null) return '';
  final today = DateTime.now();
  if (DateUtils.isSameDay(kickoff, today)) return "AUJOURD'HUI";
  if (DateUtils.isSameDay(kickoff, today.add(const Duration(days: 1)))) {
    return 'DEMAIN';
  }
  const weekdays = ['LUN.', 'MAR.', 'MER.', 'JEU.', 'VEN.', 'SAM.', 'DIM.'];
  return '${weekdays[kickoff.weekday - 1]} ${kickoff.day.toString().padLeft(2, '0')}/${kickoff.month.toString().padLeft(2, '0')}';
}

class _FeaturedMatch extends StatelessWidget {
  const _FeaturedMatch({
    required this.match,
    required this.onOpenMatches,
    required this.onOpenMatch,
    required this.onOpenTeam,
  });

  final Match match;
  final VoidCallback onOpenMatches;
  final VoidCallback onOpenMatch;
  final ValueChanged<String> onOpenTeam;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onOpenMatch,
      borderRadius: BorderRadius.circular(22),
      child: Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF12364A), Color(0xFF0D1B2C), Color(0xFF10213A)],
          ),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const LiveBadge(label: 'PROCHAIN MATCH'),
                const Spacer(),
                Flexible(
                  child: Text(
                    match.league,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                    ),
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
                        : () => onOpenTeam(match.homeTeamId!),
                  ),
                ),
                Column(
                  children: [
                    Text(
                      '${_matchDayLabel(match.kickoffAt)} · ${match.time}',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 10,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'VS',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: TeamColumn(
                    code: match.awayCode,
                    name: match.away,
                    logoUrl: match.awayLogoUrl,
                    alignEnd: true,
                    onTap: match.awayTeamId == null
                        ? null
                        : () => onOpenTeam(match.awayTeamId!),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.center,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    onPressed: onOpenMatch,
                    icon: const Icon(Icons.article_outlined, size: 17),
                    label: const Text('Avant-match'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.green,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: onOpenMatches,
                    icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                    label: const Text('Voir tous les matchs'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.green,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
