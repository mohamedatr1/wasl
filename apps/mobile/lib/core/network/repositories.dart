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

/// Backend ids are integers; send them as numbers when they parse.
Object _numId(String id) => int.tryParse(id) ?? id;

class CatalogRepository {
  CatalogRepository(this._api);
  final ApiClient _api;

  Future<void> trackSearchClick(String productId, String query) async {
    final int? pid = int.tryParse(productId);
    if (pid == null || query.trim().isEmpty) return;
    try {
      await _api.post('/search/events/click', data: <String, dynamic>{
        'product_id': pid,
        'query': query.trim(),
      });
    } catch (_) {
      // Best-effort analytics; never block navigation.
    }
  }

  Future<HomeData> getHome() async =>
      HomeData.fromJson(await _api.get('/home'));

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
    final dynamic body = await _api.get('/products', query: query.toParams());
    return ProductPage.fromJson(body, page: query.page, limit: query.limit);
  }

  Future<Product> getProduct(String idOrSlug) async {
    final Map<String, dynamic> m = _m(await _api.get('/products/$idOrSlug'));
    return Product.fromJson(m);
  }

  Future<List<String>> getPopularSearches() async {
    try {
      final Map<String, dynamic> m = _m(await _api.get('/search/popular'));
      final dynamic terms = m['terms'];
      if (terms is List) {
        return terms
            .map((dynamic e) => e.toString())
            .where((String s) => s.isNotEmpty)
            .toList();
      }
      return <String>[];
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
      // Backend: {items:[{type,id,title:{en,fr,ar},slug}]}.
      return extractList(body)
          .map((dynamic e) {
            if (e is Map) {
              final Map<String, dynamic> m = _m(e);
              return localizedString(
                  m['title'] ?? m['term'] ?? m['suggestion'] ?? m['name']);
            }
            return e.toString();
          })
          .where((String s) => s.isNotEmpty)
          .toList();
    } catch (_) {
      return <String>[];
    }
  }

  Future<List<Store>> getStores() async {
    final dynamic body = await _api.get('/stores');
    return extractList(body).map((dynamic e) => Store.fromJson(_m(e))).toList();
  }

  Future<Store> getStore(String slug) async =>
      Store.fromJson(_m(await _api.get('/stores/$slug')));
}

class AuthRepository {
  AuthRepository(this._api);
  final ApiClient _api;

  /// User object embedded in login/register responses, used as an
  /// immediate profile source before/without a follow-up /auth/me call.
  AppUser? lastUser;

  Future<AuthTokens> _saveTokens(dynamic body) async {
    final AuthTokens? tokens = ApiClient.parseTokens(body);
    if (tokens == null) {
      throw const ApiFailure(code: 'invalid_response', message: '');
    }
    await _api.tokenStorage.saveTokens(tokens.accessToken, tokens.refreshToken);
    final dynamic user = _m(body)['user'];
    if (user is Map) lastUser = AppUser.fromJson(_m(user));
    return tokens;
  }

  Future<AppUser> me() async =>
      AppUser.fromJson(_m(await _api.get('/auth/me')));

  Future<AppUser> updateMe({
    String? fullName,
    String? phone,
    String? locale,
    String? avatarUrl,
  }) async {
    final Map<String, dynamic> data = <String, dynamic>{};
    if (fullName != null) data['full_name'] = fullName;
    if (phone != null) data['phone'] = phone;
    if (locale != null) data['locale'] = locale;
    if (avatarUrl != null) data['avatar_url'] = avatarUrl;
    return AppUser.fromJson(_m(await _api.patch('/auth/me', data: data)));
  }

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
      'full_name': name.trim(),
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

  Future<void> changePassword(String current, String next) async {
    await _api.post('/auth/change-password', data: <String, dynamic>{
      'current_password': current,
      'new_password': next,
    });
  }

  Future<void> deleteAccount(String password) async {
    await _api.post('/auth/delete-account', data: <String, dynamic>{
      'password': password,
    });
  }

  /// Upload an avatar image from a local file path; returns the stored URL.
  Future<String> uploadAvatar(String filePath) =>
      _api.uploadImage(filePath, kind: 'avatar');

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

class MessagesRepository {
  MessagesRepository(this._api);
  final ApiClient _api;

  Future<List<Conversation>> listConversations() async {
    final dynamic body = await _api.get('/conversations');
    final List<dynamic> items = body is Map
        ? ((body['items'] as List<dynamic>?) ?? <dynamic>[])
        : (body as List<dynamic>? ?? <dynamic>[]);
    return items
        .map((dynamic e) =>
            e is Map ? Conversation.fromJson(_m(e)) : const Conversation())
        .toList();
  }

  Future<ConversationDetail> getConversation(String id) async =>
      ConversationDetail.fromJson(_m(await _api.get('/conversations/$id')));

