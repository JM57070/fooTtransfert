import 'package:flutter/material.dart';

void main() {
  runApp(const FooTransfertApp());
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
  const FooTransfertApp({super.key});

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
      home: const AppShell(),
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
  const AppShell({super.key});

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
          HomePage(onOpenMatches: () => _selectTab(1)),
          const MatchesPage(),
          const TransfersPage(),
          const StatisticsPage(),
          const ProfilePage(),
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
            onPressed: () => _showMessage(context, 'Aucune nouvelle notification.'),
            icon: const Icon(Icons.notifications_none_rounded),
          ),
          const SizedBox(width: 8),
          const CircleAvatar(
            radius: 17,
            backgroundColor: AppColors.raised,
            child: Icon(Icons.person_outline_rounded, size: 19, color: AppColors.green),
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
          child: const Icon(Icons.sports_soccer_rounded, color: AppColors.green, size: 23),
        ),
        const SizedBox(width: 10),
        const Text('Foo', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const Text(
          'Transfert',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.green),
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

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.onOpenMatches});
  final VoidCallback onOpenMatches;

  @override
  Widget build(BuildContext context) {
    return _PageScaffold(
      children: [
        const _PageHeading(
          eyebrow: 'LUNDI 28 DÉCEMBRE',
          title: 'Le foot, en clair.',
          subtitle: 'Pronostics, chiffres clés et mouvements du mercato.',
        ),
        const SizedBox(height: 22),
        _FeaturedMatch(onOpenMatches: onOpenMatches),
        const SizedBox(height: 28),
        _SectionHeading(title: 'À suivre aujourd’hui', action: 'Tous les matchs', onTap: onOpenMatches),
        const SizedBox(height: 12),
        const MatchCard(
          league: 'Premier League',
          time: '18:30',
          home: 'Arsenal',
          away: 'Manchester City',
          homeCode: 'ARS',
          awayCode: 'MCI',
          probability: '42%  ·  28%  ·  30%',
        ),
        const SizedBox(height: 10),
        const MatchCard(
          league: 'Ligue 1',
          time: '21:00',
          home: 'Marseille',
          away: 'Lyon',
          homeCode: 'OM',
          awayCode: 'OL',
          probability: '46%  ·  27%  ·  27%',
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

class _FeaturedMatch extends StatelessWidget {
  const _FeaturedMatch({required this.onOpenMatches});
  final VoidCallback onOpenMatches;

  @override
  Widget build(BuildContext context) {
    return Container(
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
              const _LiveBadge(label: 'À LA UNE'),
              const Spacer(),
              Text('Ligue des Champions', style: TextStyle(color: AppColors.muted, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              const Expanded(child: _TeamColumn(code: 'PSG', name: 'Paris SG')),
              Column(
                children: [
                  Text('DEMAIN · 21:00', style: TextStyle(color: AppColors.muted, fontSize: 10)),
                  const SizedBox(height: 8),
                  const Text(
                    'VS',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.muted),
                  ),
                ],
              ),
              const Expanded(child: _TeamColumn(code: 'RMA', name: 'Real Madrid', alignEnd: true)),
            ],
          ),
          const SizedBox(height: 21),
          Row(
            children: [
              const Icon(Icons.auto_awesome_rounded, color: AppColors.green, size: 17),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Tendance Foo : PSG ou nul',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
              Text('1  ·  N  ·  2', style: TextStyle(color: AppColors.muted, fontSize: 11)),
            ],
          ),
          const SizedBox(height: 10),
          const _ProbabilityBar(values: [0.39, 0.28, 0.33]),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: onOpenMatches,
              icon: const Icon(Icons.arrow_forward_rounded, size: 17),
              label: const Text('Voir l’analyse'),
              style: TextButton.styleFrom(foregroundColor: AppColors.green),
            ),
          ),
        ],
      ),
    );
  }
}

class _TeamColumn extends StatelessWidget {
  const _TeamColumn({required this.code, required this.name, this.alignEnd = false});
  final String code;
  final String name;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        _TeamBadge(code: code, large: true),
        const SizedBox(height: 8),
        Text(name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
      ],
    );
  }
}

class MatchesPage extends StatefulWidget {
  const MatchesPage({super.key});

