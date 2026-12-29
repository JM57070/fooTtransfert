import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_colors.dart';
import '../widgets/common_widgets.dart';
import 'home_page.dart';
import 'matches_page.dart';
import 'profile_page.dart';
import 'statistics_page.dart';
import 'transfers_page.dart';

class _Destination {
  const _Destination(this.label, this.icon);
  final String label;
  final IconData icon;
}

const _destinations = [
  _Destination('Accueil', Icons.home_rounded),
  _Destination('Matchs', Icons.sports_soccer_rounded),
  _Destination('Transferts', Icons.swap_horiz_rounded),
  _Destination('Stats', Icons.bar_chart_rounded),
  _Destination('Profil', Icons.person_rounded),
];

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
                showMessage(context, 'Aucune nouvelle notification.'),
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
