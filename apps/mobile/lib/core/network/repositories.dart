import '../errors/api_error.dart';
import '../models/market_models.dart';
import '../security/token_storage.dart';
import 'api_client.dart';

Map<String, dynamic> _m(dynamic body) {
  final dynamic data = unwrapData(body);
  if (data is Map) {
    return data.map((dynamic k, dynamic v) => MapEntry('$k', v));
  }
  return <String, dynamic>{};
}

/// Tries a primary path, then fallbacks (used where the REST shape has
/// two common spellings, e.g. POST /cart/items vs POST /cart).
Future<dynamic> _tryPaths(
  ApiClient api,
  List<Future<dynamic> Function()> attempts,
) async {
  ApiFailure? lastError;
  for (final Future<dynamic> Function() attempt in attempts) {
    try {
      return await attempt();
    } on ApiFailure catch (e) {
      lastError = e;
      if (e.statusCode != 404 && e.statusCode != 405) rethrow;
    }
  }
  throw lastError ?? const ApiFailure(code: 'server_error', message: '');
}

class CatalogRepository {
  CatalogRepository(this._api);
  final ApiClient _api;

  Future<HomeData> getHome() async => HomeData.fromJson(await _api.get('/home'));

  Future<List<Category>> getCategories() async {
    final dynamic body = await _api.get('/categories');
    return extractList(body)
        .map((dynamic e) => Category.fromJson(_m(e)))
        .toList();
  }

  Future<List<BrandRef>> getBrands() async {
    final dynamic body = await _api.get('/brands');
    return extractList(body)
        .map((dynamic e) => BrandRef.fromJson(_m(e)))
        .toList();
  }

  Future<ProductPage> getProducts(ProductQuery query) async {
    final dynamic body =
        await _api.get('/products', query: query.toParams());
    return ProductPage.fromJson(body, page: query.page, limit: query.limit);
  }

  Future<Product> getProduct(String idOrSlug) async {
    final Map<String, dynamic> m = _m(await _api.get('/products/$idOrSlug'));
    return Product.fromJson(m);
  }

  Future<List<String>> getPopularSearches() async {
    try {
      final dynamic body = await _api.get('/search/popular');
      return extractList(body)
          .map((dynamic e) =>
              e is Map ? (_m(e)['term'] ?? _m(e)['query'] ?? '').toString() : e.toString())
          .where((String s) => s.isNotEmpty)
          .toList();
    } catch (_) {
      return <String>[];
    }
  }

  Future<List<String>> getSuggestions(String query) async {
    if (query.trim().isEmpty) return <String>[];
    try {
      final dynamic body =
          await _api.get('/search/suggestions', query: <String, dynamic>{
        'q': query,
      });
      return extractList(body)
          .map((dynamic e) =>
              e is Map ? (_m(e)['term'] ?? _m(e)['suggestion'] ?? _m(e)['name'] ?? '').toString() : e.toString())
          .where((String s) => s.isNotEmpty)
          .toList();
    } catch (_) {
      return <String>[];
    }
  }

  Future<List<Store>> getStores() async {
    final dynamic body = await _api.get('/stores');
    return extractList(body)
        .map((dynamic e) => Store.fromJson(_m(e)))
        .toList();
  }

  Future<Store> getStore(String slug) async =>
      Store.fromJson(_m(await _api.get('/stores/$slug')));
}

class AuthRepository {
  AuthRepository(this._api);
  final ApiClient _api;

  Future<AuthTokens> _saveTokens(dynamic body) async {
    final AuthTokens? tokens = ApiClient.parseTokens(body);
    if (tokens == null) {
      throw const ApiFailure(code: 'invalid_response', message: '');
    }
    await _api.tokenStorage
        .saveTokens(tokens.accessToken, tokens.refreshToken);
    return tokens;
  }

  Future<AppUser> me() async => AppUser.fromJson(_m(await _api.get('/auth/me')));

  Future<AuthTokens> login(String email, String password) async {
    final dynamic body = await _api.post('/auth/login', data: <String, dynamic>{
      'email': email.trim(),
      'password': password,
    });
    return _saveTokens(body);
  }