  @override
  State<MatchesPage> createState() => _MatchesPageState();
}

class _MatchesPageState extends State<MatchesPage> {
  String _filter = 'Aujourd’hui';
  final Set<String> _favorites = {};

  @override
  Widget build(BuildContext context) {
    final matches = _filter == 'Favoris'
        ? demoMatches.where((match) => _favorites.contains(match.homeCode)).toList()
        : demoMatches;
    return _PageScaffold(
      children: [
        const _PageHeading(
          eyebrow: 'CALENDRIER',
          title: 'Les matchs',
          subtitle: 'Les affiches à venir et leurs tendances statistiques.',
        ),
        const SizedBox(height: 20),
        _FilterChips(
          values: const ['Aujourd’hui', 'Demain', 'Favoris'],
          selected: _filter,
          onSelected: (value) => setState(() => _filter = value),
        ),
        const SizedBox(height: 18),
        if (matches.isEmpty)
          const _EmptyState(
            icon: Icons.star_border_rounded,
            title: 'Aucun match favori',
            description: 'Touchez l’étoile d’un match pour le retrouver ici.',
          )
        else
          for (final match in matches)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: MatchCard(
                league: match.league,
                time: match.time,
                home: match.home,
                away: match.away,
                homeCode: match.homeCode,
                awayCode: match.awayCode,
                probability: match.probability,
                favorite: _favorites.contains(match.homeCode),
                onFavorite: () => setState(() {
                  if (!_favorites.add(match.homeCode)) _favorites.remove(match.homeCode);
                }),
              ),
            ),
        const SizedBox(height: 10),
        const _DemoNotice(),
      ],
    );
  }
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
    this.favorite = false,
    this.onFavorite,
  });

  final String league;
  final String time;
  final String home;
  final String away;
  final String homeCode;
  final String awayCode;
  final String probability;
  final bool favorite;
  final VoidCallback? onFavorite;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.sports_soccer_rounded, size: 15, color: AppColors.green),
              const SizedBox(width: 7),
              Expanded(
                child: Text(league, style: TextStyle(color: AppColors.muted, fontSize: 12)),
              ),
              Text(time, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              if (onFavorite != null) ...[
                const SizedBox(width: 8),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: onFavorite,
                  tooltip: favorite ? 'Retirer des favoris' : 'Ajouter aux favoris',
                  icon: Icon(
                    favorite ? Icons.star_rounded : Icons.star_border_rounded,
                    color: favorite ? AppColors.green : AppColors.muted,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _TeamLine(code: homeCode, name: home)),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text('VS', style: TextStyle(color: AppColors.muted, fontSize: 11)),
              ),
              Expanded(child: _TeamLine(code: awayCode, name: away, alignEnd: true)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Text('Tendance 1 · N · 2', style: TextStyle(color: AppColors.muted, fontSize: 11)),
              const Spacer(),
              Text(
                probability,
                style: const TextStyle(color: AppColors.green, fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TeamLine extends StatelessWidget {
  const _TeamLine({required this.code, required this.name, this.alignEnd = false});
  final String code;
  final String name;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final badge = _TeamBadge(code: code);
    final nameWidget = Flexible(
      child: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        textAlign: alignEnd ? TextAlign.right : TextAlign.left,
      ),
    );
    return Row(
      mainAxisAlignment: alignEnd ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: alignEnd
          ? [nameWidget, const SizedBox(width: 8), badge]
          : [badge, const SizedBox(width: 8), nameWidget],
    );
  }
}

class _TeamBadge extends StatelessWidget {
  const _TeamBadge({required this.code, this.large = false});
  final String code;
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
      child: Text(
        code,
        style: TextStyle(
          color: AppColors.white,
          fontSize: large ? 11 : 9,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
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
          subtitle: 'Suivez les mouvements et estimez leur impact sur le terrain.',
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
                Text('Fenêtre de transferts', style: TextStyle(fontWeight: FontWeight.w700)),
                SizedBox(height: 3),
                Text('3 mouvements à analyser', style: TextStyle(color: AppColors.muted, fontSize: 12)),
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
                  style: const TextStyle(color: AppColors.green, fontSize: 12, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(transfer.player, style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    Text(
                      '${transfer.position}  ·  ${transfer.date}',
                      style: const TextStyle(color: AppColors.muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              Text(
                transfer.fee,
                style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w800, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _ClubTag(name: transfer.from),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 9),
                child: Icon(Icons.arrow_forward_rounded, size: 16, color: AppColors.muted),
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
                const Icon(Icons.insights_rounded, size: 16, color: AppColors.green),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'Impact estimé : ${transfer.impactLabel}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  transfer.impactScore,
                  style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w800),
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
                child: const Text('Voir l’impact', style: TextStyle(color: AppColors.green)),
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
          color: highlighted ? AppColors.green.withValues(alpha: 0.1) : AppColors.raised,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: highlighted ? AppColors.green.withValues(alpha: 0.35) : AppColors.border),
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
                decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(4)),
              ),
            ),
            const SizedBox(height: 22),
            const _LiveBadge(label: 'ANALYSE D’IMPACT'),
            const SizedBox(height: 12),
            Text(transfer.player, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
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
                      const Expanded(child: Text('Effet estimé sur l’équipe', style: TextStyle(fontWeight: FontWeight.w700))),
                      Text(
                        transfer.impactScore,
                        style: const TextStyle(color: AppColors.green, fontSize: 20, fontWeight: FontWeight.w800),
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
                    style: const TextStyle(color: AppColors.muted, height: 1.5, fontSize: 13),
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

class StatisticsPage extends StatelessWidget {
  const StatisticsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return _PageScaffold(
      children: [
        const _PageHeading(
          eyebrow: 'VUE D’ENSEMBLE',
          title: 'Les chiffres.',
          subtitle: 'Des repères simples pour mieux lire la saison.',
        ),
        const SizedBox(height: 20),
        const Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _StatCard(label: 'Matchs analysés', value: '128', icon: Icons.sports_soccer_rounded),
            _StatCard(label: 'Pronostics justes', value: '64%', icon: Icons.track_changes_rounded),
            _StatCard(label: 'Transferts suivis', value: '36', icon: Icons.swap_horiz_rounded),
            _StatCard(label: 'Tendance mercato', value: '+12%', icon: Icons.trending_up_rounded),
          ],
        ),
        const SizedBox(height: 20),
        _Panel(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Précision des tendances', style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              const Text('Exemple de progression sur 6 journées', style: TextStyle(color: AppColors.muted, fontSize: 12)),
              const SizedBox(height: 20),
              SizedBox(
                height: 185,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: const [
                    _ChartBar(label: 'J1', height: 48, value: '52%'),
                    _ChartBar(label: 'J2', height: 72, value: '58%'),
                    _ChartBar(label: 'J3', height: 62, value: '55%'),
                    _ChartBar(label: 'J4', height: 96, value: '61%'),
                    _ChartBar(label: 'J5', height: 82, value: '59%'),
                    _ChartBar(label: 'J6', height: 122, value: '64%'),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const _SectionHeading(title: 'Ligues les plus suivies'),
        const SizedBox(height: 12),
        const _LeagueRow(name: 'Premier League', count: '42 matchs', value: 0.82),
        const _LeagueRow(name: 'Ligue 1', count: '36 matchs', value: 0.66),
        const _LeagueRow(name: 'Liga', count: '28 matchs', value: 0.52),
        const SizedBox(height: 10),
        const _DemoNotice(),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value, required this.icon});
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
                  Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 11)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChartBar extends StatelessWidget {
  const _ChartBar({required this.label, required this.height, required this.value});
  final String label;
  final double height;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(value, style: const TextStyle(color: AppColors.muted, fontSize: 9)),
            const SizedBox(height: 5),
            Container(
              height: height,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(7)),
                gradient: const LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Color(0xFF087D66), AppColors.green],
                ),
              ),
            ),
            const SizedBox(height: 7),
            Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 10)),
          ],
        ),
      ),
    );
  }
}

