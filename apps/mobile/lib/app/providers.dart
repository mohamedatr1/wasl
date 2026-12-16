import 'dart:convert';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config/app_config.dart';
import '../core/errors/api_error.dart';
import '../core/models/market_models.dart';
import '../core/network/api_client.dart';
import '../core/network/repositories.dart';
import '../core/security/token_storage.dart';

// ---------------------------------------------------------------------------
// Infrastructure
// ---------------------------------------------------------------------------

final tokenStorageProvider = Provider<TokenStorage>(
  (Ref ref) => SecureTokenStorage(),
);

final Provider<ApiClient> apiClientProvider = Provider<ApiClient>((Ref ref) {
  return ApiClient(
    tokenStorage: ref.watch(tokenStorageProvider),
    onSessionExpired: () {
      ref.read(authProvider.notifier).handleSessionExpired();
    },
  );
});

final catalogRepositoryProvider = Provider<CatalogRepository>(
    (Ref ref) => CatalogRepository(ref.watch(apiClientProvider)));
final Provider<AuthRepository> authRepositoryProvider =
    Provider<AuthRepository>(
        (Ref ref) => AuthRepository(ref.watch(apiClientProvider)));
final followingProvider = FutureProvider<List<FollowedStore>>(
  (Ref ref) => ref.watch(userRepositoryProvider).getFollows(),
);

final couponsProvider = FutureProvider<List<AvailableCoupon>>(
  (Ref ref) => ref.watch(userRepositoryProvider).getAvailableCoupons(),
);

final messagesRepositoryProvider = Provider<MessagesRepository>(
    (Ref ref) => MessagesRepository(ref.watch(apiClientProvider)));

final conversationsProvider = FutureProvider<List<Conversation>>(
  (Ref ref) => ref.watch(messagesRepositoryProvider).listConversations(),
);

final conversationProvider = FutureProvider.family<ConversationDetail, String>(
  (Ref ref, String id) =>
      ref.watch(messagesRepositoryProvider).getConversation(id),
);

final cartRepositoryProvider = Provider<CartRepository>(
    (Ref ref) => CartRepository(ref.watch(apiClientProvider)));
final checkoutRepositoryProvider = Provider<CheckoutRepository>(
    (Ref ref) => CheckoutRepository(ref.watch(apiClientProvider)));
final orderRepositoryProvider = Provider<OrderRepository>(
    (Ref ref) => OrderRepository(ref.watch(apiClientProvider)));
final wishlistRepositoryProvider = Provider<WishlistRepository>(
    (Ref ref) => WishlistRepository(ref.watch(apiClientProvider)));
final compareRepositoryProvider = Provider<CompareRepository>(
    (Ref ref) => CompareRepository(ref.watch(apiClientProvider)));
final reviewRepositoryProvider = Provider<ReviewRepository>(
    (Ref ref) => ReviewRepository(ref.watch(apiClientProvider)));
final userRepositoryProvider = Provider<UserRepository>(
    (Ref ref) => UserRepository(ref.watch(apiClientProvider)));

// ---------------------------------------------------------------------------
// Locale & delivery wilaya (persisted in shared preferences — not sensitive)
// ---------------------------------------------------------------------------

const String _localeKey = 'app_locale';
const String _wilayaKey = 'delivery_wilaya';
const String _onboardingKey = 'onboarding_seen';
const String _guestWishlistKey = 'guest_wishlist_products';
const String _recentKey = 'recently_viewed_products';
const String _searchHistoryKey = 'search_history';
const String _compareKey = 'compare_products';

Future<SharedPreferences> _prefs() => SharedPreferences.getInstance();

class LocaleNotifier extends StateNotifier<Locale> {
  LocaleNotifier() : super(const Locale('en')) {
    _init();
  }

  Future<void> _init() async {
    final SharedPreferences prefs = await _prefs();
    if (!mounted) return;
    final String? saved = prefs.getString(_localeKey);
    if (saved != null && saved.isNotEmpty) {
      state = Locale(saved);
      return;
    }
    final String device = PlatformDispatcher.instance.locale.languageCode;
    state = <String>['ar', 'fr', 'en'].contains(device)
        ? Locale(device)
        : const Locale('en');
  }