  Future<Conversation> startConversation({
    String? sellerId,
    String? storeSlug,
    String? orderId,
    String? message,
  }) async {
    final Map<String, dynamic> data = <String, dynamic>{};
    if (sellerId != null && sellerId.isNotEmpty) {
      final int? sid = int.tryParse(sellerId);
      if (sid != null) data['seller_id'] = sid;
    }
    if (storeSlug != null && storeSlug.isNotEmpty)
      data['store_slug'] = storeSlug;
    if (orderId != null && orderId.isNotEmpty) {
      final int? oid = int.tryParse(orderId);
      if (oid != null) data['order_id'] = oid;
    }
    if (message != null && message.isNotEmpty) data['body'] = message;
    final dynamic body = await _api.post('/conversations', data: data);
    final dynamic conv = body is Map ? body['conversation'] : body;
    return conv is Map ? Conversation.fromJson(_m(conv)) : const Conversation();
  }

  Future<ChatMessage> sendMessage(String conversationId, String body) async =>
      ChatMessage.fromJson(_m(await _api.post(
          '/conversations/$conversationId/messages',
          data: <String, dynamic>{
            'body': body,
          })));

  Future<void> markRead(String conversationId) async {
    await _api
        .post('/conversations/$conversationId/read', data: <String, dynamic>{});
  }

  /// Ephemeral typing signal to the other participant.
  Future<void> sendTyping(String conversationId) async {
    await _api.post('/conversations/$conversationId/typing',
        data: <String, dynamic>{});
  }

  /// Realtime SSE stream for the signed-in user (message / typing / read).
  Stream<Map<String, dynamic>> streamEvents() => _api.conversationStream();
}

class CartRepository {
  CartRepository(this._api);
  final ApiClient _api;

  Future<Cart> getCart() async => Cart.fromJson(await _api.get('/cart'));

  Future<Cart> addItem(String productId,
      {String variantId = '', int quantity = 1}) async {
    // Backend CartAddIn: {product_id:int, variant_id:int (required), quantity}.
    final dynamic body = await _api.post('/cart/items', data: <String, dynamic>{
      'product_id': _numId(productId),
      'variant_id': _numId(variantId),
      'quantity': quantity,
    });
    return Cart.fromJson(body);
  }

  Future<Cart> updateQuantity(String itemId, int quantity) async {
    final dynamic body = await _api.patch('/cart/items/$itemId',
        data: <String, dynamic>{'quantity': quantity});
    return Cart.fromJson(body);
  }

  Future<Cart> removeItem(String itemId) async {
    final dynamic body = await _api.delete('/cart/items/$itemId');
    return Cart.fromJson(body);
  }

  Future<Cart> applyCoupon(String code) async {
    final dynamic body =
        await _api.post('/cart/coupon', data: <String, dynamic>{
      'code': code.trim().toUpperCase(),
    });
    return Cart.fromJson(body);
  }
}

class CheckoutRepository {
  CheckoutRepository(this._api);
  final ApiClient _api;

  Future<CheckoutPreview> preview({
    String? addressId,
    Map<String, dynamic>? address,
    String deliveryMethod = 'standard',
    String paymentMethod = 'cod',
    String? couponCode,
  }) async {
    final Map<String, dynamic> payload = <String, dynamic>{
      'delivery_method': deliveryMethod,
      'payment_method': paymentMethod,
      if (addressId != null && addressId.isNotEmpty)
        'address_id': _numId(addressId),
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
      if (addressId != null && addressId.isNotEmpty)
        'address_id': _numId(addressId),
      if (address != null) 'address': address,
      if (couponCode != null && couponCode.isNotEmpty)
        'coupon_code': couponCode,
    };
    final dynamic body = await _api.postIdempotent('/checkout',
        data: payload, idempotencyKey: idempotencyKey);
    final Map<String, dynamic> m = _m(body);
    // Backend checkout returns {checkout_group_id, totals..., orders:[...]};
    // the confirmation order is orders[0] (one order per seller group).
    final dynamic orders = m['orders'];
    if (orders is List && orders.isNotEmpty) {
      return Order.fromJson(_m(orders.first));
    }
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
    return extractList(body).map((dynamic e) => Order.fromJson(_m(e))).toList();
  }

  Future<Order> getOrder(String id) async =>
      Order.fromJson(_m(await _api.get('/orders/$id')));

  Future<List<OrderEvent>> getTracking(String id) async {
    final Map<String, dynamic> m = _m(await _api.get('/orders/$id/tracking'));
    final dynamic events = m['events'] ?? _m(m['shipment'])['events'];
    return extractList(events ?? <dynamic>[])
        .map((dynamic e) => OrderEvent.fromJson(_m(e)))
        .toList();
  }

  Future<void> cancelOrder(String id, {String? reason}) async {
    await _api.post('/orders/$id/cancel');
  }

  Future<void> requestReturn(String id, String reason) async {
    await _api.post('/orders/$id/returns', data: <String, dynamic>{
      'reason': reason,
    });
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
    await _api.post('/wishlist/items', data: <String, dynamic>{
      'product_id': _numId(productId),
    });
  }

