// Golden screenshot harness for the Editorial Commerce redesign.
// Renders REAL widgets with fixture-backed fake repositories (harness
// only — records in test/fixtures/*.json captured from the live API).
// Generate captures with:
//   flutter test --update-goldens --dart-define=SHOTS_DIR=before test/redesign_shots_test.dart
//   flutter test --update-goldens --dart-define=SHOTS_DIR=after  test/redesign_shots_test.dart
// Output: redesign-shots/<dir>/<screen>-<locale>.png at 390x844 logical.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show FontLoader, MethodCall, MethodChannel;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wasl_marketplace/app/providers.dart';
import 'package:wasl_marketplace/core/localization/app_localizations.dart';
import 'package:wasl_marketplace/core/models/market_models.dart';
import 'package:wasl_marketplace/core/network/api_client.dart';
import 'package:wasl_marketplace/core/network/repositories.dart';
import 'package:wasl_marketplace/core/security/token_storage.dart';
import 'package:wasl_marketplace/core/theme/app_theme.dart';
import 'package:wasl_marketplace/features/account/account_screen.dart';
import 'package:wasl_marketplace/features/authentication/auth_screen.dart';
import 'package:wasl_marketplace/features/cart/cart_screen.dart';
import 'package:wasl_marketplace/features/catalog/catalog_screen.dart';
import 'package:wasl_marketplace/features/checkout/checkout_screen.dart';
import 'package:wasl_marketplace/features/comparison/compare_screen.dart';
import 'package:wasl_marketplace/features/home/home_screen.dart';
import 'package:wasl_marketplace/features/notifications/notifications_screen.dart';
import 'package:wasl_marketplace/features/orders/orders_screen.dart';
import 'package:wasl_marketplace/features/product_details/product_screen.dart';
import 'package:wasl_marketplace/features/search/search_screen.dart';
import 'package:wasl_marketplace/features/wishlist/wishlist_screen.dart';

const String _shotsDir =
    String.fromEnvironment('SHOTS_DIR', defaultValue: 'after');

Map<String, dynamic> _fx(String name) =>
    jsonDecode(File('test/fixtures/$name').readAsStringSync())
        as Map<String, dynamic>;

Product get _detailProduct => Product.fromJson(_fx('product_detail.json'));

ProductPage get _productsPage =>
    ProductPage.fromJson(_fx('products_limit2.json'));

Cart _fixtureCart() {
  final List<dynamic> rawItems =
      (_fx('products_limit2.json')['items'] as List<dynamic>).take(2).toList();
  final List<Map<String, dynamic>> items = <Map<String, dynamic>>[];
  int subtotal = 0;
  for (int i = 0; i < rawItems.length; i++) {
    final Map<String, dynamic> p = (rawItems[i] as Map).cast<String, dynamic>();
    final Map<String, dynamic> v =
        ((p['variants'] as List<dynamic>).first as Map).cast<String, dynamic>();
    final int qty = i == 0 ? 1 : 2;
    final int line = (v['price_minor'] as int) * qty;
    subtotal += line;
    items.add(<String, dynamic>{
      'id': 11 + i,
      'product_id': p['id'],
      'variant_id': v['id'],
      'quantity': qty,
      'unit_price_minor': v['price_minor'],
      'line_total_minor': line,
      'product': p,
      'variant': v,
      'in_stock': true,
    });
  }
  return Cart.fromJson(<String, dynamic>{
    'items': items,
    'subtotal_minor': subtotal,
    'discount_minor': 0,
    'total_minor': subtotal,
    'coupon_code': null,
  });
}

Order _fixtureOrder({String status = 'delivered', int id = 9001}) {
  final Map<String, dynamic> m = Map<String, dynamic>.from(
      ((_fx('checkout_response.json')['orders'] as List<dynamic>).first as Map)
          .cast<String, dynamic>());
  m['id'] = id;
  m['order_number'] = 'VOR-$id';
  m['status'] = status;
  if (status == 'delivered') m['payment_status'] = 'paid_sandbox';
  return Order.fromJson(m);
}

class _FakeTokenStorage implements TokenStorage {
  _FakeTokenStorage(this._access);
  final String? _access;
  String? _refresh;

