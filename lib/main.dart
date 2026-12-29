import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.publishableKey,
  );
  runApp(FooTransfertApp(client: Supabase.instance.client));
}

class AppColors {
  static const background = Color(0xFF07111F);
  static const surface = Color(0xFF0D1B2C);
  static const raised = Color(0xFF13243A);
  static const border = Color(0xFF243850);
  static const green = Color(0xFF13D99A);
  static const muted = Color(0xFF91A2B8);
  static const white = Color(0xFFF4F7FB);
}

class FooTransfertApp extends StatelessWidget {
  const FooTransfertApp({super.key, required this.client});

  final SupabaseClient client;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.green,
      brightness: Brightness.dark,
      surface: AppColors.surface,
    );
    return MaterialApp(
      title: 'FooTransfert',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: AppColors.background,
        appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.background,
          foregroundColor: AppColors.white,
          surfaceTintColor: Colors.transparent,
        ),
        textTheme: ThemeData.dark().textTheme.apply(
          bodyColor: AppColors.white,
          displayColor: AppColors.white,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: AppColors.surface,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.border),
          ),
        ),
      ),
      home: AppShell(client: client),
    );
  }
}

const _destinations = [
  _Destination('Accueil', Icons.home_rounded),
  _Destination('Matchs', Icons.sports_soccer_rounded),
  _Destination('Transferts', Icons.swap_horiz_rounded),
  _Destination('Stats', Icons.bar_chart_rounded),
  _Destination('Profil', Icons.person_rounded),
];

class _Destination {
  const _Destination(this.label, this.icon);
  final String label;
  final IconData icon;
}

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.client});

  final SupabaseClient client;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedIndex = 0;

  void _selectTab(int index) {
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        final pages = [
          HomePage(client: widget.client, onOpenMatches: () => _selectTab(1)),
          MatchesPage(client: widget.client),
          const TransfersPage(),
          StatisticsPage(client: widget.client),
          ProfilePage(client: widget.client),
        ];

        if (wide) {
          return Scaffold(
            body: SafeArea(
              child: Row(
                children: [
                  _SideNavigation(
                    selectedIndex: _selectedIndex,
                    onSelect: _selectTab,
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        const _TopBar(),
                        Expanded(
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1180),
                              child: IndexedStack(
                                index: _selectedIndex,
                                children: pages,
                              ),
                            ),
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

        return Scaffold(
          appBar: const PreferredSize(
            preferredSize: Size.fromHeight(68),
            child: _TopBar(),
          ),
          body: IndexedStack(index: _selectedIndex, children: pages),
          bottomNavigationBar: NavigationBar(
            height: 68,
            selectedIndex: _selectedIndex,
            onDestinationSelected: _selectTab,
            backgroundColor: AppColors.surface,
            indicatorColor: AppColors.green.withValues(alpha: 0.14),
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            destinations: _destinations
                .map(
                  (item) => NavigationDestination(
                    icon: Icon(item.icon),
                    selectedIcon: Icon(item.icon, color: AppColors.green),
                    label: item.label,
                  ),
                )
                .toList(),
          ),
        );
      },
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 68,
      padding: const EdgeInsets.symmetric(horizontal: 22),
      decoration: const BoxDecoration(
        color: AppColors.background,
        border: Border(bottom: BorderSide(color: AppColors.border, width: 0.6)),
      ),
      child: Row(
        children: [
          const _Brand(),
          const Spacer(),
          IconButton(
            tooltip: 'Notifications',
            onPressed: () =>
                _showMessage(context, 'Aucune nouvelle notification.'),
            icon: const Icon(Icons.notifications_none_rounded),
          ),
          const SizedBox(width: 8),
          const CircleAvatar(
            radius: 17,
            backgroundColor: AppColors.raised,
            child: Icon(
              Icons.person_outline_rounded,
              size: 19,
              color: AppColors.green,
            ),
          ),
        ],
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 37,
          height: 37,
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.green, width: 1.6),
            borderRadius: BorderRadius.circular(12),
            color: AppColors.surface,
          ),
          child: const Icon(
            Icons.sports_soccer_rounded,
            color: AppColors.green,
            size: 23,
          ),
        ),
        const SizedBox(width: 10),
        const Text(
          'Foo',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        const Text(
          'Transfert',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: AppColors.green,
          ),
        ),
      ],
    );
  }
}

class _SideNavigation extends StatelessWidget {
  const _SideNavigation({required this.selectedIndex, required this.onSelect});

  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 232,
      padding: const EdgeInsets.fromLTRB(18, 18, 14, 18),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(right: BorderSide(color: AppColors.border, width: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 7, bottom: 40),
            child: _Brand(),
          ),
          for (var index = 0; index < _destinations.length; index++)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: _NavigationItem(
                destination: _destinations[index],
                selected: selectedIndex == index,
                onTap: () => onSelect(index),
              ),
            ),
          const Spacer(),
          const Text(
            'VOTRE FOOT, EN UN COUP D’ŒIL',
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
            ),
          ),
        ],
      ),
    );
  }
}

