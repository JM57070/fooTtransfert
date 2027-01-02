import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/match.dart';
import '../navigation/route_names.dart';
import '../theme/app_colors.dart';
import '../widgets/common_widgets.dart';
import '../widgets/match_card.dart';

class MatchesPage extends StatefulWidget {
  const MatchesPage({
    super.key,
    required this.client,
    this.initialFilter = 'À venir',
  });

  final SupabaseClient client;
  final String initialFilter;

  @override
  State<MatchesPage> createState() => _MatchesPageState();
}

class _MatchesPageState extends State<MatchesPage> {
  late String _filter;
  late DateTime _selectedDate;
  final Set<String> _favorites = {};
  late Future<_MatchesData> _matchesFuture;
  StreamSubscription<AuthState>? _authSubscription;
  Timer? _liveRefreshTimer;

  @override
  void initState() {
    super.initState();
    _filter = widget.initialFilter;
    _selectedDate = DateUtils.dateOnly(DateTime.now());
    _matchesFuture = _loadMatches();
    if (_filter == 'En cours') {
      _liveRefreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (mounted) {
          setState(() {
            _matchesFuture = _loadMatches();
          });
        }
      });
    }
    _authSubscription = widget.client.auth.onAuthStateChange.listen((_) {
      if (mounted) {
        setState(() {
          _matchesFuture = _loadMatches();
        });
      }
    });
  }

  @override
  void dispose() {
    _liveRefreshTimer?.cancel();
    _authSubscription?.cancel();
    super.dispose();
  }

  void _setFilter(String value) {
    setState(() => _filter = value);
    _liveRefreshTimer?.cancel();
    _liveRefreshTimer = value == 'En cours'
        ? Timer.periodic(const Duration(seconds: 30), (_) {
            if (mounted) {
              setState(() {
                _matchesFuture = _loadMatches();
              });
            }
          })
        : null;
  }

  void _moveSelectedDate(int days) {
    setState(() {
      _selectedDate = _selectedDate.add(Duration(days: days));
      _filter = 'Date choisie';
    });
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final lastYear = _selectedDate.year > today.year + 5
        ? _selectedDate.year + 1
        : today.year + 5;
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(1900),
      lastDate: DateTime(lastYear),
    );
    if (date == null || !mounted) return;
    setState(() {
      _selectedDate = DateUtils.dateOnly(date);
      _filter = 'Date choisie';
    });
  }

  Future<_MatchesData> _loadMatches() async {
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
          .order('kickoff_at', ascending: true)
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
            'Date choisie',
            'En cours',
            'À venir',
            'Saison',
            'Tous',
            'Favoris',
          ],
          selected: _filter,
          onSelected: _setFilter,
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            IconButton(
              tooltip: 'Jour précédent',
              onPressed: () => _moveSelectedDate(-1),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: TextButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.calendar_month_rounded, size: 18),
                label: Text(_calendarDateLabel(_selectedDate)),
              ),
            ),
            IconButton(
              tooltip: 'Jour suivant',
              onPressed: () => _moveSelectedDate(1),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        const SizedBox(height: 6),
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
            final matches = data.matches.where((match) {
              if (_filter == 'Favoris') {
                return match.id != null && _favorites.contains(match.id);
              }
              final kickoff = match.kickoffAt;
              if (kickoff == null) return false;
              if (_filter == 'Saison') {
                final seasonStartYear = today.month >= 7
                    ? today.year
                    : today.year - 1;
                final seasonStart = DateTime(seasonStartYear, 7, 1);
                final seasonEnd = DateTime(seasonStartYear + 1, 7, 1);
                return !kickoff.isBefore(seasonStart) &&
                    kickoff.isBefore(seasonEnd);
              }
              if (_filter == 'Tous') return true;
              if (_filter == 'Date choisie') {
                return DateUtils.isSameDay(kickoff, _selectedDate);
              }
              if (_filter == 'En cours') return match.status == 'live';
              if (_filter == 'À venir') {
                return match.status != 'cancelled' &&
                    match.status != 'postponed' &&
                    kickoff.isAfter(now);
              }
              if (_filter == 'Demain') {
                return DateUtils.isSameDay(kickoff, tomorrow);
              }
              return DateUtils.isSameDay(kickoff, today);
            }).toList();
            matches.sort(_compareMatchDates);
            if (matches.isEmpty) {
              final isFavorites = _filter == 'Favoris';
              return EmptyState(
                icon: isFavorites
                    ? Icons.star_border_rounded
                    : Icons.sports_soccer_rounded,
                title: isFavorites
                    ? 'Aucun match favori'
                    : _filter == 'En cours'
                    ? 'Aucun match en cours'
                    : _filter == 'Date choisie'
                    ? 'Aucun match à cette date'
                    : 'Aucun match synchronisé pour cette période',
                description: isFavorites
                    ? 'Connecte-toi et touche l’étoile d’un match pour le retrouver ici.'
                    : _filter == 'En cours'
                    ? 'Les scores se mettent à jour avec la prochaine synchronisation live.'
                    : _filter == 'Date choisie'
                    ? 'Choisis une autre date ou consulte tous les matchs synchronisés.'
                    : 'Les rencontres européennes apparaîtront ici après leur synchronisation.',
              );
            }

            final timeline = <Widget>[];
            DateTime? previousDay;
            for (final match in matches) {
              final kickoff = match.kickoffAt!;
              final day = DateUtils.dateOnly(kickoff);
              if (previousDay == null || !DateUtils.isSameDay(previousDay, day)) {
                timeline.add(
                  Padding(
                    padding: const EdgeInsets.only(top: 14, bottom: 8),
                    child: Text(
                      _calendarDateLabel(day),
                      style: const TextStyle(
                        color: AppColors.green,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                );
                previousDay = day;
              }
              timeline.add(
                Padding(
                  padding: const EdgeInsets.only(bottom: 9),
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
                    status: match.status,
                    homeScore: match.homeScore,
                    awayScore: match.awayScore,
                    favorite: match.id != null && _favorites.contains(match.id),
                    onFavorite: () => _toggleFavorite(match),
                    onTap: match.id == null
                        ? null
                        : () => openMatchDetails(context, match.id),
                    onOpenTeam: (teamId) =>
                        openTeamDetails(context, teamId),
                  ),
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${matches.length} matchs · ordre chronologique',
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 4),
                ...timeline,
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

int _compareMatchDates(Match left, Match right) {
  final dateCompare = (left.kickoffAt ?? DateTime(9999)).compareTo(
    right.kickoffAt ?? DateTime(9999),
  );
  return dateCompare != 0 ? dateCompare : left.league.compareTo(right.league);
}

String _calendarDateLabel(DateTime date) {
  const weekdays = [
    'Lundi',
    'Mardi',
    'Mercredi',
    'Jeudi',
    'Vendredi',
    'Samedi',
    'Dimanche',
  ];
  const months = [
    'janvier',
    'février',
    'mars',
    'avril',
    'mai',
    'juin',
    'juillet',
    'août',
    'septembre',
    'octobre',
    'novembre',
    'décembre',
  ];
  return '${weekdays[date.weekday - 1]} ${date.day} ${months[date.month - 1]} ${date.year}';
}
