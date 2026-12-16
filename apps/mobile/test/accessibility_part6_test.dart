import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wasl_marketplace/app/providers.dart';
import 'package:wasl_marketplace/core/localization/app_localizations.dart';
import 'package:wasl_marketplace/core/models/market_models.dart';
import 'package:wasl_marketplace/core/security/token_storage.dart';
import 'package:wasl_marketplace/core/theme/app_theme.dart';
import 'package:wasl_marketplace/features/account/coupons_screen.dart';
import 'package:wasl_marketplace/features/account/edit_profile_screen.dart';
import 'package:wasl_marketplace/features/account/following_screen.dart';
import 'package:wasl_marketplace/features/account/help_screen.dart';
import 'package:wasl_marketplace/features/account/profile_screen.dart';
import 'package:wasl_marketplace/features/account/start_selling_screen.dart';

/// Accessibility + RTL closeout for the Part 5/6 account screens across
/// English, French and Arabic: Flutter's tap-target, labeled-target and text
/// contrast guidelines, layout overflow checks and RTL directionality.
const List<Locale> _locales = <Locale>[
  Locale('en'),
  Locale('fr'),
  Locale('ar'),
];

class _FakeTokenStorage implements TokenStorage {
  @override
  Future<String?> accessToken() async => null;
  @override
  Future<String?> refreshToken() async => null;
  @override
  Future<void> saveTokens(String access, String refresh) async {}
  @override
  Future<void> clear() async {}
}

Widget _app(Widget child, Locale locale, List<Override> overrides) {
  return ProviderScope(
    overrides: <Override>[
      tokenStorageProvider.overrideWithValue(_FakeTokenStorage()),
      ...overrides,
    ],
    child: MaterialApp(
      theme: AppTheme.build(locale),
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: child,
    ),
  );
}

Future<void> _auditScreen(
  WidgetTester tester, {
  required String name,
  required String titleKey,
  required Widget Function() build,
  List<Override> overrides = const <Override>[],
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  for (final Locale locale in _locales) {
    final SemanticsHandle handle = tester.ensureSemantics();
    final AppLocalizations l10n = await AppLocalizations.delegate.load(locale);
    await tester.pumpWidget(_app(build(), locale, overrides));
    await tester.pumpAndSettle();

    // No render/layout exceptions in any language (including RTL).
    expect(tester.takeException(), isNull,
        reason: '$name threw on ${locale.languageCode}');
    expect(find.text(l10n.t(titleKey)), findsWidgets,
        reason: '$name missing localized title on ${locale.languageCode}');
    if (locale.languageCode == 'ar') {
      final BuildContext ctx = tester.element(find.byType(Scaffold).first);
      expect(Directionality.of(ctx), TextDirection.rtl,
          reason: '$name must lay out RTL in Arabic');
    }

    await expectLater(
      tester,
      meetsGuideline(androidTapTargetGuideline),
      reason: '$name tap targets on ${locale.languageCode}',
    );
    await expectLater(
      tester,
      meetsGuideline(labeledTapTargetGuideline),
      reason: '$name labeled targets on ${locale.languageCode}',
    );
    await expectLater(
      tester,
      meetsGuideline(textContrastGuideline),
      reason: '$name text contrast on ${locale.languageCode}',
    );
    handle.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('a11y: profile screen (en/fr/ar + RTL)',
      (WidgetTester tester) async {
    await _auditScreen(
      tester,
      name: 'ProfileScreen',
      titleKey: 'my_profile',
      build: () => ProfileScreen(
        userOverride: AppUser(
          id: 'u9',
          name: 'Sara Mansouri',
          email: 'sara@wasl.dz',
          phone: '+213550123456',
          role: 'customer',
          language: 'fr',
          createdAt: DateTime.utc(2026, 1, 15),
        ),
      ),
      overrides: const <Override>[],
    );
  });

  testWidgets('a11y: following screen with followed store',
      (WidgetTester tester) async {
    await _auditScreen(
      tester,
      name: 'FollowingScreen',
      titleKey: 'following_title',
      build: () => const FollowingScreen(),
      overrides: <Override>[
        followingProvider.overrideWith((ref) async => const <FollowedStore>[
              FollowedStore(
                id: '8',
                storeName: 'Auto Parts Pro DZ',
                slug: 'auto-parts-pro',
                wilaya: 'Alger',
                productCount: 12,
              ),
            ]),
      ],
    );
  });

  testWidgets('a11y: coupons screen with available coupon',
      (WidgetTester tester) async {
    await _auditScreen(
      tester,
      name: 'CouponsScreen',
      titleKey: 'offers_coupons',
      build: () => const CouponsScreen(),
      overrides: <Override>[
        couponsProvider.overrideWith((ref) async => const <AvailableCoupon>[
              AvailableCoupon(
                code: 'WELCOME10',
                kind: 'percent',
                discountType: 'percent',
                percent: 10,
                minOrderMinor: 500000,
                firstOrderOnly: true,
              ),
              AvailableCoupon(
                code: 'FREESHIP',
                kind: 'free_shipping',
                minOrderMinor: 500000,
              ),
            ]),
      ],
    );
  });

  testWidgets('a11y: start selling onboarding form',
      (WidgetTester tester) async {
    await _auditScreen(
      tester,
      name: 'StartSellingScreen',
      titleKey: 'start_selling',
      build: () => const StartSellingScreen(),
    );
  });

  testWidgets('a11y: help & support screen', (WidgetTester tester) async {
    await _auditScreen(
      tester,
      name: 'HelpScreen',
      titleKey: 'help_support',
      build: () => const HelpScreen(),
    );
  });

  testWidgets('a11y: edit profile screen', (WidgetTester tester) async {
    await _auditScreen(
      tester,
      name: 'EditProfileScreen',
      titleKey: 'edit_profile',
      build: () => const EditProfileScreen(),
    );
  });
}
