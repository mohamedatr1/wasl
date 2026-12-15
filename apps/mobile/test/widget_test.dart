import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wasl_marketplace/app/providers.dart';
import 'package:wasl_marketplace/core/errors/api_error.dart';
import 'package:wasl_marketplace/core/localization/app_localizations.dart';
import 'package:wasl_marketplace/core/models/market_models.dart';
import 'package:wasl_marketplace/core/widgets/category_icon.dart';
import 'package:wasl_marketplace/core/widgets/common_widgets.dart';
import 'package:wasl_marketplace/features/home/home_screen.dart';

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
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
}

const Product _sample = Product(
  id: '42',
  slug: 'studio-headphones',
  name: 'Studio Wireless Headphones',
  priceMinor: 2490000,
  oldPriceMinor: 3990000,
  rating: 4.7,
  ratingCount: 1245,
  stock: 8,
  stockDeclared: true,
  seller: SellerRef(name: 'Sony Official Store', verified: true),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('ProductCard', () {
    testWidgets('renders name, rating and formatted price', (tester) async {
      await tester.pumpWidget(
          _wrap(const ProductCard(product: _sample, showSeller: true)));
      await tester.pump();

      expect(find.text('Studio Wireless Headphones'), findsOneWidget);
      expect(find.text('24,900 DA'), findsOneWidget);
      expect(find.text('4.7'), findsOneWidget);
      expect(find.text('Sony Official Store'), findsOneWidget);
      expect(find.text('-38%'), findsOneWidget);
    });

    testWidgets('favourite button invokes callback', (tester) async {
      int taps = 0;
      await tester.pumpWidget(
        _wrap(
          ProductCard(
            product: _sample,
            isFavouriteOverride: false,
            onFavouriteToggle: () => taps++,
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byIcon(LucideIcons.heart));
      expect(taps, 1);
    });
  });

  group('Home states', () {
    testWidgets('error state shows message and retry', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            homeProvider.overrideWith(
              (_) async => throw const ApiFailure(
                code: 'server_error',
                message: 'boom',
              ),
            ),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: <LocalizationsDelegate<dynamic>>[
              AppLocalizationsDelegate(),
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: HomeScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Something went wrong'), findsWidgets);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('data state renders picked-for-you products', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            homeProvider.overrideWith(
              (_) async => const HomeData(
                pickedForYou: <Product>[_sample],
                trending: <Product>[_sample],
              ),
            ),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: <LocalizationsDelegate<dynamic>>[
              AppLocalizationsDelegate(),
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: HomeScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Studio Wireless Headphones'), findsWidgets);
    });
  });

  group('Category icons', () {
    testWidgets('maps slugs to icons, never renders a letter', (tester) async {
      Future<void> pumpIcon(CategoryIcon icon) async {
        await tester.pumpWidget(
          MaterialApp(home: Scaffold(body: Center(child: icon))),
        );
        await tester.pump();
      }

      await pumpIcon(const CategoryIcon(slug: 'smartphones', name: 'Phones'));
      expect(find.byIcon(LucideIcons.smartphone), findsOneWidget);
      expect(find.text('P'), findsNothing);

      await pumpIcon(const CategoryIcon(slug: 'fashion-clothing'));
      expect(find.byIcon(LucideIcons.shirt), findsOneWidget);

      await pumpIcon(const CategoryIcon(slug: 'home-lifestyle'));
      expect(find.byIcon(LucideIcons.house), findsOneWidget);

      await pumpIcon(const CategoryIcon(slug: 'something-unknown'));
      expect(find.byIcon(LucideIcons.tag), findsOneWidget);

      await pumpIcon(
          const CategoryIcon(slug: 'misc', iconSlug: 'directions_car'));
      expect(find.byIcon(LucideIcons.car), findsOneWidget);
    });
  });

  group('Discount badge', () {
    testWidgets('hidden when there is no valid compare-at price',
        (tester) async {
      await tester.pumpWidget(
        _wrap(
          const ProductCard(
            product: Product(
              id: '1',
              name: 'No Discount Product',
              priceMinor: 100000,
            ),
            isFavouriteOverride: false,
          ),
        ),
      );
      await tester.pump();
      expect(find.textContaining('%'), findsNothing);
      expect(find.text('1,000 DA'), findsOneWidget);
    });
  });

  group('Small-width overflow (320px, Arabic)', () {
    testWidgets('product card at grid width has no overflow', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _wrap(
          const SizedBox(width: 138, child: ProductCard(product: _sample)),
          locale: const Locale('ar'),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('home at 320px wide has no overflow', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            homeProvider.overrideWith(
              (_) async => const HomeData(
                categories: <Category>[
                  Category(id: '1', slug: 'smartphones', name: 'Phones'),
                  Category(id: '2', slug: 'fashion-clothing', name: 'Fashion'),
                  Category(id: '3', slug: 'home-lifestyle', name: 'Home'),
                ],
                pickedForYou: <Product>[_sample],
              ),
            ),
          ],
          child: const MaterialApp(
            locale: Locale('ar'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: <LocalizationsDelegate<dynamic>>[
              AppLocalizationsDelegate(),
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: HomeScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      expect(find.byIcon(LucideIcons.smartphone), findsWidgets);
    });
  });

  group('RTL / Arabic locale', () {
    testWidgets('Arabic locale renders RTL directionality', (tester) async {
      TextDirection? captured;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            locale: const Locale('ar'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
              AppLocalizationsDelegate(),
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Builder(
              builder: (BuildContext context) {
                captured = Directionality.of(context);
                return const Scaffold(
                  body: Center(
                    child: SizedBox(
                      width: 200,
                      child: ProductCard(product: _sample),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();

      expect(captured, TextDirection.rtl);
      expect(find.text('24,900 DA'), findsOneWidget);
    });

    testWidgets('Arabic strings resolve', (tester) async {
      const AppLocalizations ar = AppLocalizations(Locale('ar'));
      expect(ar.t('home'), 'الرئيسية');
      expect(ar.t('your_bag'), 'سلة التسوق');
      expect(ar.isArabic, isTrue);
    });
  });
}