  Future<void> remove(String productId) async {
    await _api.delete('/wishlist/items/$productId');
  }
}

class CompareRepository {
  CompareRepository(this._api);
  final ApiClient _api;

  /// Server comparison when available; callers fall back to locally
  /// fetched product details (category attributes are merged client-side).
  Future<List<Product>> compare(List<String> productIds) async {
    final List<int> intIds = productIds
        .map((String id) => int.tryParse(id))
        .whereType<int>()
        .toList();
    if (intIds.isEmpty) {
      throw const ApiFailure(code: 'invalid_product_id', message: '');
    }
    final dynamic body = await _api.post('/compare', data: <String, dynamic>{
      'product_ids': intIds,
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

  /// Backend ReviewIn: {order_item_id, rating, body} — reviews are tied to
  /// a delivered order item (verified purchase), never to a bare product.
  Future<void> addReview({
    required String orderItemId,
    required int rating,
    String? body,
  }) async {
    await _api.post('/reviews', data: <String, dynamic>{
      'order_item_id': _numId(orderItemId),
      'rating': rating,
      if (body != null && body.trim().isNotEmpty) 'body': body.trim(),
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
    final dynamic body = await _api.put('/users/me/addresses/${address.id}',
        data: address.toJson());
    return Address.fromJson(_m(body));
  }

  Future<void> deleteAddress(String id) async {
    await _api.delete('/users/me/addresses/$id');
  }

  // Follows + coupons ---------------------------------------------------------
  Future<Map<String, dynamic>> followSeller(String sellerId) async => _m(
      await _api.post('/sellers/$sellerId/follow', data: <String, dynamic>{}));

  Future<Map<String, dynamic>> unfollowSeller(String sellerId) async =>
      _m(await _api.delete('/sellers/$sellerId/follow'));

  Future<List<FollowedStore>> getFollows() async {
    final dynamic body = await _api.get('/me/follows');
    return extractList(body)
        .map((dynamic e) => FollowedStore.fromJson(_m(e)))
        .toList();
  }

  Future<List<AvailableCoupon>> getAvailableCoupons() async {
    final dynamic body = await _api.get('/coupons/available');
    return extractList(body)
        .map((dynamic e) => AvailableCoupon.fromJson(_m(e)))
        .toList();
  }

  // Notifications ---------------------------------------------------------
  Future<List<AppNotification>> getNotifications() async {
    final dynamic body = await _api.get('/notifications');
    return extractList(body)
        .map((dynamic e) => AppNotification.fromJson(_m(e)))
        .toList();
  }

  Future<void> markRead(String id) async {
    await _api.patch('/notifications/$id/read',
        data: <String, dynamic>{'is_read': true});
  }

  /// UI keys -> backend NotificationPrefsIn keys.
  static const Map<String, String> _prefsKeyMap = <String, String>{
    'orders': 'order_updates',
    'offers': 'marketing',
    'price_alerts': 'price_alerts',
    'stock_alerts': 'stock_alerts',
    'email': 'email_enabled',
    'push': 'push_enabled',
  };

  Future<Map<String, bool>> getNotificationPreferences() async {
    try {
      final Map<String, dynamic> m =
          _m(await _api.get('/notifications/preferences'));
      bool read(String backendKey, bool fallback) {
        final dynamic v = m[backendKey];
        if (v is bool) return v;
        if (v is num) return v != 0;
        return fallback;
      }

      return _prefsKeyMap.map(
        (String uiKey, String backendKey) =>
            MapEntry<String, bool>(uiKey, read(backendKey, true)),
      );
    } catch (_) {
      return _prefsKeyMap
          .map((String k, String _) => MapEntry<String, bool>(k, true));
    }
  }

  Future<void> saveNotificationPreferences(Map<String, bool> prefs) async {
    final Map<String, dynamic> payload = <String, dynamic>{};
    prefs.forEach((String uiKey, bool value) {
      final String? backendKey = _prefsKeyMap[uiKey];
      if (backendKey != null) payload[backendKey] = value;
    });
    await _api.put('/notifications/preferences', data: payload);
  }

  // Alerts ----------------------------------------------------------------
  Future<void> createPriceAlert(String productId, int targetPriceMinor) async {
    await _api.post('/alerts/price', data: <String, dynamic>{
      'product_id': _numId(productId),
      'target_price_minor': targetPriceMinor,
    });
  }

  Future<void> createStockAlert(String productId) async {
    await _api.post('/alerts/stock', data: <String, dynamic>{
      'product_id': _numId(productId),
    });
  }

  Future<List<ProductAlert>> getAlerts() async {
    // The backend exposes alert creation but no list endpoint; surface an
    // empty list honestly instead of fabricating alerts.
    try {
      final dynamic body = await _api.get('/alerts');
      return extractList(body)
          .map((dynamic e) => ProductAlert.fromJson(_m(e)))
          .toList();
    } on ApiFailure {
      return <ProductAlert>[];
    }
  }

  Future<void> deleteAlert(String id) async {
    await _api.delete('/alerts/$id');
  }
}
