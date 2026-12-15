import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../features/account/account_screen.dart';
import '../../features/authentication/auth_screen.dart';
import '../../features/cart/cart_screen.dart';
import '../../features/catalog/catalog_screen.dart';
import '../../features/checkout/checkout_screen.dart';
import '../../features/comparison/compare_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/notifications/notifications_screen.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/orders/orders_screen.dart';
import '../../features/product_details/product_screen.dart';
import '../../features/seller_stores/store_screen.dart';
import '../../features/search/search_screen.dart';
import '../../features/wishlist/wishlist_screen.dart';
import '../localization/app_localizations.dart';
import '../models/market_models.dart';
import '../theme/app_theme.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();


/// Subtle fade+slide page transition (200ms), skipped when the user
/// has disabled animations in system settings.
Page<void> _fadeSlidePage(
    BuildContext context, GoRouterState state, Widget child) {
  final bool reduceMotion = MediaQuery.of(context).disableAnimations;
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration:
        reduceMotion ? Duration.zero : const Duration(milliseconds: 200),
    transitionsBuilder: (BuildContext context, Animation<double> animation,
        Animation<double> secondaryAnimation, Widget child) {
      if (reduceMotion) return child;
      final Animation<double> curved =
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: Tween<double>(begin: 0, end: 1).animate(curved),
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.04),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

GoRouter createAppRouter() {
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/',
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        name: 'splash',
        builder: (BuildContext context, GoRouterState state) =>
            const SplashScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        name: 'onboarding',
        builder: (BuildContext context, GoRouterState state) =>
            const OnboardingScreen(),
      ),
      GoRoute(
        path: '/auth',
        name: 'auth',
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _fadeSlidePage(context, state, const AuthScreen()),
      ),
      StatefulShellRoute.indexedStack(
        builder: (BuildContext context, GoRouterState state,
            StatefulNavigationShell navigationShell) {
          return _ShellScaffold(navigationShell: navigationShell);
        },
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/home',
                name: 'home',
                builder: (BuildContext context, GoRouterState state) =>
                    const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/explore',
                name: 'explore',
                builder: (BuildContext context, GoRouterState state) =>
                    const ExploreScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/saved',
                name: 'saved',
                builder: (BuildContext context, GoRouterState state) =>
                    const WishlistScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/orders',
                name: 'orders',
                builder: (BuildContext context, GoRouterState state) =>
                    const OrdersScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/account',
                name: 'account',
                builder: (BuildContext context, GoRouterState state) =>
                    const AccountScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/search',
        name: 'search',
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _fadeSlidePage(context, state, const SearchScreen()),
      ),
      GoRoute(
        path: '/category/:id',
        name: 'category',
        pageBuilder: (BuildContext context, GoRouterState state) {
          final String id = state.pathParameters['id'] ?? '';
          final String name = state.uri.queryParameters['name'] ?? '';
          return _fadeSlidePage(
            context,
            state,
            CatalogProductsScreen(
              title: name,
              initialQuery: ProductQuery(categoryId: id),
            ),
          );
        },
      ),
      GoRoute(
        path: '/collection',
        name: 'collection',
        pageBuilder: (BuildContext context, GoRouterState state) {
          final Object? extra = state.extra;
          String title = '';
          List<Product> products = <Product>[];
          if (extra is Map) {
            final Map<String, dynamic> data =
                extra.map((dynamic k, dynamic v) => MapEntry('$k', v));
            title = (data['title'] ?? '').toString();
            final dynamic raw = data['products'];
            if (raw is List<Product>) products = raw;
          }
          return _fadeSlidePage(
            context,
            state,
            CatalogProductsScreen(
              title: title.isNotEmpty ? title : null,
              initialQuery: const ProductQuery(),
              seededItems: products.isEmpty ? null : products,
            ),
          );
        },
      ),
      GoRoute(
        path: '/products',
        name: 'products',
        pageBuilder: (BuildContext context, GoRouterState state) {
          final Map<String, String> q = state.uri.queryParameters;
          return _fadeSlidePage(
            context,
            state,
            CatalogProductsScreen(
              title: q['title'],
              initialQuery: ProductQuery(
                search: q['search'] ?? '',
                categoryId: q['category_id'] ?? '',
                brandId: q['brand_id'] ?? '',
                sellerId: q['seller_id'] ?? '',
                sort: q['sort'] ?? '',
                inStock: q['in_stock'] == '1',
              ),
            ),
          );
        },
      ),
      GoRoute(
        path: '/product/:id',
        name: 'product',
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _fadeSlidePage(context, state, ProductScreen(productId: state.pathParameters['id'] ?? '')),
      ),
      GoRoute(
        path: '/store/:slug',
        name: 'store',
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _fadeSlidePage(context, state, StoreScreen(slug: state.pathParameters['slug'] ?? '')),
      ),
      GoRoute(
        path: '/cart',
        name: 'cart',
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _fadeSlidePage(context, state, const CartScreen()),
      ),
      GoRoute(
        path: '/compare',
        name: 'compare',
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _fadeSlidePage(context, state, const CompareScreen()),
      ),
      GoRoute(
        path: '/checkout',
        name: 'checkout',
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _fadeSlidePage(context, state, const CheckoutScreen()),
      ),
      GoRoute(
        path: '/order-confirmation',
        name: 'orderConfirmation',
        pageBuilder: (BuildContext context, GoRouterState state) {
          final Object? extra = state.extra;
          final Map<String, dynamic> data = extra is Map
              ? extra.map((dynamic k, dynamic v) => MapEntry('$k', v))
              : <String, dynamic>{};
          return _fadeSlidePage(
            context,
            state,
            OrderConfirmationScreen(orderData: data),
          );
        },
      ),
      GoRoute(
        path: '/order/:id',
        name: 'orderDetail',
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _fadeSlidePage(context, state, OrderDetailScreen(orderId: state.pathParameters['id'] ?? '')),
      ),
      GoRoute(
        path: '/notifications',
        name: 'notifications',
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _fadeSlidePage(context, state, const NotificationsScreen()),
      ),
      GoRoute(
        path: '/notifications/preferences',
        name: 'notificationPreferences',
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _fadeSlidePage(context, state, const NotificationPreferencesScreen()),
      ),
      GoRoute(
        path: '/addresses',
        name: 'addresses',
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _fadeSlidePage(context, state, const AddressesScreen()),
      ),
      GoRoute(
        path: '/alerts',
        name: 'alerts',
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _fadeSlidePage(context, state, const AlertsScreen()),
      ),
      GoRoute(
        path: '/recently-viewed',
        name: 'recentlyViewed',
        pageBuilder: (BuildContext context, GoRouterState state) =>
            _fadeSlidePage(context, state, const RecentlyViewedScreen()),
      ),
    ],
  );
}

