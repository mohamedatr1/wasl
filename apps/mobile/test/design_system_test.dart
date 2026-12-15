import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wasl_marketplace/core/design_system/components.dart';
import 'package:wasl_marketplace/core/localization/app_localizations.dart';
import 'package:wasl_marketplace/core/models/market_models.dart';
import 'package:wasl_marketplace/core/widgets/common_widgets.dart';

Widget _wrap(Widget child, {Locale locale = const Locale('en')}) {
  return ProviderScope(
    child: MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RatingView', () {
    testWidgets('no reviews shows localized text, never 0.0 stars',
        (tester) async {
      await tester.pumpWidget(_wrap(const RatingView(rating: 0, count: 0)));
      await tester.pump();
      expect(find.text('No reviews yet.'),
          findsOneWidget);
      expect(find.text('0.0'), findsNothing);
      expect(find.byIcon(Icons.star), findsNothing);
      expect(find.byIcon(Icons.star_outline), findsNothing);
    });

    testWidgets('no reviews in Arabic', (tester) async {
      await tester.pumpWidget(
        _wrap(const RatingView(rating: 0, count: 0),
            locale: const Locale('ar')),
      );
      await tester.pump();
      expect(find.textContaining('لا توجد تقييمات'), findsOneWidget);
      expect(find.text('0.0'), findsNothing);
    });

    testWidgets('with reviews shows stars, average and compact count',
        (tester) async {
      await tester
          .pumpWidget(_wrap(const RatingView(rating: 4.5, count: 1200)));
      await tester.pump();
      expect(find.text('4.5'), findsOneWidget);
      expect(find.textContaining('(1.2k)'), findsOneWidget);
      expect(find.byIcon(Icons.star), findsWidgets);
    });
  });

  group('PriceText discount logic', () {
    testWidgets('shows struck compare-at only when genuine', (tester) async {
      await tester.pumpWidget(
        _wrap(const PriceText(minor: 260000, oldMinor: 340000)),
      );
      await tester.pump();
      expect(find.text('2,600 DA'), findsOneWidget);
      expect(find.text('3,400 DA'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(const PriceText(minor: 260000, oldMinor: 260000)),
      );
      await tester.pump();
      expect(find.text('3,400 DA'), findsNothing);
    });
  });

  group('CategoryRailItem', () {
    testWidgets('full label is present (never a letter avatar)',
        (tester) async {
      const String longName = 'Home & Lifestyle Essentials for Every Room';
      await tester.pumpWidget(
        _wrap(
          CategoryRailItem(
            category: const Category(
              id: '58',
              slug: 'home-lifestyle',
              name: longName,
            ),
            onTap: () {},
          ),
        ),
      );
      await tester.pump();
      expect(find.text(longName), findsOneWidget);
      expect(find.text('H'), findsNothing);
      expect(find.byIcon(LucideIcons.house), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders at 320px width in Arabic without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _wrap(
          CategoryRailItem(
            category: const Category(
              id: '1',
              slug: 'smartphones',
              name: 'الهواتف الذكية والإكسسوارات',
            ),
            onTap: () {},
          ),
          locale: const Locale('ar'),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });
}