  Future<AuthTokens> register(
      String name, String email, String password) async {
    final dynamic body =
        await _api.post('/auth/register', data: <String, dynamic>{
      'name': name.trim(),
      'email': email.trim(),
      'password': password,
    });
    return _saveTokens(body);
  }

  Future<void> logout() async {
    try {
      await _api.post('/auth/logout', data: <String, dynamic>{});
    } catch (_) {
      // Local logout always succeeds even if the server call fails.
    }
    await _api.tokenStorage.clear();
  }

  Future<void> requestPasswordReset(String email) async {
    await _api.post('/auth/password-reset/request', data: <String, dynamic>{
      'email': email.trim(),
    });
  }

  Future<void> confirmPasswordReset(String token, String newPassword) async {
    await _api.post('/auth/password-reset/confirm', data: <String, dynamic>{
      'token': token.trim(),
      'new_password': newPassword,
    });
  }
}

class CartRepository {
  CartRepository(this._api);
  final ApiClient _api;

  Future<Cart> getCart() async => Cart.fromJson(await _api.get('/cart'));

  Future<Cart> addItem(String productId,
      {String variantId = '', int quantity = 1}) async {
    final Map<String, dynamic> payload = <String, dynamic>{
      'product_id': productId,
      'quantity': quantity,
      if (variantId.isNotEmpty) 'variant_id': variantId,
    };
    final dynamic body = await _tryPaths(_api, <Future<dynamic> Function()>[
      () => _api.post('/cart/items', data: payload),
      () => _api.post('/cart', data: payload),
    ]);
    return _cartOrRefetch(body);
  }

  Future<Cart> updateQuantity(String itemId, int quantity) async {
    final Map<String, dynamic> payload = <String, dynamic>{
      'quantity': quantity,
    };
    final dynamic body = await _tryPaths(_api, <Future<dynamic> Function()>[
      () => _api.patch('/cart/items/$itemId', data: payload),
      () => _api.put('/cart/items/$itemId', data: payload),
      () => _api.patch('/cart/$itemId', data: payload),
    ]);
    return _cartOrRefetch(body);
  }

  Future<Cart> removeItem(String itemId) async {
    final dynamic body = await _tryPaths(_api, <Future<dynamic> Function()>[
      () => _api.delete('/cart/items/$itemId'),
      () => _api.delete('/cart/$itemId'),
    ]);
    return _cartOrRefetch(body);
  }

  Future<Cart> applyCoupon(String code) async {
    final dynamic body = await _api.post('/cart/coupon', data: <String, dynamic>{
      'coupon_code': code.trim().toUpperCase(),
      'code': code.trim().toUpperCase(),
    });
    return _cartOrRefetch(body);
  }

  Future<Cart> _cartOrRefetch(dynamic body) async {
    if (body is Map && (_m(body).containsKey('items') || _m(body).containsKey('groups') || _m(body).containsKey('totals'))) {
      return Cart.fromJson(body);
    }
    return getCart();
  }
}

class CheckoutRepository {
  CheckoutRepository(this._api);
  final ApiClient _api;

  Future<CheckoutPreview> preview({
    String? addressId,
    Map<String, dynamic>? address,
    String deliveryMethod = 'standard',
    String? couponCode,
  }) async {
    final Map<String, dynamic> payload = <String, dynamic>{
      'delivery_method': deliveryMethod,
      if (addressId != null && addressId.isNotEmpty) 'address_id': addressId,
      if (address != null) 'address': address,
      if (couponCode != null && couponCode.isNotEmpty)
        'coupon_code': couponCode,
    };
    final dynamic body = await _api.post('/checkout/preview', data: payload);
    return CheckoutPreview.fromJson(body);
  }

