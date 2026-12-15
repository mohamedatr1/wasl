import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/localization/app_localizations.dart';
import '../core/models/market_models.dart';
import '../core/routing/app_router.dart';
import '../core/theme/app_theme.dart';
import 'providers.dart';

class VorioApp extends ConsumerWidget {
  const VorioApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Locale locale = ref.watch(localeProvider);
    // Backend localized maps ({en,fr,ar}) resolve against this locale.
    ApiLocale.code = locale.languageCode;
    final GoRouter router = ref.watch(_routerProvider);
    return MaterialApp.router(
      title: 'VORIO',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(locale),
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: router,
    );
  }
}

final _routerProvider = Provider<GoRouter>((Ref ref) => createAppRouter());