class _ShellScaffold extends ConsumerWidget {
  const _ShellScaffold({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const List<IconData> _icons = <IconData>[
    Icons.home_outlined,
    Icons.explore_outlined,
    Icons.favorite_border,
    Icons.inventory_2_outlined,
    Icons.person_outline,
  ];
  static const List<IconData> _selectedIcons = <IconData>[
    Icons.home,
    Icons.explore,
    Icons.favorite,
    Icons.inventory_2,
    Icons.person,
  ];
  static const List<String> _labelKeys = <String>[
    'home',
    'explore',
    'saved',
    'orders',
    'account',
  ];

  void _onTap(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = context.l10n;
    final int savedCount = ref.watch(wishlistProvider).items.length;
    final int currentIndex = navigationShell.currentIndex;

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: NavigationBar(
          selectedIndex: currentIndex,
          onDestinationSelected: _onTap,
          destinations: List<NavigationDestination>.generate(5, (int i) {
            final bool selected = i == currentIndex;
            Widget icon = Icon(selected ? _selectedIcons[i] : _icons[i]);
            if (i == 2 && savedCount > 0) {
              icon = Badge(
                label: Text('$savedCount'),
                child: icon,
              );
            }
            return NavigationDestination(
              icon: icon,
              label: l10n.t(_labelKeys[i]),
            );
          }),
        ),
      ),
    );
  }
}