class _NavigationItem extends StatelessWidget {
  const _NavigationItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final _Destination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      dense: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      selected: selected,
      selectedTileColor: AppColors.green.withValues(alpha: 0.12),
      leading: Icon(
        destination.icon,
        color: selected ? AppColors.green : AppColors.muted,
        size: 21,
      ),
      title: Text(
        destination.label,
        style: TextStyle(
          color: selected ? AppColors.green : AppColors.white,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
    );
  }
}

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
          ..sort(_compareMatches);
    return matches.take(3).toList();
  }

  @override
  Widget build(BuildContext context) {
    return _PageScaffold(
      children: [
        const _PageHeading(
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
              return _EmptyState(
                icon: Icons.cloud_off_rounded,
                title: 'Impossible de charger les prochains matchs',
                description: '${snapshot.error}',
              );
            }

            final matches = snapshot.data ?? const <Match>[];
            if (matches.isEmpty) {
              return const _EmptyState(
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
                      _openMatchDetails(context, widget.client, matches.first),
                  onOpenTeam: (teamId) =>
                      _openTeamDetails(context, widget.client, teamId),
                ),
                if (matches.length > 1) ...[
                  const SizedBox(height: 24),
                  _SectionHeading(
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
                          : () => _openMatchDetails(
                              context,
                              widget.client,
                              match,
                            ),
                      onOpenTeam: (teamId) =>
                          _openTeamDetails(context, widget.client, teamId),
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
        const _SectionHeading(title: 'Mercato : les dernières infos'),
        const SizedBox(height: 12),
        TransferCard(transfer: demoTransfers.first, compact: true),
        const SizedBox(height: 24),
        const _DemoNotice(),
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

int _competitionPriority(String name) {
  final normalized = name.toLowerCase();
  if (normalized.contains('champions league')) return 0;
  if (normalized.contains('premier league')) return 1;
  if (normalized.contains('la liga') ||
      normalized.contains('primera division')) {
    return 2;
  }
  if (normalized.contains('serie a')) return 3;
  if (normalized.contains('bundesliga')) return 4;
  if (normalized.contains('ligue 1')) return 5;
  if (normalized.contains('europa league')) return 6;
  if (normalized.contains('conference league')) return 7;
  if (normalized.contains('nations league') ||
      normalized.contains('european championship')) {
    return 8;
  }
  if (normalized.contains('ligue 2') ||
      normalized.contains('championship') ||
      normalized.contains('segunda division')) {
    return 9;
  }
  return 100;
}

int _compareMatches(Match left, Match right) {
  final priority = _competitionPriority(
    left.league,
  ).compareTo(_competitionPriority(right.league));
  if (priority != 0) return priority;
  final league = left.league.compareTo(right.league);
  if (league != 0) return league;
  return (left.kickoffAt ?? DateTime(9999)).compareTo(
    right.kickoffAt ?? DateTime(9999),
  );
}

void _openMatchDetails(
  BuildContext context,
  SupabaseClient client,
  Match match,
) {
  final matchId = match.id;
  if (matchId == null) return;
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => MatchDetailsPage(client: client, matchId: matchId),
    ),
  );
}

void _openTeamDetails(
  BuildContext context,
  SupabaseClient client,
  String teamId,
) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => TeamDetailsPage(client: client, teamId: teamId),
    ),
  );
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
                const _LiveBadge(label: 'PROCHAIN MATCH'),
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
                  child: _TeamColumn(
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
                  child: _TeamColumn(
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

class _TeamColumn extends StatelessWidget {
  const _TeamColumn({
    required this.code,
    required this.name,
    this.logoUrl,
    this.alignEnd = false,
    this.onTap,
  });
  final String code;
  final String name;
  final String? logoUrl;
  final bool alignEnd;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(
          crossAxisAlignment: alignEnd
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            _TeamBadge(code: code, logoUrl: logoUrl, large: true),
            const SizedBox(height: 8),
            Text(
              name,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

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
      _showMessage(context, 'Connecte-toi pour enregistrer un favori.');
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
        _showMessage(
          context,
          'Impossible de modifier le favori : ${error.message}',
        );
      }
    } on Exception catch (error) {
      if (mounted) {
        _showMessage(context, 'Erreur réseau : $error');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return _PageScaffold(
      children: [
        const _PageHeading(
          eyebrow: 'CALENDRIER',
          title: 'Les matchs',
          subtitle: 'Rencontres et pronostics publiés depuis FooTransfert.',
        ),
        const SizedBox(height: 20),
        _FilterChips(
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
        const _Panel(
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
              return _EmptyState(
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
              if (_filter == 'Demain')
                return DateUtils.isSameDay(kickoff, tomorrow);
              return DateUtils.isSameDay(kickoff, today);
            }).toList();
            matches.sort(_compareMatches);
            if (matches.isEmpty) {
              final isFavorites = _filter == 'Favoris';
              return _EmptyState(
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
                            : () => _openMatchDetails(
                                context,
                                widget.client,
                                match,
                              ),
                        onOpenTeam: (teamId) =>
                            _openTeamDetails(context, widget.client, teamId),
                      ),
                    ),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 10),
        const _DemoNotice(),
      ],
    );
  }
}

class _MatchesData {
  const _MatchesData({required this.matches});

  final List<Match> matches;
}

class MatchCard extends StatelessWidget {
  const MatchCard({
    super.key,
    required this.league,
    required this.time,
    required this.home,
    required this.away,
    required this.homeCode,
    required this.awayCode,
    required this.probability,
    this.homeLogoUrl,
    this.awayLogoUrl,
    this.favorite = false,
    this.onFavorite,
    this.onTap,
    this.onOpenTeam,
    this.homeTeamId,
    this.awayTeamId,
  });

  final String league;
  final String time;
  final String home;
  final String away;
  final String homeCode;
  final String awayCode;
  final String probability;
  final String? homeLogoUrl;
  final String? awayLogoUrl;
  final bool favorite;
  final VoidCallback? onFavorite;
  final VoidCallback? onTap;
  final ValueChanged<String>? onOpenTeam;
  final String? homeTeamId;
  final String? awayTeamId;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: _Panel(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.sports_soccer_rounded,
                    size: 15,
                    color: AppColors.green,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      league,
                      style: TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                  ),
                  Text(
                    time,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (onFavorite != null) ...[
                    const SizedBox(width: 8),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: onFavorite,
                      tooltip: favorite
                          ? 'Retirer des favoris'
                          : 'Ajouter aux favoris',
                      icon: Icon(
                        favorite
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        color: favorite ? AppColors.green : AppColors.muted,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _TeamLine(
                      code: homeCode,
                      name: home,
                      logoUrl: homeLogoUrl,
                      onTap: homeTeamId == null || onOpenTeam == null
                          ? null
                          : () => onOpenTeam!(homeTeamId!),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      'VS',
                      style: TextStyle(color: AppColors.muted, fontSize: 11),
                    ),
                  ),
                  Expanded(
                    child: _TeamLine(
                      code: awayCode,
                      name: away,
                      logoUrl: awayLogoUrl,
                      alignEnd: true,
                      onTap: awayTeamId == null || onOpenTeam == null
                          ? null
                          : () => onOpenTeam!(awayTeamId!),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Text(
                    'Tendance 1 · N · 2',
                    style: TextStyle(color: AppColors.muted, fontSize: 11),
                  ),
                  const Spacer(),
                  Text(
                    probability,
                    style: const TextStyle(
                      color: AppColors.green,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TeamLine extends StatelessWidget {
  const _TeamLine({
    required this.code,
    required this.name,
    this.logoUrl,
    this.alignEnd = false,
    this.onTap,
  });
  final String code;
  final String name;
  final String? logoUrl;
  final bool alignEnd;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final badge = _TeamBadge(code: code, logoUrl: logoUrl);
    final nameWidget = Flexible(
      child: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        textAlign: alignEnd ? TextAlign.right : TextAlign.left,
      ),
    );
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: alignEnd
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          children: alignEnd
              ? [nameWidget, const SizedBox(width: 8), badge]
              : [badge, const SizedBox(width: 8), nameWidget],
        ),
      ),
    );
  }
}

class _TeamBadge extends StatelessWidget {
  const _TeamBadge({required this.code, this.logoUrl, this.large = false});
  final String code;
  final String? logoUrl;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final size = large ? 48.0 : 34.0;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.raised,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.border),
      ),
      child: logoUrl == null || logoUrl!.isEmpty
          ? _codeLabel()
          : ClipOval(
              child: Image.network(
                logoUrl!,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => _codeLabel(),
              ),
            ),
    );
  }

  Widget _codeLabel() => Text(
    code,
    style: TextStyle(
      color: AppColors.white,
      fontSize: large ? 11 : 9,
      fontWeight: FontWeight.w800,
    ),
  );
}

class TransfersPage extends StatelessWidget {
  const TransfersPage({super.key});

  @override
  Widget build(BuildContext context) {
    return _PageScaffold(
      children: [
        const _PageHeading(
          eyebrow: 'MERCATO',
          title: 'Ça bouge.',
          subtitle:
              'Suivez les mouvements et estimez leur impact sur le terrain.',
        ),
        const SizedBox(height: 18),
        const _TransferSummary(),
        const SizedBox(height: 24),
        const _SectionHeading(title: 'Mouvements récents', action: 'Tout voir'),
        const SizedBox(height: 12),
        for (final transfer in demoTransfers)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TransferCard(transfer: transfer),
          ),
        const SizedBox(height: 10),
        const _DemoNotice(),
      ],
    );
  }
}

class _TransferSummary extends StatelessWidget {
  const _TransferSummary();

  @override
  Widget build(BuildContext context) {
    return _Panel(
      padding: const EdgeInsets.all(17),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.green.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.swap_horiz_rounded, color: AppColors.green),
          ),
          const SizedBox(width: 13),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Fenêtre de transferts',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 3),
                Text(
                  '3 mouvements à analyser',
                  style: TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          const _LiveBadge(label: 'DÉMO'),
        ],
      ),
    );
  }
}