  Future<Order> placeOrder({
    required String idempotencyKey,
    String? addressId,
    Map<String, dynamic>? address,
    required String deliveryMethod,
    required String paymentMethod,
    String? couponCode,
  }) async {
    final Map<String, dynamic> payload = <String, dynamic>{
      'delivery_method': deliveryMethod,
      'payment_method': paymentMethod,
      'idempotency_key': idempotencyKey,
      if (addressId != null && addressId.isNotEmpty) 'address_id': addressId,
      if (address != null) 'address': address,
      if (couponCode != null && couponCode.isNotEmpty)
        'coupon_code': couponCode,
    };
    final dynamic body = await _api.postIdempotent('/checkout',
        data: payload, idempotencyKey: idempotencyKey);
    final Map<String, dynamic> m = _m(body);
    final Map<String, dynamic> orderMap =
        m['order'] is Map ? _m(m['order']) : m;
    return Order.fromJson(orderMap);
  }
}

class OrderRepository {
  OrderRepository(this._api);
  final ApiClient _api;

  Future<List<Order>> getOrders() async {
    final dynamic body = await _api.get('/orders');
    return extractList(body)
        .map((dynamic e) => Order.fromJson(_m(e)))
        .toList();
  }

  Future<Order> getOrder(String id) async =>
      Order.fromJson(_m(await _api.get('/orders/$id')));

  Future<List<OrderEvent>> getTracking(String id) async {
    final dynamic body = await _tryPaths(_api, <Future<dynamic> Function()>[
      () => _api.get('/orders/$id/tracking'),
    ]);
    final Map<String, dynamic> m = _m(body);
    final dynamic events = m['events'] ?? m['timeline'] ?? body;
    return extractList(events is List ? events : body)
        .map((dynamic e) => OrderEvent.fromJson(_m(e)))
        .toList();
  }

  Future<void> cancelOrder(String id, {String? reason}) async {
    await _api.post('/orders/$id/cancel', data: <String, dynamic>{
      if (reason != null && reason.isNotEmpty) 'reason': reason,
    });
  }

  Future<void> requestReturn(String id, String reason) async {
    await _tryPaths(_api, <Future<dynamic> Function()>[
      () => _api.post('/orders/$id/returns', data: <String, dynamic>{
            'reason': reason,
          }),
      () => _api.post('/orders/$id/return', data: <String, dynamic>{
            'reason': reason,
          }),
    ]);
  }
}

class WishlistRepository {
  WishlistRepository(this._api);
  final ApiClient _api;

  Future<List<Product>> getWishlist() async {
    final dynamic body = await _api.get('/wishlist');
    return extractList(body)
        .map((dynamic e) => Product.fromJson(_m(e)))
        .where((Product p) => p.id.isNotEmpty)
        .toList();
  }

  Future<void> add(String productId) async {
    await _api.post('/wishlist', data: <String, dynamic>{
      'product_id': productId,
    });
  }

  Future<void> remove(String productId) async {
    await _tryPaths(_api, <Future<dynamic> Function()>[
      () => _api.delete('/wishlist/$productId'),
      () => _api.delete('/wishlist', data: <String, dynamic>{
            'product_id': productId,
          }),
    ]);
  }
}

class CompareRepository {
  CompareRepository(this._api);
  final ApiClient _api;

  /// Server comparison when available; callers fall back to locally
  /// fetched product details (category attributes are merged client-side).
  Future<List<Product>> compare(List<String> productIds) async {
    final dynamic body = await _api.post('/compare', data: <String, dynamic>{
      'product_ids': productIds,
    });
    final List<dynamic> raw = extractList(body);
    if (raw.isEmpty && body is Map && _m(body)['items'] is List) {
      return (_m(body)['items'] as List<dynamic>)
          .map((dynamic e) => Product.fromJson(_m(e)))
          .toList();
    }
    return raw
        .map((dynamic e) => Product.fromJson(_m(e)))
        .where((Product p) => p.id.isNotEmpty || p.name.isNotEmpty)
        .toList();
  }
}

class ReviewRepository {
  ReviewRepository(this._api);
  final ApiClient _api;