  @override
  Future<String?> accessToken() async => _access;

  @override
  Future<String?> refreshToken() async => _refresh;

  @override
  Future<void> saveTokens(String a, String r) async {
    _refresh = r;
  }

  @override
  Future<void> clear() async {}
}

ApiClient _api(TokenStorage storage) => ApiClient(tokenStorage: storage);

class _FakeCatalog extends CatalogRepository {
  _FakeCatalog(super.api);
  HomeData get _home => HomeData.fromJson(_fx('home.json'));

  @override
  Future<HomeData> getHome() async => _home;

  @override
  Future<List<Category>> getCategories() async => _home.categories;

  @override
  Future<List<BrandRef>> getBrands() async => const <BrandRef>[
        BrandRef(id: '1', name: 'Sony'),
        BrandRef(id: '2', name: 'Nova'),
      ];

  @override
  Future<ProductPage> getProducts(ProductQuery query) async => _productsPage;

  @override
  Future<Product> getProduct(String idOrSlug) async => _detailProduct;

  @override
  Future<List<String>> getPopularSearches() async =>
      const <String>['wireless headphones', 'sneakers', 'coffee maker'];

  @override
  Future<List<String>> getSuggestions(String query) async =>
      const <String>['wireless headphones', 'headphone stand'];

  @override
  Future<List<Store>> getStores() async => const <Store>[
        Store(
          id: '9',
          name: 'Lifestyle Hub DZ',
          slug: 'lifestyle-hub',
          rating: 4.8,
          ratingCount: 320,
          productsCount: 48,
          city: 'Alger',
          verified: true,
        ),
        Store(
          id: '4',
          name: 'Tech Store DZ',
          slug: 'tech-store',
          rating: 4.6,
          ratingCount: 210,
          productsCount: 120,
          city: 'Oran',
          verified: true,
        ),
      ];

  @override
  Future<Store> getStore(String slug) async => (await getStores()).first;
}

class _FakeCart extends CartRepository {
  _FakeCart(super.api);
  @override
  Future<Cart> getCart() async => _fixtureCart();
}

class _FakeCheckout extends CheckoutRepository {
  _FakeCheckout(super.api);
  @override
  Future<CheckoutPreview> preview({
    String? addressId,
    Map<String, dynamic>? address,
    String deliveryMethod = 'standard',
    String paymentMethod = 'cod',
    String? couponCode,
  }) async =>
      CheckoutPreview.fromJson(_fx('checkout_preview.json'));
}

class _FakeOrders extends OrderRepository {
  _FakeOrders(super.api);
  @override
  Future<List<Order>> getOrders() async => <Order>[
        _fixtureOrder(status: 'delivered'),
        _fixtureOrder(status: 'pending_payment', id: 9002),
      ];

  @override
  Future<Order> getOrder(String id) async => _fixtureOrder(status: 'delivered');

  @override
  Future<List<OrderEvent>> getTracking(String id) async => <OrderEvent>[
        OrderEvent(
            status: 'pending',
            title: 'Shipment created',
            location: 'Alger',
            createdAt: DateTime(2026, 12, 15, 10, 30)),
        OrderEvent(
            status: 'shipped',
            title: 'In transit',
            location: 'Constantine',
            createdAt: DateTime(2026, 12, 16, 9, 0)),
        OrderEvent(
            status: 'delivered',
            title: 'Delivered',
            location: 'Alger',
            createdAt: DateTime(2026, 12, 17, 14, 20)),
      ];
}

class _FakeUser extends UserRepository {
  _FakeUser(super.api);
  @override
  Future<List<Address>> getAddresses() async => const <Address>[
        Address(
          id: '1',
          label: 'Home',
          fullName: 'Amine Benali',
          phone: '0550123456',
          wilaya: '16 – Alger',
          wilayaCode: '16',
          commune: 'Alger Centre',
          line1: '1 Rue Didouche Mourad',
          lat: 36.7538,
          lng: 3.0588,
          isDefault: true,
        ),
      ];