class _LeagueRow extends StatelessWidget {
  const _LeagueRow({required this.name, required this.count, required this.value});
  final String name;
  final String count;
  final double value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Expanded(flex: 2, child: Text(name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
          Expanded(
            flex: 3,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                value: value,
                minHeight: 6,
                backgroundColor: AppColors.raised,
                color: AppColors.green,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(count, style: const TextStyle(color: AppColors.muted, fontSize: 11)),
        ],
      ),
    );
  }
}

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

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
        _Panel(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              const CircleAvatar(
                radius: 27,
                backgroundColor: AppColors.raised,
                child: Icon(Icons.person_rounded, color: AppColors.green, size: 27),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Supporter Foo', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    SizedBox(height: 4),
                    Text('Compte de démonstration', style: TextStyle(color: AppColors.muted, fontSize: 12)),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Modifier le profil',
                onPressed: () => _showMessage(context, 'La gestion de compte sera disponible prochainement.'),
                icon: const Icon(Icons.edit_outlined, color: AppColors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const _SectionHeading(title: 'Mes préférences'),
        const SizedBox(height: 8),
        _ProfileOption(
          icon: Icons.notifications_none_rounded,
          title: 'Notifications des matchs',
          onTap: () => _showMessage(context, 'Les notifications seront configurables prochainement.'),
        ),
        _ProfileOption(
          icon: Icons.favorite_border_rounded,
          title: 'Mes équipes favorites',
          onTap: () => _showMessage(context, 'Ajoutez vos équipes favorites depuis la page Matchs.'),
        ),
        _ProfileOption(
          icon: Icons.shield_outlined,
          title: 'Jeu responsable',
          onTap: () => _showMessage(context, 'Les pronostics sont des estimations, pas des garanties.'),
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
                  'FooTransfert est un prototype. Les comptes, données en direct et notifications ne sont pas encore connectés.',
                  style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.45),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProfileOption extends StatelessWidget {
  const _ProfileOption({required this.icon, required this.title, required this.onTap});
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Icon(icon, color: AppColors.green),
      title: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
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
  const _PageHeading({required this.eyebrow, required this.title, required this.subtitle});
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
        Text(title, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
        const SizedBox(height: 5),
        Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 13, height: 1.4)),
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
        Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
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
  const _FilterChips({required this.values, required this.selected, required this.onSelected});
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
            side: BorderSide(color: selected == value ? AppColors.green : AppColors.border),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          ),
      ],
    );
  }
}

