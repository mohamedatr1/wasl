import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'core/config/app_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppConfig.assertReleaseBaseUrl(
    AppConfig.apiBaseUrl,
    isRelease: kReleaseMode,
    // Dev-only escape hatch (e.g. local web screenshots against a plain-HTTP
    // localhost API). Never set for store/release builds.
    allowInsecure: const bool.fromEnvironment('ALLOW_INSECURE_API'),
  );
  // Fonts are bundled locally (assets/fonts) — no runtime fetch.
  await SystemChrome.setPreferredOrientations(
      <DeviceOrientation>[DeviceOrientation.portraitUp]);
  runApp(const ProviderScope(child: WaslApp()));
}