class TransferCard extends StatelessWidget {
  const TransferCard({super.key, required this.transfer, this.compact = false});
  final Transfer transfer;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 21,
                backgroundColor: AppColors.raised,
                child: Text(
                  transfer.initials,
                  style: const TextStyle(
                    color: AppColors.green,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      transfer.player,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${transfer.position}  ·  ${transfer.date}',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                transfer.fee,
                style: const TextStyle(
                  color: AppColors.green,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _ClubTag(name: transfer.from),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 9),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  size: 16,
                  color: AppColors.muted,
                ),
              ),
              _ClubTag(name: transfer.to, highlighted: true),
              const Spacer(),
              if (!compact)
                Text(
                  transfer.status,
                  style: const TextStyle(color: AppColors.muted, fontSize: 10),
                ),
            ],
          ),
          if (!compact) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(
                  Icons.insights_rounded,
                  size: 16,
                  color: AppColors.green,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'Impact estimé : ${transfer.impactLabel}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  transfer.impactScore,
                  style: const TextStyle(
                    color: AppColors.green,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: transfer.impactValue,
                minHeight: 5,
                backgroundColor: AppColors.raised,
                color: AppColors.green,
              ),
            ),
          ],
          if (compact)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => _showTransferDetails(context, transfer),
                child: const Text(
                  'Voir l’impact',
                  style: TextStyle(color: AppColors.green),
                ),
              ),
            )
          else
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _showTransferDetails(context, transfer),
                icon: const Icon(Icons.arrow_forward_rounded, size: 15),
                label: const Text('Analyse détaillée'),
                style: TextButton.styleFrom(foregroundColor: AppColors.green),
              ),
            ),
        ],
      ),
    );
  }
}

class _ClubTag extends StatelessWidget {
  const _ClubTag({required this.name, this.highlighted = false});
  final String name;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Flexible(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: highlighted
              ? AppColors.green.withValues(alpha: 0.1)
              : AppColors.raised,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: highlighted
                ? AppColors.green.withValues(alpha: 0.35)
                : AppColors.border,
          ),
        ),
        child: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: highlighted ? AppColors.green : AppColors.white,
          ),
        ),
      ),
    );
  }
}

void _showTransferDetails(BuildContext context, Transfer transfer) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => _TransferImpactSheet(transfer: transfer),
  );
}

