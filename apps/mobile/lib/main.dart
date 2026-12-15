import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Inter + Noto Sans Arabic are fetched/cached at runtime by google_fonts;
  // devices offline fall back to system fonts (see README).
  GoogleFonts.config.allowRuntimeFetching = true;
  await SystemChrome.setPreferredOrientations(
      <DeviceOrientation>[DeviceOrientation.portraitUp]);
  runApp(const ProviderScope(child: VorioApp()));
}