  @override
  Future<List<AppNotification>> getNotifications() async => <AppNotification>[
        AppNotification(
            id: '1',
            title: 'Order shipped',
            body: 'Your order VOR-9001 is on its way.',
            type: 'order',
            createdAt: DateTime(2026, 12, 16, 9, 0)),
        AppNotification(
            id: '2',
            title: 'Price drop',
            body: 'Indoor Herb Garden Kit is now cheaper.',
            type: 'price_alert',
            isRead: true,
            createdAt: DateTime(2026, 12, 15, 18, 0)),
        AppNotification(
            id: '3',
            title: 'Weekend offers',
            body: 'Up to 40% off selected tech.',
            type: 'offer',
            isRead: true,
            createdAt: DateTime(2026, 12, 14, 12, 0)),
      ];

  @override
  Future<Map<String, bool>> getNotificationPreferences() async =>
      <String, bool>{
        'orders': true,
        'offers': true,
        'price_alerts': true,
        'stock_alerts': true,
        'email': true,
        'push': true,
      };
}

class _FakeReviews extends ReviewRepository {
  _FakeReviews(super.api);
  @override
  Future<List<Review>> getReviews(String productId) async => <Review>[
        Review(
          id: '1',
          userName: 'Amine Benali',
          rating: 5,
          comment: 'Excellent quality, delivered in two days to Algiers.',
          createdAt: DateTime(2026, 12, 16),
          verifiedPurchase: true,
        ),
        Review(
          id: '2',
          userName: 'Yasmine K.',
          rating: 4,
          comment: 'Good value for the price, packaging was careful.',
          createdAt: DateTime(2026, 12, 10),
        ),
      ];
}

class _FakeAuth extends AuthRepository {
  _FakeAuth(super.api);
  @override
  Future<AppUser> me() async => const AppUser(
        id: '77',
        name: 'Amine Benali',
        email: 'customer@vorio.dz',
        phone: '0550123456',
      );
}

class _FakeCompare extends CompareRepository {
  _FakeCompare(super.api);
  @override
  Future<List<Product>> compare(List<String> productIds) async {
    final ProductPage page = _productsPage;
    return page.items;
  }
}

List<Override> _overrides({required bool loggedIn}) {
  final _FakeTokenStorage storage =
      _FakeTokenStorage(loggedIn ? 'test-access' : null);
  final ApiClient api = _api(storage);
  return <Override>[
    tokenStorageProvider.overrideWithValue(storage),
    apiClientProvider.overrideWithValue(api),
    catalogRepositoryProvider.overrideWithValue(_FakeCatalog(api)),
    cartRepositoryProvider.overrideWithValue(_FakeCart(api)),
    checkoutRepositoryProvider.overrideWithValue(_FakeCheckout(api)),
    orderRepositoryProvider.overrideWithValue(_FakeOrders(api)),
    userRepositoryProvider.overrideWithValue(_FakeUser(api)),
    reviewRepositoryProvider.overrideWithValue(_FakeReviews(api)),
    authRepositoryProvider.overrideWithValue(_FakeAuth(api)),
    compareRepositoryProvider.overrideWithValue(_FakeCompare(api)),
  ];
}

Widget _app(Widget child, Locale locale) {
  return MaterialApp(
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
  );
}

Future<void> _pumpShot(
  WidgetTester tester,
  Widget child,
  Locale locale, {
  bool loggedIn = true,
  Map<String, Object> prefs = const <String, Object>{},
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  await tester.pumpWidget(
    ProviderScope(
      overrides: _overrides(loggedIn: loggedIn),
      child: _app(child, locale),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 60));
}

Future<void> _golden(WidgetTester tester, String file) async {
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 900));
  });
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('../redesign-shots/$_shotsDir/$file.png'),
  );
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
  // Flush flutter_cache_manager's scheduled cleanup timer so no timers
  // remain pending in the fake-async zone at test end.
  await tester.pump(const Duration(seconds: 30));
  await tester.pump();
}

