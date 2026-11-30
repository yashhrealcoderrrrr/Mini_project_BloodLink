import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/backend.dart';
import 'data/firebase_backend.dart';
import 'data/local_backend.dart';
import 'engine/settings.dart';
import 'firebase_options.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SettingsStore.load();

  Backend? backend;
  const forceLocal = bool.fromEnvironment('USE_LOCAL');
  if (!forceLocal) {
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      backend = FirebaseBackend();
    } catch (e) {
      debugPrint('Firebase unavailable, using the offline demo backend: $e');
    }
  }
  backend ??= await LocalBackend.create();

  final Backend chosen = backend;
  runApp(
    ChangeNotifierProvider<AppState>(
      create: (_) => AppState(chosen)..init(),
      child: const BloodLinkApp(),
    ),
  );
}