  Future<void> setLocale(Locale locale) async {
    state = locale;
    final SharedPreferences prefs = await _prefs();
    await prefs.setString(_localeKey, locale.languageCode);
  }
}

final localeProvider = StateNotifierProvider<LocaleNotifier, Locale>(
    (Ref ref) => LocaleNotifier());

class WilayaNotifier extends StateNotifier<String> {
  WilayaNotifier() : super(kDefaultWilaya) {
    _init();
  }

  Future<void> _init() async {
    final SharedPreferences prefs = await _prefs();
    if (!mounted) return;
    final String? saved = prefs.getString(_wilayaKey);
    if (saved != null && saved.isNotEmpty) state = saved;
  }

  Future<void> setWilaya(String wilaya) async {
    state = wilaya;
    final SharedPreferences prefs = await _prefs();
    await prefs.setString(_wilayaKey, wilaya);
  }
}

final wilayaProvider = StateNotifierProvider<WilayaNotifier, String>(
    (Ref ref) => WilayaNotifier());

Future<bool> onboardingSeen() async =>
    (await _prefs()).getBool(_onboardingKey) ?? false;

Future<void> markOnboardingSeen() async =>
    (await _prefs()).setBool(_onboardingKey, true);

// ---------------------------------------------------------------------------
// Auth
// ---------------------------------------------------------------------------

enum AuthStatus { unknown, guest, authenticating, authenticated }

class AuthState {
  const AuthState({
    this.status = AuthStatus.unknown,
    this.user,
    this.failure,
  });

  final AuthStatus status;
  final AppUser? user;
  final ApiFailure? failure;

  bool get isLoggedIn => status == AuthStatus.authenticated;
}

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(this._repo, this._tokens) : super(const AuthState()) {
    _init();
  }

  final AuthRepository _repo;
  final TokenStorage _tokens;

  Future<void> _init() async {
    String? token;
    try {
      token = await _tokens.accessToken();
    } catch (_) {
      token = null;
    }
    if (!mounted) return;
    if (token == null || token.isEmpty) {
      state = const AuthState(status: AuthStatus.guest);
      return;
    }
    try {
      final AppUser user = await _repo.me();
      if (!mounted) return;
      state = AuthState(status: AuthStatus.authenticated, user: user);
    } catch (_) {
      // Never remain authenticated without a user: drop the stored
      // session and fall back to guest.
      await _tokens.clear();
      if (!mounted) return;
      state = const AuthState(status: AuthStatus.guest);
    }
  }

  void handleSessionExpired() {
    state = AuthState(status: AuthStatus.guest, failure: state.failure);
  }

  Future<bool> login(String email, String password) async {
    state = const AuthState(status: AuthStatus.authenticating);
    try {
      await _repo.login(email, password);
      AppUser? user;
      try {
        user = await _repo.me();
      } catch (_) {
        user = _repo.lastUser;
      }
      if (!mounted) return true;
      state = AuthState(status: AuthStatus.authenticated, user: user);
      return true;
    } on ApiFailure catch (e) {
      if (mounted) {
        state = AuthState(status: AuthStatus.guest, failure: e);
      }
      return false;
    }
  }

  Future<bool> register(String name, String email, String password) async {
    state = const AuthState(status: AuthStatus.authenticating);
    try {
      await _repo.register(name, email, password);
      AppUser? user;
      try {
        user = await _repo.me();
      } catch (_) {
        user = _repo.lastUser;
      }
      if (!mounted) return true;
      state = AuthState(status: AuthStatus.authenticated, user: user);
      return true;
    } on ApiFailure catch (e) {
      if (mounted) {
        state = AuthState(status: AuthStatus.guest, failure: e);
      }
      return false;
    }
  }

  Future<void> refreshProfile() async {
    if (!state.isLoggedIn) return;
    try {
      final AppUser user = await _repo.me();
      if (!mounted) return;
      state = AuthState(status: AuthStatus.authenticated, user: user);
    } catch (_) {
      // Keep current state on transient errors.
    }
  }

  Future<void> logout() async {
    await _repo.logout();
    if (!mounted) return;
    state = const AuthState(status: AuthStatus.guest);
  }
}