/// Resolve a package's root directory from `.dart_tool/package_config.json`
/// so golden font loading works on any machine/CI (no hard-coded pub-cache
/// paths). Relative rootUris are resolved against the `.dart_tool` directory.
String? _packageDir(String name) {
  try {
    final File cfg = File('.dart_tool/package_config.json');
    if (!cfg.existsSync()) return null;
    final Map<String, dynamic> data =
        jsonDecode(cfg.readAsStringSync()) as Map<String, dynamic>;
    for (final dynamic entry
        in (data['packages'] as List<dynamic>? ?? <dynamic>[])) {
      final Map<String, dynamic> m = entry as Map<String, dynamic>;
      if (m['name'] != name) continue;
      final Uri uri = Uri.parse(m['rootUri'] as String);
      final Uri resolved =
          uri.hasScheme ? uri : cfg.absolute.uri.resolveUri(uri);
      if (resolved.scheme == 'file') return resolved.toFilePath();
      return resolved.path;
    }
  } catch (_) {
    // fall through to candidates
  }
  return null;
}

String _joinPath(String dir, String rel) =>
    '${dir.replaceAll('\\', '/')}/${rel.replaceFirst(RegExp(r'^/+'), '')}';

Future<void> _loadFontFromCandidates(
    String family, List<String> candidates) async {
  for (final String asset in candidates) {
    if (File(asset).existsSync()) {
      await _loadFont(family, asset);
      return;
    }
  }
  // ignore: avoid_print
  print(
      'font not found (skipped): $family ${candidates.isNotEmpty ? candidates.first : ''}');
}

Future<void> _loadFont(String family, String asset) async {
  try {
    final File f = File(asset);
    if (!f.existsSync()) return;
    final Uint8List bytes = await f.readAsBytes();
    final FontLoader loader = FontLoader(family);
    loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    await loader.load();
    // ignore: avoid_print
    print('font loaded: $family $asset');
  } catch (e) {
    // ignore: avoid_print
    print('font FAILED: $family $asset -> $e');
  }
}

class _RealHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final HttpOverrides? previous = HttpOverrides.current;
    HttpOverrides.global = null;
    try {
      return HttpClient(context: context);
    } finally {
      HttpOverrides.global = previous;
    }
  }
}

