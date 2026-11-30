import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'screens/setup_screen.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/banner_host.dart';
import 'widgets/toast_host.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

class BloodLinkApp extends StatelessWidget {
  const BloodLinkApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BloodLink',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      navigatorKey: navigatorKey,
      builder: (context, child) {
        return Stack(
          fit: StackFit.expand,
          children: [
            if (child != null) child,
            BannerHost(onOpen: (e) {
              final app = context.read<AppState>();
              final tab = e.tab;
              if (tab == null) return;
              navigatorKey.currentState?.popUntil((r) => r.isFirst);
              app.goTab(tab);
            }),
            const ToastHost(),
          ],
        );
      },
      home: const RootGate(),
    );
  }
}

/// Splash -> login -> name setup -> home shell.
class RootGate extends StatelessWidget {
  const RootGate({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (!app.authReady) return const _Splash();
    if (app.user == null) return const LoginScreen();
    if (!app.profileReady) return const _Splash();
    final p = app.profile;
    if (p == null || p.name.trim().isEmpty) return const SetupScreen();
    return const HomeShell();
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: BL.blood,
      body: Center(
        child: Icon(Icons.water_drop, color: Colors.white, size: 64),
      ),
    );
  }
}
