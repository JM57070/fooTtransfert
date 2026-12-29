import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/match.dart';
import '../navigation/route_names.dart';
import '../theme/app_colors.dart';
import '../widgets/common_widgets.dart';
import '../widgets/match_card.dart';

class MatchesPage extends StatefulWidget {
  const MatchesPage({super.key, required this.client});

  final SupabaseClient client;

  @override
  State<MatchesPage> createState() => _MatchesPageState();
}

class _MatchesPageState extends State<MatchesPage> {
  String _filter = 'À venir';
  final Set<String> _favorites = {};
  late Future<_MatchesData> _matchesFuture;
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    _matchesFuture = _loadMatches();
    _authSubscription = widget.client.auth.onAuthStateChange.listen((_) {
      if (mounted) setState(() => _matchesFuture = _loadMatches());
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<_MatchesData> _loadMatches() async {
    final now = DateTime.now();
    final seasonStartYear = now.month >= 7 ? now.year : now.year - 1;
    final seasonStart = DateTime(seasonStartYear, 7, 1);
    final seasonEnd = DateTime(seasonStartYear + 1, 7, 1);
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
          .gte('kickoff_at', seasonStart.toUtc().toIso8601String())
          .lt('kickoff_at', seasonEnd.toUtc().toIso8601String())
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
    final user = widget.client.auth.currentUser;
    final favoriteIds = <String>{};

    if (user != null && matches.isNotEmpty) {
      final favoriteRows = await widget.client
          .from('favorite_matches')
          .select('match_id')
          .eq('user_id', user.id);
      favoriteIds.addAll(favoriteRows.map((row) => row['match_id'] as String));
    }

    _favorites
      ..clear()
      ..addAll(favoriteIds);
    return _MatchesData(matches: matches);
  }

  Future<void> _toggleFavorite(Match match) async {
    final user = widget.client.auth.currentUser;
    final matchId = match.id;
    if (user == null) {
      showMessage(context, 'Connecte-toi pour enregistrer un favori.');
      return;
    }
    if (matchId == null) return;

    final wasFavorite = _favorites.contains(matchId);
    try {
      if (wasFavorite) {
        await widget.client
            .from('favorite_matches')
            .delete()
            .eq('user_id', user.id)
            .eq('match_id', matchId);
      } else {
        await widget.client.from('favorite_matches').insert({
          'user_id': user.id,
          'match_id': matchId,
        });
      }
      if (mounted) {
        setState(() {
          if (wasFavorite) {
            _favorites.remove(matchId);
          } else {
            _favorites.add(matchId);
          }
        });
      }
    } on PostgrestException catch (error) {
      if (mounted) {
        showMessage(
          context,
          'Impossible de modifier le favori : ${error.message}',
        );
      }
    } on Exception catch (error) {
      if (mounted) {
        showMessage(context, 'Erreur réseau : $error');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      children: [
        const PageHeading(
          eyebrow: 'CALENDRIER',
          title: 'Les matchs',
          subtitle: 'Rencontres et pronostics publiés depuis FooTransfert.',
        ),
        const SizedBox(height: 20),
        FilterChips(
          values: const [
            'Aujourd’hui',
            'Demain',
            'À venir',
            'Saison',
            'Favoris',
          ],
          selected: _filter,
          onSelected: (value) => setState(() => _filter = value),
        ),
        const SizedBox(height: 18),
        const Panel(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Text(
            'Tous les matchs synchronisés pour la période choisie. '
            'La mise à jour automatique couvre les 7 prochains jours.',
            style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.4),
          ),
        ),
        const SizedBox(height: 16),
        FutureBuilder<_MatchesData>(
          future: _matchesFuture,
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
                title: 'Impossible de charger les matchs',
                description: '${snapshot.error}',
              );
            }

            final data = snapshot.data!;
            final now = DateTime.now();
            final today = DateUtils.dateOnly(now);
            final tomorrow = today.add(const Duration(days: 1));
            final seasonStartYear = today.month >= 7
                ? today.year
                : today.year - 1;
            final seasonStart = DateTime(seasonStartYear, 7, 1);
            final seasonEnd = DateTime(seasonStartYear + 1, 7, 1);
            final matches = data.matches.where((match) {
              if (_filter == 'Favoris') {
                return match.id != null && _favorites.contains(match.id);
              }
              final kickoff = match.kickoffAt;
              if (kickoff == null) return false;
              if (_filter == 'Saison') {
                return !kickoff.isBefore(seasonStart) &&
                    kickoff.isBefore(seasonEnd);
              }
              if (_filter == 'À venir') return kickoff.isAfter(now);
              if (_filter == 'Demain') {
                return DateUtils.isSameDay(kickoff, tomorrow);
              }
              return DateUtils.isSameDay(kickoff, today);
            }).toList();
            matches.sort(compareMatches);
            if (matches.isEmpty) {
              final isFavorites = _filter == 'Favoris';
              return EmptyState(
                icon: isFavorites
                    ? Icons.star_border_rounded
                    : Icons.sports_soccer_rounded,
                title: isFavorites
                    ? 'Aucun match favori'
                    : 'Aucun match synchronisé pour cette période',
                description: isFavorites
                    ? 'Connecte-toi et touche l’étoile d’un match pour le retrouver ici.'
                    : 'Les rencontres européennes apparaîtront ici après leur synchronisation.',
              );
            }

            final byLeague = <String, List<Match>>{};
            for (final match in matches) {
              byLeague.putIfAbsent(match.league, () => []).add(match);
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final league in byLeague.entries) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 10, bottom: 10),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.sports_soccer_rounded,
                          color: AppColors.green,
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            league.key,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Text(
                          '${league.value.length} matchs',
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (final match in league.value)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: MatchCard(
                        league: match.league,
                        time: match.time,
                        home: match.home,
                        away: match.away,
                        homeCode: match.homeCode,
                        awayCode: match.awayCode,
                        probability: match.probability,
                        homeLogoUrl: match.homeLogoUrl,
                        awayLogoUrl: match.awayLogoUrl,
                        homeTeamId: match.homeTeamId,
                        awayTeamId: match.awayTeamId,
                        favorite:
                            match.id != null && _favorites.contains(match.id),
                        onFavorite: () => _toggleFavorite(match),
                        onTap: match.id == null
                            ? null
                            : () => openMatchDetails(context, match.id),
                        onOpenTeam: (teamId) =>
                            openTeamDetails(context, teamId),
                      ),
                    ),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 10),
        const DemoNotice(),
      ],
    );
  }
}

class _MatchesData {
  const _MatchesData({required this.matches});

  final List<Match> matches;
}