class _TransferImpactSheet extends StatelessWidget {
  const _TransferImpactSheet({required this.transfer});
  final Transfer transfer;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 22),
            const _LiveBadge(label: 'ANALYSE D’IMPACT'),
            const SizedBox(height: 12),
            Text(
              transfer.player,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              '${transfer.from}  →  ${transfer.to}',
              style: const TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 22),
            _Panel(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Effet estimé sur l’équipe',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text(
                        transfer.impactScore,
                        style: const TextStyle(
                          color: AppColors.green,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: transfer.impactValue,
                      minHeight: 7,
                      backgroundColor: AppColors.raised,
                      color: AppColors.green,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    transfer.analysis,
                    style: const TextStyle(
                      color: AppColors.muted,
                      height: 1.5,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const _DemoNotice(),
          ],
        ),
      ),
    );
  }
}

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
            'competition:competitions(name),'
            'team_stats:team_match_stats(xg,shots,shots_on_target),'
            'player_stats:player_match_stats(goals,assists,minutes_played,'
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

    var finishedMatches = 0;
    var goals = 0;
    var totalXg = 0.0;
    var teamStatMatches = 0;
    var playerStatMatches = 0;
    final competitionCounts = <String, int>{};
    final players = <String, _PlayerSeasonStats>{};

    for (final rowValue in rows) {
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

      final competition = row['competition'] as Map<String, dynamic>?;
      final competitionName = competition?['name'] as String? ?? 'Compétition';
      competitionCounts.update(
        competitionName,
        (count) => count + 1,
        ifAbsent: () => 1,
      );

      final teamStats = row['team_stats'] as List<dynamic>? ?? const [];
      if (teamStats.isNotEmpty) teamStatMatches++;
      for (final statValue in teamStats) {
        final stat = Map<String, dynamic>.from(statValue);
        final xg = stat['xg'];
        if (xg is num) totalXg += xg.toDouble();
      }

      final playerStats = row['player_stats'] as List<dynamic>? ?? const [];
      if (playerStats.isNotEmpty) playerStatMatches++;
      for (final statValue in playerStats) {
        final stat = Map<String, dynamic>.from(statValue);
        final player = stat['player'] as Map<String, dynamic>?;
        final name = player?['full_name'] as String?;
        if (name == null || name.isEmpty) continue;
        final aggregate = players.putIfAbsent(name, _PlayerSeasonStats.new);
        aggregate.goals += (stat['goals'] as num? ?? 0).toInt();
        aggregate.assists += (stat['assists'] as num? ?? 0).toInt();
        aggregate.minutes += (stat['minutes_played'] as num? ?? 0).toInt();
      }
    }

    final topPlayers = players.entries.toList()
      ..sort((a, b) {
        final goalCompare = b.value.goals.compareTo(a.value.goals);
        if (goalCompare != 0) return goalCompare;
        return b.value.assists.compareTo(a.value.assists);
      });
    final competitions = competitionCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return _StatsSummary(
      matchCount: rows.length,
      finishedMatches: finishedMatches,
      goals: goals,
      totalXg: totalXg,
      teamStatMatches: teamStatMatches,
      playerStatMatches: playerStatMatches,
      topPlayers: topPlayers.take(10).toList(),
      competitions: competitions.take(8).toList(),
    );
  }

  void _refresh({String? period, int? seasonYear, int? month}) {
    setState(() {
      if (period != null) _period = period;
      if (seasonYear != null) _seasonYear = seasonYear;
      if (month != null) _month = month;
      _statsFuture = _loadStats();
    });
  }

  @override
  Widget build(BuildContext context) {
    return _PageScaffold(
      children: [
        const _PageHeading(
          eyebrow: 'DONNÉES DE MATCH',
          title: 'Les chiffres.',
          subtitle: 'Les statistiques synchronisées pour la période choisie.',
        ),
        const SizedBox(height: 18),
        _FilterChips(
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
              return _EmptyState(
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
                    _StatCard(
                      label: 'Matchs terminés',
                      value: '${summary.finishedMatches}',
                      icon: Icons.sports_soccer_rounded,
                    ),
                    _StatCard(
                      label: 'Buts enregistrés',
                      value: '${summary.goals}',
                      icon: Icons.sports_score_rounded,
                    ),
                    _StatCard(
                      label: 'xG équipes',
                      value: summary.totalXg.toStringAsFixed(2),
                      icon: Icons.insights_rounded,
                    ),
                    _StatCard(
                      label: 'Matchs avec stats joueurs',
                      value: '${summary.playerStatMatches}',
                      icon: Icons.groups_rounded,
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                _Panel(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Données disponibles pour ${summary.matchCount} matchs. '
                    'Stats d’équipe : ${summary.teamStatMatches} matchs · '
                    'stats individuelles : ${summary.playerStatMatches} matchs.',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const _SectionHeading(title: 'Meilleurs buteurs synchronisés'),
                const SizedBox(height: 10),
                if (summary.topPlayers.isEmpty)
                  const _EmptyState(
                    icon: Icons.person_search_rounded,
                    title: 'Pas encore de statistiques joueurs',
                    description:
                        'Les fiches individuelles apparaîtront après la synchronisation des matchs terminés.',
                  )
                else
                  _Panel(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Column(
                      children: [
                        for (
                          var index = 0;
                          index < summary.topPlayers.length;
                          index++
                        )
                          _PlayerStatRow(
                            rank: index + 1,
                            name: summary.topPlayers[index].key,
                            goals: summary.topPlayers[index].value.goals,
                            assists: summary.topPlayers[index].value.assists,
                            minutes: summary.topPlayers[index].value.minutes,
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 20),
                const _SectionHeading(title: 'Compétitions présentes'),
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
                      child: _Panel(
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
                          ],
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
    required this.topPlayers,
    required this.competitions,
  });

  final int matchCount;
  final int finishedMatches;
  final int goals;
  final double totalXg;
  final int teamStatMatches;
  final int playerStatMatches;
  final List<MapEntry<String, _PlayerSeasonStats>> topPlayers;
  final List<MapEntry<String, int>> competitions;
}

class _PlayerSeasonStats {
  int goals = 0;
  int assists = 0;
  int minutes = 0;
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
            '$goals buts · $assists passes · ${minutes}′',
            style: const TextStyle(color: AppColors.muted, fontSize: 10),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
  });
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 245,
      child: _Panel(
        padding: const EdgeInsets.all(15),
        child: Row(
          children: [
            Icon(icon, color: AppColors.green, size: 21),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 11,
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

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.client});

  final SupabaseClient client;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  User? _user;
  Future<Map<String, dynamic>?>? _profileFuture;
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    _user = widget.client.auth.currentUser;
    if (_user != null) _profileFuture = _loadProfile(_user!.id);
    _authSubscription = widget.client.auth.onAuthStateChange.listen((state) {
      final user = state.session?.user ?? widget.client.auth.currentUser;
      if (mounted) {
        setState(() {
          _user = user;
          _profileFuture = user == null ? null : _loadProfile(user.id);
        });
      }
    });
  }

  Future<Map<String, dynamic>?> _loadProfile(String userId) async {
    return await widget.client
        .from('profiles')
        .select('display_name,is_premium,premium_until')
        .eq('id', userId)
        .maybeSingle();
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _PageScaffold(
      children: [
        const _PageHeading(
          eyebrow: 'ESPACE PERSONNEL',
          title: 'Mon profil',
          subtitle: 'Vos préférences et votre activité FooTransfert.',
        ),
        const SizedBox(height: 20),
        if (_user == null)
          _AuthPanel(client: widget.client)
        else
          _SignedInProfile(
            client: widget.client,
            user: _user!,
            profileFuture: _profileFuture!,
          ),
        const SizedBox(height: 18),
        const _SectionHeading(title: 'Mes préférences'),
        const SizedBox(height: 8),
        _ProfileOption(
          icon: Icons.notifications_none_rounded,
          title: 'Notifications des matchs',
          onTap: () => _showMessage(
            context,
            'Les notifications seront configurables prochainement.',
          ),
        ),
        _ProfileOption(
          icon: Icons.favorite_border_rounded,
          title: 'Mes équipes favorites',
          onTap: () => _showMessage(
            context,
            'Ajoutez vos équipes favorites depuis la page Matchs.',
          ),
        ),
        _ProfileOption(
          icon: Icons.shield_outlined,
          title: 'Jeu responsable',
          onTap: () => _showMessage(
            context,
            'Les pronostics sont des estimations, pas des garanties.',
          ),
        ),
        const SizedBox(height: 18),
        _Panel(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Icon(Icons.info_outline_rounded, color: AppColors.green),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Les comptes et profils sont gérés par Supabase. Les notifications et les données de démonstration seront connectées dans une prochaine étape.',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 12,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AuthPanel extends StatefulWidget {
  const _AuthPanel({required this.client});

  final SupabaseClient client;

  @override
  State<_AuthPanel> createState() => _AuthPanelState();
}

class _AuthPanelState extends State<_AuthPanel> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _displayNameController = TextEditingController();
  bool _isSignUp = false;
  bool _isLoading = false;
  bool _obscurePassword = true;
  String? _message;
  bool _messageIsError = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _displayNameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isLoading = true;
      _message = null;
    });

    try {
      if (_isSignUp) {
        final response = await widget.client.auth.signUp(
          email: _emailController.text.trim(),
          password: _passwordController.text,
          data: {'display_name': _displayNameController.text.trim()},
        );
        if (response.session == null && mounted) {
          setState(() {
            _message =
                'Compte créé. Vérifie ton adresse e-mail pour le confirmer.';
            _messageIsError = false;
          });
        }
      } else {
        await widget.client.auth.signInWithPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
      }
    } on AuthException catch (error) {
      if (mounted) {
        setState(() {
          _message = error.message;
          _messageIsError = true;
        });
      }
    } on Exception catch (error) {
      if (mounted) {
        setState(() {
          _message = 'Connexion impossible : $error';
          _messageIsError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Panel(
      padding: const EdgeInsets.all(18),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _isSignUp ? 'Créer un compte' : 'Connexion',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 5),
            Text(
              _isSignUp
                  ? 'Retrouve tes favoris sur tous tes appareils.'
                  : 'Connecte-toi pour retrouver tes favoris.',
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
            const SizedBox(height: 16),
            if (_isSignUp) ...[
              TextFormField(
                controller: _displayNameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nom affiché',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
                validator: (value) {
                  final name = value?.trim() ?? '';
                  if (name.isEmpty) return 'Saisis un nom affiché.';
                  if (name.length > 80) return 'Maximum 80 caractères.';
                  return null;
                },
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(
                labelText: 'Adresse e-mail',
                prefixIcon: Icon(Icons.mail_outline_rounded),
              ),
              validator: (value) {
                final email = value?.trim() ?? '';
                if (!email.contains('@') ||
                    email.startsWith('@') ||
                    email.endsWith('@')) {
                  return 'Saisis une adresse e-mail valide.';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              autofillHints: _isSignUp
                  ? const [AutofillHints.newPassword]
                  : const [AutofillHints.password],
              decoration: InputDecoration(
                labelText: 'Mot de passe',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  tooltip: _obscurePassword
                      ? 'Afficher le mot de passe'
                      : 'Masquer le mot de passe',
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              validator: (value) {
                if ((value ?? '').length < 8) {
                  return 'Utilise au moins 8 caractères.';
                }
                return null;
              },
            ),
            if (_message != null) ...[
              const SizedBox(height: 12),
              Text(
                _message!,
                style: TextStyle(
                  color: _messageIsError
                      ? const Color(0xFFFF7B7B)
                      : AppColors.green,
                  fontSize: 12,
                ),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _isLoading ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.green,
                  foregroundColor: AppColors.background,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: _isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.background,
                        ),
                      )
                    : Text(_isSignUp ? 'Créer mon compte' : 'Se connecter'),
              ),
            ),
            Align(
              alignment: Alignment.center,
              child: TextButton(
                onPressed: _isLoading
                    ? null
                    : () => setState(() {
                        _isSignUp = !_isSignUp;
                        _message = null;
                      }),
                child: Text(
                  _isSignUp
                      ? 'J’ai déjà un compte · Se connecter'
                      : 'Nouveau sur FooTransfert ? Créer un compte',
                  style: const TextStyle(color: AppColors.green, fontSize: 12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SignedInProfile extends StatelessWidget {
  const _SignedInProfile({
    required this.client,
    required this.user,
    required this.profileFuture,
  });

  final SupabaseClient client;
  final User user;
  final Future<Map<String, dynamic>?> profileFuture;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      padding: const EdgeInsets.all(18),
      child: FutureBuilder<Map<String, dynamic>?>(
        future: profileFuture,
        builder: (context, snapshot) {
          final profile = snapshot.data;
          final displayName = profile?['display_name'] as String?;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const CircleAvatar(
                    radius: 25,
                    backgroundColor: AppColors.raised,
                    child: Icon(
                      Icons.person_rounded,
                      color: AppColors.green,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayName?.isNotEmpty == true
                              ? displayName!
                              : (user.email ?? 'Supporter Foo'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          user.email ?? 'Compte FooTransfert',
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.science_outlined, color: AppColors.green),
                ],
              ),
              if (snapshot.hasError) ...[
                const SizedBox(height: 12),
                Text(
                  'Profil inaccessible : ${snapshot.error}',
                  style: const TextStyle(
                    color: Color(0xFFFF7B7B),
                    fontSize: 12,
                  ),
                ),
              ] else if (snapshot.connectionState ==
                  ConnectionState.waiting) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(
                  minHeight: 2,
                  color: AppColors.green,
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  const _LiveBadge(label: 'ACCÈS PILOTE'),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () async {
                      try {
                        await client.auth.signOut();
                      } on AuthException catch (error) {
                        if (context.mounted) {
                          _showMessage(context, error.message);
                        }
                      } on Exception catch (error) {
                        if (context.mounted) {
                          _showMessage(
                            context,
                            'Déconnexion impossible : $error',
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.logout_rounded, size: 16),
                    label: const Text('Déconnexion'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ProfileOption extends StatelessWidget {
  const _ProfileOption({
    required this.icon,
    required this.title,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Icon(icon, color: AppColors.green),
      title: Text(
        title,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
    );
  }
}

class _PageScaffold extends StatelessWidget {
  const _PageScaffold({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }
}

class _PageHeading extends StatelessWidget {
  const _PageHeading({
    required this.eyebrow,
    required this.title,
    required this.subtitle,
  });
  final String eyebrow;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          eyebrow,
          style: const TextStyle(
            color: AppColors.green,
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          title,
          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 5),
        Text(
          subtitle,
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 13,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, this.action, this.onTap});
  final String title;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
        ),
        if (action != null)
          TextButton(
            onPressed: onTap ?? () {},
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: Size.zero,
              foregroundColor: AppColors.green,
            ),
            child: Text(action!, style: const TextStyle(fontSize: 11)),
          ),
      ],
    );
  }
}

class _FilterChips extends StatelessWidget {
  const _FilterChips({
    required this.values,
    required this.selected,
    required this.onSelected,
  });
  final List<String> values;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      children: [
        for (final value in values)
          ChoiceChip(
            label: Text(value),
            selected: selected == value,
            onSelected: (_) => onSelected(value),
            showCheckmark: false,
            labelStyle: TextStyle(
              color: selected == value ? AppColors.green : AppColors.muted,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
            backgroundColor: AppColors.surface,
            selectedColor: AppColors.green.withValues(alpha: 0.12),
            side: BorderSide(
              color: selected == value ? AppColors.green : AppColors.border,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
            ),
          ),
      ],
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.green.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: AppColors.green,
          fontWeight: FontWeight.w800,
          fontSize: 9,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class _DemoNotice extends StatelessWidget {
  const _DemoNotice();

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.info_outline_rounded,
          size: 15,
          color: AppColors.muted,
        ),
        const SizedBox(width: 7),
        const Expanded(
          child: Text(
            'Les matchs viennent des données synchronisées. La rubrique Mercato est encore en démonstration.',
            style: TextStyle(color: AppColors.muted, fontSize: 10, height: 1.4),
          ),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.description,
  });
  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      padding: const EdgeInsets.all(28),
      child: Column(
        children: [
          Icon(icon, color: AppColors.green, size: 34),
          const SizedBox(height: 12),
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(
            description,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

void _showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

class Match {
  const Match({
    required this.league,
    required this.time,
    required this.home,
    required this.away,
    required this.homeCode,
    required this.awayCode,
    required this.probability,
    this.homeLogoUrl,
    this.awayLogoUrl,
    this.id,
    this.externalId,
    this.kickoffAt,
    this.status = 'scheduled',
    this.homeScore,
    this.awayScore,
    this.homeTeamId,
    this.awayTeamId,
  });

  factory Match.fromSupabase(Map<String, dynamic> row) {
    final kickoffAt = DateTime.parse(row['kickoff_at'] as String).toLocal();
    final competition = row['competition'] as Map<String, dynamic>?;
    final homeTeam = row['home_team'] as Map<String, dynamic>?;
    final awayTeam = row['away_team'] as Map<String, dynamic>?;
    final homeName = homeTeam?['name'] as String? ?? 'Domicile';
    final awayName = awayTeam?['name'] as String? ?? 'Extérieur';
    final rawPredictions = row['predictions'] as List<dynamic>? ?? const [];

    return Match(
      id: row['id'] as String,
      kickoffAt: kickoffAt,
      league: competition?['name'] as String? ?? 'Compétition',
      time:
          '${kickoffAt.hour.toString().padLeft(2, '0')}:'
          '${kickoffAt.minute.toString().padLeft(2, '0')}',
      home: homeName,
      away: awayName,
      homeCode: _teamCode(homeTeam?['short_name'] as String?, homeName),
      awayCode: _teamCode(awayTeam?['short_name'] as String?, awayName),
      homeLogoUrl: homeTeam?['logo_url'] as String?,
      awayLogoUrl: awayTeam?['logo_url'] as String?,
      probability: _predictionSummary(rawPredictions),
      externalId: row['external_id'] as String?,
      status: row['status'] as String? ?? 'scheduled',
      homeScore: row['home_score'] as int?,
      awayScore: row['away_score'] as int?,
      homeTeamId: homeTeam?['id'] as String?,
      awayTeamId: awayTeam?['id'] as String?,
    );
  }

  static String _teamCode(String? shortName, String name) {
    if (shortName?.trim().isNotEmpty == true) {
      return shortName!.trim().toUpperCase();
    }
    final words = name.trim().split(RegExp(r'\s+'));
    if (words.length > 1) {
      return words.take(3).map((word) => word[0]).join().toUpperCase();
    }
    return name.length <= 3
        ? name.toUpperCase()
        : name.substring(0, 3).toUpperCase();
  }

  static String _predictionSummary(List<dynamic> rows) {
    final oneXTwo = rows
        .whereType<Map<String, dynamic>>()
        .where((row) => row['market'] == '1X2')
        .toList();
    if (oneXTwo.isEmpty) return 'Aucune tendance publiée';

    oneXTwo.sort((a, b) {
      final aDate = DateTime.parse(a['computed_at'] as String);
      final bDate = DateTime.parse(b['computed_at'] as String);
      return bDate.compareTo(aDate);
    });
    final latest = oneXTwo.first;
    final latestAt = latest['computed_at'];
    final modelVersion = latest['model_version'];
    final latestRun = oneXTwo.where(
      (row) =>
          row['computed_at'] == latestAt &&
          row['model_version'] == modelVersion,
    );
    final confidenceByPick = <String, num>{};
    for (final row in latestRun) {
      final confidence = row['confidence'];
      if (confidence is num) {
        confidenceByPick[row['pick'] as String] = confidence;
      }
    }
    if (confidenceByPick.isEmpty) return 'Analyse disponible';

    String format(String pick) {
      final confidence = confidenceByPick[pick];
      return confidence == null ? '—' : '${confidence.round()}%';
    }

    return '1 ${format('HOME')}  ·  N ${format('DRAW')}  ·  2 ${format('AWAY')}';
  }

  final String? id;
  final String? externalId;
  final DateTime? kickoffAt;
  final String status;
  final int? homeScore;
  final int? awayScore;
  final String? homeTeamId;
  final String? awayTeamId;
  final String league;
  final String time;
  final String home;
  final String away;
  final String homeCode;
  final String awayCode;
  final String probability;
  final String? homeLogoUrl;
  final String? awayLogoUrl;
}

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
            return _PageScaffold(
              children: [
                _EmptyState(
                  icon: Icons.cloud_off_rounded,
                  title: 'Fiche indisponible',
                  description: '${snapshot.error}',
                ),
              ],
            );
          }
          final row = snapshot.data;
          if (row == null) {
            return const _PageScaffold(
              children: [
                _EmptyState(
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
    final teamStats = _asMapList(row['team_stats']);
    final playerStats = _asMapList(row['player_stats'])
      ..sort((a, b) {
        final goals = _intValue(b['goals']).compareTo(_intValue(a['goals']));
        return goals != 0
            ? goals
            : _intValue(b['assists']).compareTo(_intValue(a['assists']));
      });
    final events = _asMapList(row['events']);
    final homeTeam = _asMap(row['home_team']);
    final awayTeam = _asMap(row['away_team']);
    final status = _matchStatusLabel(match.status);
    final hasScore = match.homeScore != null && match.awayScore != null;

    return _PageScaffold(
      children: [
        _PageHeading(
          eyebrow: match.league.toUpperCase(),
          title: 'La fiche du match',
          subtitle: '${_formatMatchDate(match.kickoffAt)} · $status',
        ),
        const SizedBox(height: 18),
        _Panel(
          padding: const EdgeInsets.all(18),
          child: Column(
            children: [
              Row(
                children: [
                  _LiveBadge(label: status.toUpperCase()),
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
                    child: _TeamColumn(
                      code: match.homeCode,
                      name: match.home,
                      logoUrl: match.homeLogoUrl,
                      onTap: match.homeTeamId == null
                          ? null
                          : () => _openTeamDetails(
                              context,
                              widget.client,
                              match.homeTeamId!,
                            ),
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
                    child: _TeamColumn(
                      code: match.awayCode,
                      name: match.away,
                      logoUrl: match.awayLogoUrl,
                      alignEnd: true,
                      onTap: match.awayTeamId == null
                          ? null
                          : () => _openTeamDetails(
                              context,
                              widget.client,
                              match.awayTeamId!,
                            ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                '${match.league} · ${_formatMatchDate(match.kickoffAt)}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _SectionHeading(title: 'Tendance 1 · N · 2'),
        const SizedBox(height: 9),
        _Panel(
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
        const _SectionHeading(title: 'Statistiques des équipes'),
        const SizedBox(height: 9),
        if (teamStats.isEmpty)
          const _EmptyState(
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
        const _SectionHeading(title: 'Joueurs'),
        const SizedBox(height: 9),
        if (playerStats.isEmpty)
          const _Panel(
            child: Text(
              'Les minutes, buts et passes décisives seront affichés lorsque la feuille de match sera disponible.',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          )
        else
          _Panel(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(
              children: [
                for (final playerRow in playerStats.take(12))
                  _MatchPlayerRow(row: playerRow),
              ],
            ),
          ),
        const SizedBox(height: 18),
        const _SectionHeading(title: 'Événements'),
        const SizedBox(height: 9),
        if (events.isEmpty)
          const _Panel(
            child: Text(
              'Aucun événement enregistré pour le moment.',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          )
        else
          _Panel(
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

    return _Panel(
      child: Column(
        children: [
          _CompareStatRow(
            label: 'Possession',
            home: format(homeStats?['possession'], suffix: '%'),
            away: format(awayStats?['possession'], suffix: '%'),
          ),
          _CompareStatRow(
            label: 'Tirs',
            home: format(homeStats?['shots']),
            away: format(awayStats?['shots']),
          ),
          _CompareStatRow(
            label: 'Tirs cadrés',
            home: format(homeStats?['shots_on_target']),
            away: format(awayStats?['shots_on_target']),
          ),
          _CompareStatRow(
            label: 'xG',
            home: format(homeStats?['xg']),
            away: format(awayStats?['xg']),
          ),
        ],
      ),
    );
  }
}

class _CompareStatRow extends StatelessWidget {
  const _CompareStatRow({
    required this.label,
    required this.home,
    required this.away,
  });

  final String label;
  final String home;
  final String away;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Expanded(
            child: Text(
              home,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          Expanded(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ),
          Expanded(
            child: Text(
              away,
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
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
    final player = _asMap(row['player']);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(player?['full_name'] as String? ?? 'Joueur'),
      subtitle: Text('${_intValue(row['minutes_played'])} min'),
      trailing: Text(
        '${_intValue(row['goals'])} buts · ${_intValue(row['assists'])} pd',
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
            return _PageScaffold(
              children: [
                _EmptyState(
                  icon: Icons.cloud_off_rounded,
                  title: 'Équipe indisponible',
                  description: '${snapshot.error}',
                ),
              ],
            );
          }
          final data = snapshot.data;
          if (data == null) {
            return const _PageScaffold(
              children: [
                _EmptyState(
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
    final team = _asMap(data['team'])!;
    final matches = _asMapList(
      data['matches'],
    ).map(Match.fromSupabase).toList();
    final stats = _asMapList(data['stats']);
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

    return _PageScaffold(
      children: [
        Row(
          children: [
            _TeamBadge(
              code: Match._teamCode(team['short_name'] as String?, teamName),
              logoUrl: team['logo_url'] as String?,
              large: true,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _PageHeading(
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
            _StatCard(
              label: 'Victoires',
              value: '$wins',
              icon: Icons.check_circle_outline_rounded,
            ),
            _StatCard(
              label: 'Nuls',
              value: '$draws',
              icon: Icons.remove_circle_outline_rounded,
            ),
            _StatCard(
              label: 'Défaites',
              value: '$losses',
              icon: Icons.cancel_outlined,
            ),
            _StatCard(
              label: 'Buts',
              value: '$goalsFor - $goalsAgainst',
              icon: Icons.sports_score_rounded,
            ),
          ],
        ),
        const SizedBox(height: 16),
        const _SectionHeading(title: 'Statistiques enregistrées'),
        const SizedBox(height: 9),
        _Panel(
          child: Column(
            children: [
              _CompareStatRow(
                label: 'xG moyen',
                home: averageXg == null ? '—' : averageXg.toStringAsFixed(2),
                away: '${stats.where((row) => row['xg'] is num).length} matchs',
              ),
              _CompareStatRow(
                label: 'Possession moyenne',
                home: averagePossession == null
                    ? '—'
                    : '${averagePossession.toStringAsFixed(1)}%',
                away:
                    '${stats.where((row) => row['possession'] is num).length} matchs',
              ),
              _CompareStatRow(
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
        const _SectionHeading(title: 'Forme récente'),
        const SizedBox(height: 9),
        if (recent.isEmpty)
          const _EmptyState(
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
                time: _formatMatchDate(match.kickoffAt),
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
                    : () => _openMatchDetails(context, widget.client, match),
                onOpenTeam: (teamId) =>
                    _openTeamDetails(context, widget.client, teamId),
              ),
            ),
        if (upcoming.isNotEmpty) ...[
          const SizedBox(height: 16),
          const _SectionHeading(title: 'Prochains matchs'),
          const SizedBox(height: 9),
          for (final match in upcoming.take(5))
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: MatchCard(
                league: match.league,
                time: _formatMatchDate(match.kickoffAt),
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
                    : () => _openMatchDetails(context, widget.client, match),
                onOpenTeam: (teamId) =>
                    _openTeamDetails(context, widget.client, teamId),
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

Map<String, dynamic>? _asMap(dynamic value) =>
    value is Map<String, dynamic> ? value : null;

List<Map<String, dynamic>> _asMapList(dynamic value) {
  if (value is! List) return [];
  return value.whereType<Map>().map(Map<String, dynamic>.from).toList();
}

int _intValue(dynamic value) => value is num ? value.toInt() : 0;

String _matchStatusLabel(String status) => switch (status) {
  'live' => 'En direct',
  'finished' => 'Terminé',
  'postponed' => 'Reporté',
  'cancelled' => 'Annulé',
  _ => 'À venir',
};

String _formatMatchDate(DateTime? date) {
  if (date == null) return 'Horaire à confirmer';
  const weekdays = [
    'lundi',
    'mardi',
    'mercredi',
    'jeudi',
    'vendredi',
    'samedi',
    'dimanche',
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

class Transfer {
  const Transfer({
    required this.player,
    required this.initials,
    required this.position,
    required this.date,
    required this.from,
    required this.to,
    required this.fee,
    required this.status,
    required this.impactLabel,
    required this.impactScore,
    required this.impactValue,
    required this.analysis,
  });

  final String player;
  final String initials;
  final String position;
  final String date;
  final String from;
  final String to;
  final String fee;
  final String status;
  final String impactLabel;
  final String impactScore;
  final double impactValue;
  final String analysis;
}

const demoTransfers = [
  Transfer(
    player: 'Noah Diallo',
    initials: 'ND',
    position: 'Milieu offensif',
    date: 'Aujourd’hui',
    from: 'Lyon',
    to: 'Marseille',
    fee: '€ 28 M',
    status: 'Officiel',
    impactLabel: 'Création offensive',
    impactScore: '+18%',
    impactValue: 0.72,
    analysis:
        'Profil créatif et volume de passes vers l’avant élevés. Dans ce scénario de démonstration, son arrivée renforce la création entre les lignes et apporte une option supplémentaire sur coups de pied arrêtés.',
  ),
  Transfer(
    player: 'Ethan Costa',
    initials: 'EC',
    position: 'Ailier droit',
    date: 'Hier',
    from: 'Porto',
    to: 'Arsenal',
    fee: '€ 42 M',
    status: 'Signé',
    impactLabel: 'Menace sur les ailes',
    impactScore: '+12%',
    impactValue: 0.58,
    analysis:
        'Un ailier capable de prendre la profondeur peut étirer les blocs défensifs. L’effet dépendra du temps d’adaptation et de la complémentarité avec les joueurs déjà en place.',
  ),
  Transfer(
    player: 'Lucas Morel',
    initials: 'LM',
    position: 'Défenseur central',
    date: 'Il y a 2 jours',
    from: 'Monaco',
    to: 'Inter',
    fee: '€ 19 M',
    status: 'Officiel',
    impactLabel: 'Solidité défensive',
    impactScore: '+9%',
    impactValue: 0.43,
    analysis:
        'Ce transfert fictif illustre un renfort de profondeur en défense. La contribution estimée porte surtout sur la rotation de l’effectif et la couverture des absences.',
  ),
];