  Future<List<Review>> getReviews(String productId) async {
    final dynamic body = await _api.get('/products/$productId/reviews');
    return extractList(body)
        .map((dynamic e) => Review.fromJson(_m(e)))
        .toList();
  }

  Future<void> addReview(String productId, int rating, String comment) async {
    await _api.post('/reviews', data: <String, dynamic>{
      'product_id': productId,
      'rating': rating,
      if (comment.trim().isNotEmpty) 'comment': comment.trim(),
    });
  }
}

class UserRepository {
  UserRepository(this._api);
  final ApiClient _api;

  // Addresses -------------------------------------------------------------
  Future<List<Address>> getAddresses() async {
    final dynamic body = await _api.get('/users/me/addresses');
    return extractList(body)
        .map((dynamic e) => Address.fromJson(_m(e)))
        .toList();
  }

  Future<Address> createAddress(Address address) async {
    final dynamic body =
        await _api.post('/users/me/addresses', data: address.toJson());
    return Address.fromJson(_m(body));
  }

  Future<Address> updateAddress(Address address) async {
    final dynamic body = await _api.put(
        '/users/me/addresses/${address.id}',
        data: address.toJson());
    return Address.fromJson(_m(body));
  }

  Future<void> deleteAddress(String id) async {
    await _api.delete('/users/me/addresses/$id');
  }

  // Notifications ---------------------------------------------------------
  Future<List<AppNotification>> getNotifications() async {
    final dynamic body = await _api.get('/notifications');
    return extractList(body)
        .map((dynamic e) => AppNotification.fromJson(_m(e)))
        .toList();
  }

  Future<void> markRead(String id) async {
    await _tryPaths(_api, <Future<dynamic> Function()>[
      () => _api.post('/notifications/$id/read', data: <String, dynamic>{}),
      () => _api.patch('/notifications/$id/read', data: <String, dynamic>{'is_read': true}),
    ]);
  }

  Future<void> markAllRead() async {
    await _tryPaths(_api, <Future<dynamic> Function()>[
      () => _api.post('/notifications/read-all', data: <String, dynamic>{}),
      () => _api.post('/notifications/mark-all-read', data: <String, dynamic>{}),
    ]);
  }

  Future<Map<String, bool>> getNotificationPreferences() async {
    try {
      final Map<String, dynamic> m =
          _m(await _api.get('/notifications/preferences'));
      bool read(String key, bool fallback) {
        final dynamic v = m[key];
        if (v is bool) return v;
        if (v is num) return v != 0;
        return fallback;
      }

      return <String, bool>{
        'orders': read('orders', true),
        'offers': read('offers', true),
        'price_alerts': read('price_alerts', true),
        'stock_alerts': read('stock_alerts', true),
      };
    } catch (_) {
      return <String, bool>{
        'orders': true,
        'offers': true,
        'price_alerts': true,
        'stock_alerts': true,
      };
    }
  }

  Future<void> saveNotificationPreferences(Map<String, bool> prefs) async {
    await _tryPaths(_api, <Future<dynamic> Function()>[
      () => _api.put('/notifications/preferences', data: prefs),
      () => _api.patch('/notifications/preferences', data: prefs),
      () => _api.post('/notifications/preferences', data: prefs),
    ]);
  }

  // Alerts ----------------------------------------------------------------
  Future<void> createPriceAlert(String productId, int targetPriceMinor) async {
    await _api.post('/alerts/price', data: <String, dynamic>{
      'product_id': productId,
      'target_price_minor': targetPriceMinor,
    });
  }

  Future<void> createStockAlert(String productId) async {
    await _api.post('/alerts/stock', data: <String, dynamic>{
      'product_id': productId,
    });
  }

  Future<List<ProductAlert>> getAlerts() async {
    final dynamic body = await _tryPaths(_api, <Future<dynamic> Function()>[
      () => _api.get('/alerts'),
    ]);
    return extractList(body)
        .map((dynamic e) => ProductAlert.fromJson(_m(e)))
        .toList();
  }

  Future<void> deleteAlert(String id) async {
    await _api.delete('/alerts/$id');
  }
}