class _ProbabilityBar extends StatelessWidget {
  const _ProbabilityBar({required this.values});
  final List<double> values;

  @override
  Widget build(BuildContext context) {
    const colors = [AppColors.green, Color(0xFF73849A), Color(0xFF279B7E)];
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        height: 8,
        child: Row(
          children: [
            for (var index = 0; index < values.length; index++)
              Expanded(
                flex: (values[index] * 100).round(),
                child: Container(color: colors[index]),
              ),
          ],
        ),
      ),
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
        const Icon(Icons.info_outline_rounded, size: 15, color: AppColors.muted),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            'Maquette interactive : contenus et estimations affichés à titre d’exemple, sans données en direct.',
            style: TextStyle(color: AppColors.muted, fontSize: 10, height: 1.4),
          ),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.title, required this.description});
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
          Text(description, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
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
  });

  final String league;
  final String time;
  final String home;
  final String away;
  final String homeCode;
  final String awayCode;
  final String probability;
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

const demoMatches = [
  Match(
    league: 'Premier League',
    time: '18:30',
    home: 'Arsenal',
    away: 'Manchester City',
    homeCode: 'ARS',
    awayCode: 'MCI',
    probability: '42%  ·  28%  ·  30%',
  ),
  Match(
    league: 'Ligue 1',
    time: '21:00',
    home: 'Marseille',
    away: 'Lyon',
    homeCode: 'OM',
    awayCode: 'OL',
    probability: '46%  ·  27%  ·  27%',
  ),
  Match(
    league: 'La Liga',
    time: '20:00',
    home: 'Real Madrid',
    away: 'Atlético Madrid',
    homeCode: 'RMA',
    awayCode: 'ATM',
    probability: '51%  ·  25%  ·  24%',
  ),
  Match(
    league: 'Serie A',
    time: '19:45',
    home: 'Inter',
    away: 'Juventus',
    homeCode: 'INT',
    awayCode: 'JUV',
    probability: '44%  ·  30%  ·  26%',
  ),
];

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