final StateNotifierProvider<AuthNotifier, AuthState> authProvider =
    StateNotifierProvider<AuthNotifier, AuthState>((Ref ref) {
  return AuthNotifier(
    ref.watch(authRepositoryProvider),
    ref.watch(tokenStorageProvider),
  );
});

// ---------------------------------------------------------------------------
// Wishlist (guest-local with merge-on-login)
// ---------------------------------------------------------------------------

class WishlistState {
  const WishlistState({
    this.items = const <Product>[],
    this.loading = false,
    this.failure,
  });

  final List<Product> items;
  final bool loading;
  final ApiFailure? failure;

  bool contains(String productId) =>
      items.any((Product p) => p.id == productId);
}

class WishlistNotifier extends StateNotifier<WishlistState> {
  WishlistNotifier(this._repo, this._tokens) : super(const WishlistState()) {
    load();
  }

  final WishlistRepository _repo;
  final TokenStorage _tokens;

  Future<bool> get _isLoggedIn async {
    final String? token = await _tokens.accessToken();
    return token != null && token.isNotEmpty;
  }

  Future<void> load() async {
    state = WishlistState(items: state.items, loading: true);
    try {
      if (await _isLoggedIn) {
        final List<Product> items = await _repo.getWishlist();
        if (!mounted) return;
        state = WishlistState(items: items);
      } else {
        final List<Product> guestItems = await _loadGuest();
        if (!mounted) return;
        state = WishlistState(items: guestItems);
      }
    } on ApiFailure catch (e) {
      if (!mounted) return;
      state = WishlistState(items: state.items, failure: e);
    }
  }