void main() {
  // Golden PNGs are captured with the Windows font rasterizer; Skia on
  // Linux/macOS produces different pixels, so these comparisons are skipped
  // on non-Windows hosts (CI runs the rest of the suite + coverage there).
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // Serve REAL images in goldens: route HttpClient to the live local API
    // (started by the developer) instead of the test mock 400 client.
    HttpOverrides.global = _RealHttpOverrides();
    // Mock path_provider (CachedNetworkImage's cache manager needs a
    // temp directory; there is no plugin implementation in tests).
    final Directory tempDir =
        Directory.systemTemp.createTempSync('vorio_golden_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall call) async => tempDir.path,
    );
    // Golden tests do not auto-load pubspec/icon fonts; register them so
    // captures render real glyphs instead of tofu boxes.
    for (final String w in <String>['Regular', 'Medium', 'SemiBold', 'Bold']) {
      await _loadFont('Inter', 'assets/fonts/Inter-$w.ttf');
      await _loadFont(
          'IBM Plex Sans Arabic', 'assets/fonts/IBMPlexSansArabic-$w.ttf');
    }
    await _loadFont('Inter', 'assets/fonts/Inter-ExtraBold.ttf');
    // Material icons font: resolve from the Flutter SDK (package_config entry
    // `flutter` = <sdk>/packages/flutter) or FLUTTER_ROOT; the local toolchain
    // path remains as a dev fallback.
    final String? flutterDir = _packageDir('flutter');
    final String? flutterRoot = Platform.environment['FLUTTER_ROOT'];
    await _loadFontFromCandidates('MaterialIcons', <String>[
      if (flutterRoot != null && flutterRoot.isNotEmpty)
        _joinPath(flutterRoot,
            'bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),
      if (flutterDir != null)
        _joinPath(flutterDir,
            '../../bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),
      '../../.toolchain/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ]);
    // Lucide icon font: resolved from the pub package directory so the test
    // works with any pub-cache location/version (CI, other machines).
    final String? lucideDir = _packageDir('lucide_icons_flutter');
    final List<String> lucideCandidates = <String>[
      if (lucideDir != null) _joinPath(lucideDir, 'assets/lucide.ttf'),
      'F:/market-app/.pub-cache/hosted/pub.dev/lucide_icons_flutter-4.0.5/assets/lucide.ttf',
    ];
    await _loadFontFromCandidates('Lucide', lucideCandidates);
    await _loadFontFromCandidates(
        'packages/lucide_icons_flutter/Lucide', lucideCandidates);
  });

  setUp(() {
    ApiLocale.code = 'en';
  });

  Future<void> runShots(
    WidgetTester tester,
    String name,
    Widget Function() builder, {
    bool loggedIn = true,
    Map<String, Object> Function()? prefs,
    bool french = false,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    for (final Locale locale in <Locale>[
      const Locale('en'),
      const Locale('ar'),
      if (french) const Locale('fr'),
    ]) {
      ApiLocale.code = locale.languageCode;
      await _pumpShot(tester, builder(), locale,
          loggedIn: loggedIn, prefs: prefs?.call() ?? const <String, Object>{});
      await _golden(tester, '$name-${locale.languageCode}');
    }
  }

  final Timeout t5 = const Timeout(Duration(minutes: 5));

  testWidgets('golden home', (WidgetTester tester) async {
    await runShots(tester, 'home', () => const HomeScreen(), french: true);
  }, timeout: t5, skip: !Platform.isWindows);

  testWidgets('golden search-initial', (WidgetTester tester) async {
    await runShots(tester, 'search-initial', () => const SearchScreen(),
        loggedIn: false);
  }, timeout: t5, skip: !Platform.isWindows);

  testWidgets('golden category-listing', (WidgetTester tester) async {
    await runShots(
      tester,
      'category-listing',
      () => const CatalogProductsScreen(
        title: 'Home Lifestyle',
        initialQuery: ProductQuery(categoryId: '58'),
      ),
      loggedIn: false,
    );
  }, timeout: t5, skip: !Platform.isWindows);

  testWidgets('golden product-detail', (WidgetTester tester) async {
    await runShots(
      tester,
      'product-detail',
      () => const ProductScreen(productId: '128'),
      french: true,
    );
  }, timeout: t5, skip: !Platform.isWindows);

  testWidgets('golden wishlist', (WidgetTester tester) async {
    Map<String, Object> seeded() => <String, Object>{
          'guest_wishlist_products':
              jsonEncode(<dynamic>[_productsPage.items.first.toJson()]),
        };
    await runShots(tester, 'wishlist', () => const WishlistScreen(),
        loggedIn: false, prefs: seeded);
  }, timeout: t5, skip: !Platform.isWindows);

  testWidgets('golden compare', (WidgetTester tester) async {
    Map<String, Object> seeded() => <String, Object>{
          'compare_products': jsonEncode(
              _productsPage.items.map((Product p) => p.toJson()).toList()),
        };
    await runShots(tester, 'compare', () => const CompareScreen(),
        prefs: seeded);
  }, timeout: t5, skip: !Platform.isWindows);

  testWidgets('golden cart', (WidgetTester tester) async {
    await runShots(tester, 'cart', () => const CartScreen());
  }, timeout: t5, skip: !Platform.isWindows);

  testWidgets('golden checkout', (WidgetTester tester) async {
    await runShots(tester, 'checkout', () => const CheckoutScreen());
  }, timeout: t5, skip: !Platform.isWindows);

  testWidgets('golden orders', (WidgetTester tester) async {
    await runShots(tester, 'orders', () => const OrdersScreen());
  }, timeout: t5, skip: !Platform.isWindows);

  testWidgets('golden order-detail', (WidgetTester tester) async {
    await runShots(
        tester, 'order-detail', () => const OrderDetailScreen(orderId: '9001'));
  }, timeout: t5, skip: !Platform.isWindows);

  testWidgets('golden account', (WidgetTester tester) async {
    await runShots(tester, 'account', () => const AccountScreen());
  }, timeout: t5, skip: !Platform.isWindows);

  testWidgets('golden notifications', (WidgetTester tester) async {
    await runShots(tester, 'notifications', () => const NotificationsScreen());
  }, timeout: t5, skip: !Platform.isWindows);

  testWidgets('golden login', (WidgetTester tester) async {
    await runShots(tester, 'login', () => const AuthScreen(), loggedIn: false);
  }, timeout: t5, skip: !Platform.isWindows);
}
