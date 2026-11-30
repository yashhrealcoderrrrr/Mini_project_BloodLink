import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme.dart';
import 'home_screen.dart';
import 'incoming_screen.dart';
import 'profile_screen.dart';
import 'request_screen.dart';
import 'status_screen.dart';

/// 4 tabs (Home, Requests, Status, Profile) with a centre red + button.
class HomeShell extends StatelessWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final pending = app.pendingAlerts.length;
    final searching = app.hasSearching;
    final tab = app.tab;

    return PopScope(
      canPop: tab == Tabs.home,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) context.read<AppState>().goTab(Tabs.home);
      },
      child: Scaffold(
        backgroundColor: BL.paper,
        body: IndexedStack(
          index: tab,
          children: [
            const HomeScreen(),
            const IncomingScreen(),
            StatusScreen(
              key: ValueKey<String>(app.statusRequestId ?? 'latest'),
              requestId: app.statusRequestId,
            ),
            const ProfileScreen(),
          ],
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
        floatingActionButton: FloatingActionButton(
          tooltip: 'Request blood',
          backgroundColor: BL.blood,
          foregroundColor: Colors.white,
          elevation: 3,
          shape: const CircleBorder(),
          onPressed: () {
            Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RequestScreen()));
          },
          child: const Icon(Icons.add_rounded, size: 30),
        ),
        bottomNavigationBar: BottomAppBar(
          color: BL.surface,
          surfaceTintColor: Colors.transparent,
          shape: const CircularNotchedRectangle(),
          notchMargin: 6,
          height: 64,
          padding: EdgeInsets.zero,
          child: Row(
            children: [
              Expanded(
                child: _TabButton(
                  icon: Icons.home_rounded,
                  label: 'Home',
                  selected: tab == Tabs.home,
                  onTap: () => app.goTab(Tabs.home),
                ),
              ),
              Expanded(
                child: _TabButton(
                  icon: Icons.notifications_rounded,
                  label: 'Requests',
                  selected: tab == Tabs.incoming,
                  badgeCount: pending,
                  onTap: () => app.goTab(Tabs.incoming),
                ),
              ),
              const SizedBox(width: 72),
              Expanded(
                child: _TabButton(
                  icon: Icons.track_changes_rounded,
                  label: 'Status',
                  selected: tab == Tabs.status,
                  dot: searching,
                  onTap: () => app.goTab(Tabs.status),
                ),
              ),
              Expanded(
                child: _TabButton(
                  icon: Icons.person_rounded,
                  label: 'Profile',
                  selected: tab == Tabs.profile,
                  onTap: () => app.goTab(Tabs.profile),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
    this.dot = false,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badgeCount;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final color = selected ? BL.blood : BL.muted;
    Widget ic = Icon(icon, size: 24, color: color);
    if (badgeCount > 0) {
      ic = Badge(
        backgroundColor: BL.blood,
        textColor: Colors.white,
        label: Text('$badgeCount'),
        child: ic,
      );
    } else if (dot) {
      ic = Badge(backgroundColor: BL.blood, child: ic);
    }
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 64,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ic,
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: bodyText(size: 11, weight: FontWeight.w600, color: color),
            ),
          ],
        ),
      ),
    );
  }
}