  Future<List<Product>> _loadGuest() async {
    final SharedPreferences prefs = await _prefs();
    final String? raw = prefs.getString(_guestWishlistKey);
    if (raw == null || raw.isEmpty) return <Product>[];
    try {
      final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map((dynamic e) =>
              Product.fromJson((e as Map).cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return <Product>[];
    }
  }

  Future<void> _saveGuest(List<Product> items) async {
    final SharedPreferences prefs = await _prefs();
    await prefs.setString(
      _guestWishlistKey,
      jsonEncode(items.map((Product p) => p.toJson()).toList()),
    );
  }

  Future<void> toggle(Product product) async {
    final bool isFav = state.contains(product.id);
    final List<Product> previous = state.items;
    // Optimistic local update.
    final List<Product> optimistic = isFav
        ? state.items.where((Product p) => p.id != product.id).toList()
        : <Product>[product, ...state.items];
    state = WishlistState(items: optimistic, loading: state.loading);

    try {
      if (await _isLoggedIn) {
        if (isFav) {
          await _repo.remove(product.id);
        } else {
          await _repo.add(product.id);
        }
      } else {
        await _saveGuest(optimistic);
      }
    } on ApiFailure catch (e) {
      // Roll back the optimistic toggle on server failure.
      if (!mounted) return;
      state = WishlistState(items: previous, failure: e);
    }
  }

  /// After login: push guest-saved products to the server. Only items
  /// that succeeded are cleared locally; failures stay on this device
  /// and are reported via the returned failed count.
  Future<int> mergeGuestWishlist() async {
    final List<Product> guest = await _loadGuest();
    final List<Product> failed = <Product>[];
    for (final Product p in guest) {
      try {
        await _repo.add(p.id);
      } catch (_) {
        failed.add(p);
      }
    }
    await _saveGuest(failed);
    await load();
    return failed.length;
  }

  Future<void> reloadAfterAuthChange() => load();
}

final wishlistProvider =
    StateNotifierProvider<WishlistNotifier, WishlistState>((Ref ref) {
  return WishlistNotifier(
    ref.watch(wishlistRepositoryProvider),
    ref.watch(tokenStorageProvider),
  );
});

// ---------------------------------------------------------------------------
// Comparison (max 4, persisted locally, synced to POST /compare)
// ---------------------------------------------------------------------------

class CompareState {
  const CompareState({
    this.items = const <Product>[],
    this.loading = false,
  });

  final List<Product> items;
  final bool loading;

  bool contains(String productId) =>
      items.any((Product p) => p.id == productId);
}

class CompareNotifier extends StateNotifier<CompareState> {
  CompareNotifier(this._repo, this._catalog) : super(const CompareState()) {
    _init();
  }

  static const int maxItems = 4;

  final CompareRepository _repo;
  final CatalogRepository _catalog;

  Future<void> _init() async {
    final SharedPreferences prefs = await _prefs();
    if (!mounted) return;
    final String? raw = prefs.getString(_compareKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;
      state = CompareState(
        items: decoded
            .map((dynamic e) =>
                Product.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
        loading: false,
      );
    } catch (_) {
      state = const CompareState();
    }
  }

  Future<void> _persist() async {
    final SharedPreferences prefs = await _prefs();
    await prefs.setString(
      _compareKey,
      jsonEncode(state.items.map((Product p) => p.toJson()).toList()),
    );
  }

  bool contains(String productId) =>
      state.items.any((Product p) => p.id == productId);

  /// Returns false when the 4-product limit is reached.
  Future<bool> toggle(Product product) async {
    if (contains(product.id)) {
      state = CompareState(
          items: state.items.where((Product p) => p.id != product.id).toList());
      await _persist();
      return true;
    }
    if (state.items.length >= maxItems) return false;
    state = CompareState(items: <Product>[...state.items, product]);
    await _persist();
    await syncFromServer();
    return true;
  }

  Future<void> remove(String productId) async {
    state = CompareState(
        items: state.items.where((Product p) => p.id != productId).toList());
    await _persist();
  }

  Future<void> clear() async {
    state = const CompareState();
    await _persist();
  }

  /// Best-effort server comparison (richer attributes). Falls back to
  /// fetching each product detail locally when the endpoint/shape differs.
  Future<void> syncFromServer() async {
    if (state.items.length < 2) return;
    final List<String> ids = state.items.map((Product p) => p.id).toList();
    try {
      final List<Product> server = await _repo.compare(ids);
      if (server.length >= 2) {
        // Keep local attributes when the server payload is thinner.
        final Map<String, Product> localById = <String, Product>{
          for (final Product p in state.items) p.id: p,
        };
        final List<Product> merged = server.map((Product sp) {
          final Product? local = localById[sp.id];
          if (local == null) return sp;
          return sp.attributes.length >= local.attributes.length ? sp : local;
        }).toList();
        if (!mounted) return;
        state = CompareState(items: merged);
        await _persist();
        return;
      }
    } catch (_) {
      // fall through to local fetch
    }
    try {
      final List<Product> fetched = <Product>[];
      for (final String id in ids) {
        try {
          fetched.add(await _catalog.getProduct(id));
        } catch (_) {
          final Product? local =
              state.items.where((Product p) => p.id == id).firstOrNull;
          if (local != null) fetched.add(local);
        }
      }
      if (fetched.length >= 2) {
        if (!mounted) return;
        state = CompareState(items: fetched);
        await _persist();
      }
    } catch (_) {
      // local snapshots remain
    }
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}

final compareProvider =
    StateNotifierProvider<CompareNotifier, CompareState>((Ref ref) {
  return CompareNotifier(
    ref.watch(compareRepositoryProvider),
    ref.watch(catalogRepositoryProvider),
  );
});

// ---------------------------------------------------------------------------
// Cart (totals are always the backend-recalculated ones from the API)
// ---------------------------------------------------------------------------

class CartState {
  const CartState({
    this.cart = Cart.empty,
    this.loading = false,
    this.busy = false,
    this.failure,
  });

  final Cart cart;
  final bool loading;
  final bool busy;
  final ApiFailure? failure;

  int get itemCount => cart.itemCount;
}

class CartNotifier extends StateNotifier<CartState> {
  CartNotifier(this._repo) : super(const CartState()) {
    load();
  }

  final CartRepository _repo;

  Future<void> load() async {
    state = CartState(cart: state.cart, loading: true, busy: state.busy);
    try {
      // Works for signed-in users and for anonymous carts when the
      // backend supports them; a 401 simply leaves the bag empty.
      final Cart cart = await _repo.getCart();
      if (!mounted) return;
      state = CartState(cart: cart);
    } on ApiFailure catch (e) {
      if (!mounted) return;
      state = CartState(
        cart: state.cart,
        failure: e.isUnauthorized ? null : e,
      );
    }
  }

  /// Resolves the purchasable variant: explicit id wins, otherwise the
  /// default variant, else the first in-stock active variant, else first.
  static String resolveVariantId(Product product, String variantId) {
    if (variantId.isNotEmpty) return variantId;
    if (product.variants.isEmpty) return '';
    ProductVariant? chosen;
    for (final ProductVariant v in product.variants) {
      if (v.isDefault) {
        chosen = v;
        break;
      }
    }
    chosen ??= product.variants.firstWhere(
      (ProductVariant v) => v.isActive && v.inStock,
      orElse: () => product.variants.first,
    );
    return chosen.id;
  }

  Future<bool> addItem(Product product,
      {String variantId = '', int quantity = 1}) async {
    final String resolvedVariantId = resolveVariantId(product, variantId);
    if (resolvedVariantId.isEmpty) {
      state = CartState(
        cart: state.cart,
        failure: const ApiFailure(code: 'variant_required', message: ''),
      );
      return false;
    }
    state = CartState(cart: state.cart, busy: true);
    try {
      final Cart cart = await _repo.addItem(product.id,
          variantId: resolvedVariantId, quantity: quantity);
      state = CartState(cart: cart);
      return true;
    } on ApiFailure catch (e) {
      state = CartState(cart: state.cart, failure: e);
      return false;
    }
  }

  Future<void> updateQuantity(String itemId, int quantity) async {
    state = CartState(cart: state.cart, busy: true);
    try {
      final Cart cart = await _repo.updateQuantity(itemId, quantity);
      state = CartState(cart: cart);
    } on ApiFailure catch (e) {
      state = CartState(cart: state.cart, failure: e);
    }
  }

  Future<void> removeItem(String itemId) async {
    state = CartState(cart: state.cart, busy: true);
    try {
      final Cart cart = await _repo.removeItem(itemId);
      state = CartState(cart: cart);
    } on ApiFailure catch (e) {
      state = CartState(cart: state.cart, failure: e);
    }
  }

  Future<bool> applyCoupon(String code) async {
    state = CartState(cart: state.cart, busy: true);
    try {
      final Cart cart = await _repo.applyCoupon(code);
      state = CartState(cart: cart);
      return true;
    } on ApiFailure catch (e) {
      state = CartState(cart: state.cart, failure: e);
      return false;
    }
  }
}

final cartProvider = StateNotifierProvider<CartNotifier, CartState>((Ref ref) {
  return CartNotifier(ref.watch(cartRepositoryProvider));
});

// ---------------------------------------------------------------------------
// Recently viewed & search history (guest-local, shared_preferences)
// ---------------------------------------------------------------------------

class RecentNotifier extends StateNotifier<List<Product>> {
  RecentNotifier() : super(const <Product>[]) {
    _init();
  }

  Future<void> _init() async {
    final SharedPreferences prefs = await _prefs();
    if (!mounted) return;
    final String? raw = prefs.getString(_recentKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;
      state = decoded
          .map((dynamic e) =>
              Product.fromJson((e as Map).cast<String, dynamic>()))
          .toList();
    } catch (_) {
      state = const <Product>[];
    }
  }

  Future<void> add(Product product) async {
    final List<Product> next = <Product>[
      product,
      ...state.where((Product p) => p.id != product.id),
    ];
    state = next.take(20).toList();
    final SharedPreferences prefs = await _prefs();
    await prefs.setString(
      _recentKey,
      jsonEncode(state.map((Product p) => p.toJson()).toList()),
    );
  }

  Future<void> clear() async {
    state = const <Product>[];
    final SharedPreferences prefs = await _prefs();
    await prefs.remove(_recentKey);
  }
}

final recentProvider = StateNotifierProvider<RecentNotifier, List<Product>>(
    (Ref ref) => RecentNotifier());

class SearchHistoryNotifier extends StateNotifier<List<String>> {
  SearchHistoryNotifier() : super(const <String>[]) {
    _init();
  }

  Future<void> _init() async {
    final SharedPreferences prefs = await _prefs();
    if (!mounted) return;
    state = prefs.getStringList(_searchHistoryKey) ?? const <String>[];
  }

  Future<void> add(String query) async {
    final String q = query.trim();
    if (q.isEmpty) return;
    final List<String> next = <String>[
      q,
      ...state.where((String s) => s.toLowerCase() != q.toLowerCase()),
    ];
    state = next.take(10).toList();
    final SharedPreferences prefs = await _prefs();
    await prefs.setStringList(_searchHistoryKey, state);
  }

  Future<void> clear() async {
    state = const <String>[];
    final SharedPreferences prefs = await _prefs();
    await prefs.remove(_searchHistoryKey);
  }
}

final searchHistoryProvider =
    StateNotifierProvider<SearchHistoryNotifier, List<String>>(
        (Ref ref) => SearchHistoryNotifier());

// ---------------------------------------------------------------------------
// Async data providers
// ---------------------------------------------------------------------------

final homeProvider = FutureProvider<HomeData>(
    (Ref ref) => ref.watch(catalogRepositoryProvider).getHome());

final categoriesProvider = FutureProvider<List<Category>>(
    (Ref ref) => ref.watch(catalogRepositoryProvider).getCategories());

final brandsProvider = FutureProvider<List<BrandRef>>(
    (Ref ref) => ref.watch(catalogRepositoryProvider).getBrands());

final productDetailProvider = FutureProvider.family<Product, String>(
  (Ref ref, String id) => ref.watch(catalogRepositoryProvider).getProduct(id),
);

final storesProvider = FutureProvider<List<Store>>(
    (Ref ref) => ref.watch(catalogRepositoryProvider).getStores());

final storeDetailProvider = FutureProvider.family<Store, String>(
  (Ref ref, String slug) => ref.watch(catalogRepositoryProvider).getStore(slug),
);

final ordersProvider = FutureProvider<List<Order>>(
    (Ref ref) => ref.watch(orderRepositoryProvider).getOrders());

final orderDetailProvider = FutureProvider.family<Order, String>(
  (Ref ref, String id) => ref.watch(orderRepositoryProvider).getOrder(id),
);

final trackingProvider = FutureProvider.family<List<OrderEvent>, String>(
  (Ref ref, String id) => ref.watch(orderRepositoryProvider).getTracking(id),
);

final addressesProvider = FutureProvider<List<Address>>(
    (Ref ref) => ref.watch(userRepositoryProvider).getAddresses());

final notificationsProvider = FutureProvider<List<AppNotification>>(
    (Ref ref) => ref.watch(userRepositoryProvider).getNotifications());

final alertsProvider = FutureProvider<List<ProductAlert>>(
    (Ref ref) => ref.watch(userRepositoryProvider).getAlerts());

final reviewsProvider = FutureProvider.family<List<Review>, String>(
  (Ref ref, String productId) =>
      ref.watch(reviewRepositoryProvider).getReviews(productId),
);

final storeProductsProvider = FutureProvider.family<ProductPage, String>(
  (Ref ref, String sellerId) => ref
      .watch(catalogRepositoryProvider)
      .getProducts(ProductQuery(sellerId: sellerId, limit: 40)),
);
