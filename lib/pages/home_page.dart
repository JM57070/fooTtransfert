import 'dart:async';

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
  late Future<_HomeMatches> _homeMatches;
  Timer? _homeRefreshTimer;
  final Set<String> _expandedLeagues = {};

  @override
  void initState() {
    super.initState();
    _homeMatches = _loadHomeMatches();
    _homeRefreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        setState(() {
          _homeMatches = _loadHomeMatches();
        });
      }
    });
  }

  @override
  void dispose() {
    _homeRefreshTimer?.cancel();
    super.dispose();
  }

  Future<_HomeMatches> _loadHomeMatches() async {
    final now = DateTime.now();
    final windowEnd = DateTime(
      now.year,
      now.month,
      now.day,
    ).add(const Duration(days: 8));
    const pageSize = 500;
    final rows = <dynamic>[];
    var offset = 0;
    while (true) {
      final page = await widget.client
          .from('matches')
          .select(
            'id,external_id,kickoff_at,status,home_score,away_score,'
            'competition:competitions(name),'
            'home_team:teams!matches_home_team_id_fkey(id,external_id,name,short_name,logo_url),'
            'away_team:teams!matches_away_team_id_fkey(id,external_id,name,short_name,logo_url),'
            'predictions(market,pick,confidence,model_version,computed_at)',
          )
          .gte(
            'kickoff_at',
            now.subtract(const Duration(hours: 6)).toUtc().toIso8601String(),
          )
          .lt('kickoff_at', windowEnd.toUtc().toIso8601String())
          .neq('status', 'cancelled')
          .order('kickoff_at')
          .range(offset, offset + pageSize - 1);
      rows.addAll(page);
      if (page.length < pageSize) break;
      offset += pageSize;
    }

    final matches = rows
        .map((row) => Match.fromSupabase(Map<String, dynamic>.from(row)))
        .toList();
    final live = matches.where((match) => match.status == 'live').toList()
      ..sort(_compareKickoff);
    final upcoming =
        matches
            .where(
              (match) =>
                  match.status != 'live' &&
                  match.status != 'postponed' &&
                  match.kickoffAt != null &&
                  !match.kickoffAt!.isBefore(now) &&
                  match.kickoffAt!.isBefore(windowEnd),
            )
            .toList()
          ..sort(_compareKickoff);
    return _HomeMatches(live: live.take(6).toList(), upcoming: upcoming);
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
        FutureBuilder<_HomeMatches>(
          future: _homeMatches,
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

            final homeMatches = snapshot.data ?? const _HomeMatches.empty();
            final matches = homeMatches.upcoming;
            if (matches.isEmpty) {
              if (homeMatches.live.isNotEmpty) {
                return _homeContent(homeMatches, matches);
              }
              return const EmptyState(
                icon: Icons.sports_soccer_rounded,
                title: 'Aucun match à venir',
                description:
                    'Les prochaines rencontres apparaîtront après la synchronisation.',
              );
            }

            return _homeContent(homeMatches, matches);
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

  Widget _homeContent(_HomeMatches homeMatches, List<Match> matches) {
    final byLeague = <String, List<Match>>{};
    for (final match in matches) {
      byLeague.putIfAbsent(match.league, () => []).add(match);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (homeMatches.live.isNotEmpty) ...[
          SectionHeading(title: 'En direct · ${homeMatches.live.length}'),
          const SizedBox(height: 10),
          for (final match in homeMatches.live) ...[
            MatchCard(
              league: match.league,
              time: match.time,
              home: match.home,
              away: match.away,
              homeCode: match.homeCode,
              awayCode: match.awayCode,
              homeLogoUrl: match.homeLogoUrl,
              awayLogoUrl: match.awayLogoUrl,
              homeTeamId: match.homeTeamId,
              awayTeamId: match.awayTeamId,
              status: match.status,
              homeScore: match.homeScore,
              awayScore: match.awayScore,
              probability: match.probability,
              onTap: match.id == null
                  ? null
                  : () => openMatchDetails(context, match.id),
              onOpenTeam: (teamId) => openTeamDetails(context, teamId),
            ),
            const SizedBox(height: 10),
          ],
        ],
        if (matches.isNotEmpty) ...[
          if (homeMatches.live.isNotEmpty) const SizedBox(height: 14),
          SectionHeading(
            title: 'À venir',
            action: 'Calendrier complet',
            onTap: widget.onOpenMatches,
          ),
          const SizedBox(height: 8),
          for (final league in byLeague.entries) ...[
            Builder(
              builder: (context) {
                final expanded = _expandedLeagues.contains(league.key);
                final canExpand = league.value.length > 3;
                return Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 8),
                  child: Material(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      onTap: canExpand
                          ? () {
                              setState(() {
                                if (expanded) {
                                  _expandedLeagues.remove(league.key);
                                } else {
                                  _expandedLeagues.add(league.key);
                                }
                              });
                            }
                          : null,
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.sports_soccer_rounded,
                              color: AppColors.green,
                              size: 17,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    league.key,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    canExpand
                                        ? expanded
                                              ? '${league.value.length} matchs · toucher pour réduire'
                                              : '${league.value.length} matchs · toucher pour tout afficher'
                                        : '${league.value.length} matchs',
                                    style: const TextStyle(
                                      color: AppColors.muted,
                                      fontSize: 10,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (canExpand)
                              Icon(
                                expanded
                                    ? Icons.expand_less_rounded
                                    : Icons.expand_more_rounded,
                                color: AppColors.green,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            for (final match
                in _expandedLeagues.contains(league.key)
                    ? league.value
                    : league.value.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: MatchCard(
                  league: match.league,
                  time: '${_matchDayLabel(match.kickoffAt)} · ${match.time}',
                  home: match.home,
                  away: match.away,
                  homeCode: match.homeCode,
                  awayCode: match.awayCode,
                  homeLogoUrl: match.homeLogoUrl,
                  awayLogoUrl: match.awayLogoUrl,
                  probability: match.probability,
                  homeTeamId: match.homeTeamId,
                  awayTeamId: match.awayTeamId,
                  onTap: match.id == null
                      ? null
                      : () => openMatchDetails(context, match.id),
                  onOpenTeam: (teamId) => openTeamDetails(context, teamId),
                ),
              ),
          ],
        ],
      ],
    );
  }
}

class _HomeMatches {
  const _HomeMatches({required this.live, required this.upcoming});

  const _HomeMatches.empty() : live = const [], upcoming = const [];

  final List<Match> live;
  final List<Match> upcoming;
}

int _compareKickoff(Match left, Match right) {
  final dateCompare = (left.kickoffAt ?? DateTime(9999)).compareTo(
    right.kickoffAt ?? DateTime(9999),
  );
  return dateCompare != 0 ? dateCompare : left.league.compareTo(right.league);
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
