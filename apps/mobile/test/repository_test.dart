import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wasl_marketplace/core/models/market_models.dart';
import 'package:wasl_marketplace/core/network/api_client.dart';
import 'package:wasl_marketplace/core/network/repositories.dart';
import 'package:wasl_marketplace/core/security/token_storage.dart';

class FakeTokenStorage implements TokenStorage {
  String? access;
  String? refresh;

  @override
  Future<String?> accessToken() async => access;

  @override
  Future<String?> refreshToken() async => refresh;

  @override
  Future<void> saveTokens(String a, String r) async {
    access = a;
    refresh = r;
  }

  @override
  Future<void> clear() async {
    access = null;
    refresh = null;
  }
}

/// In-memory Dio adapter. [handler] decides the response per request and
/// receives the captured [RequestOptions] (path, query, headers).
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);

  final Response<dynamic> Function(RequestOptions options) handler;
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    await requestStream?.drain<void>();
    final Response<dynamic> response = handler(options);
    return ResponseBody.fromString(
      jsonEncode(response.data),
      response.statusCode ?? 200,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

ApiClient _client(FakeAdapter adapter, FakeTokenStorage storage) {
  final Dio dio = Dio(BaseOptions(baseUrl: 'http://test/api/v1'));
  dio.httpClientAdapter = adapter;
  return ApiClient(dio: dio, tokenStorage: storage);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('CatalogRepository.getProducts sends query params and parses page',
      () async {
    final FakeAdapter adapter = FakeAdapter((RequestOptions options) {
      return Response<dynamic>(
        requestOptions: options,
        statusCode: 200,
        data: <String, dynamic>{
          'items': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 1,
              'name': 'Studio Wireless Headphones',
              'price_minor': 2490000,
            },
          ],
          'total': 1,
          'page': 1,
          'limit': 20,
        },
      );
    });
    final ApiClient api = _client(adapter, FakeTokenStorage());
    final CatalogRepository repo = CatalogRepository(api);

    final ProductPage page = await repo.getProducts(
      const ProductQuery(search: 'headphones', sort: 'price_asc'),
    );

    expect(page.items.single.name, 'Studio Wireless Headphones');
    expect(adapter.requests.single.path, contains('/products'));
    expect(adapter.requests.single.queryParameters['search'], 'headphones');
    expect(adapter.requests.single.queryParameters['sort'], 'price_asc');
  });

  test('getHome parses the home payload', () async {
    final FakeAdapter adapter = FakeAdapter((RequestOptions options) {
      return Response<dynamic>(
        requestOptions: options,
        statusCode: 200,
        data: <String, dynamic>{
          'promotions': <dynamic>[],
          'categories': <Map<String, dynamic>>[
            <String, dynamic>{'id': 1, 'name': 'Tech', 'slug': 'tech'},
          ],
          'picked_for_you': <Map<String, dynamic>>[
            <String, dynamic>{'id': 9, 'name': 'Lamp', 'price_minor': 450000},
          ],
        },
      );
    });
    final CatalogRepository repo =
        CatalogRepository(_client(adapter, FakeTokenStorage()));

    final HomeData home = await repo.getHome();
    expect(home.categories.single.name, 'Tech');
    expect(home.pickedForYou.single.name, 'Lamp');
  });

  test('401 triggers one refresh and retries with the new token', () async {
    final FakeTokenStorage storage = FakeTokenStorage()
      ..access = 'old-access'
      ..refresh = 'old-refresh';
    int productCalls = 0;
    String? seenAuthOnRetry;
    final FakeAdapter adapter = FakeAdapter((RequestOptions options) {
      if (options.path.contains('/auth/refresh')) {
        return Response<dynamic>(
          requestOptions: options,
          statusCode: 200,
          data: <String, dynamic>{
            'access_token': 'new-access',
            'refresh_token': 'new-refresh',
          },
        );
      }
      productCalls++;
      if (productCalls == 1) {
        return Response<dynamic>(
          requestOptions: options,
          statusCode: 401,
          data: <String, dynamic>{
            'error': <String, String>{
              'code': 'unauthorized',
              'message': 'expired',
            },
          },
        );
      }
      seenAuthOnRetry = options.headers['Authorization']?.toString();
      return Response<dynamic>(
        requestOptions: options,
        statusCode: 200,
        data: <String, dynamic>{
          'items': <dynamic>[],
          'total': 0,
          'page': 1,
          'limit': 20,
        },
      );
    });
    final CatalogRepository repo = CatalogRepository(_client(adapter, storage));

    final ProductPage page =
        await repo.getProducts(const ProductQuery(limit: 5));

    expect(page.items, isEmpty);
    expect(productCalls, 2);
    expect(seenAuthOnRetry, 'Bearer new-access');
    expect(storage.access, 'new-access');
    expect(storage.refresh, 'new-refresh');
  });

  test('wishlist uses /wishlist/items routes with numeric product_id',
      () async {
    final FakeAdapter adapter = FakeAdapter((RequestOptions options) {
      return Response<dynamic>(
        requestOptions: options,
        statusCode: 201,
        data: <String, dynamic>{'id': 1, 'product_id': 128},
      );
    });
    final WishlistRepository repo =
        WishlistRepository(_client(adapter, FakeTokenStorage()));

    await repo.add('128');
    expect(adapter.requests.last.path, contains('/wishlist/items'));
    expect(adapter.requests.last.method, 'POST');
    expect((adapter.requests.last.data as Map)['product_id'], 128);

    await repo.remove('128');
    expect(adapter.requests.last.method, 'DELETE');
    expect(adapter.requests.last.path, contains('/wishlist/items/128'));
  });

  test('cart add sends numeric variant_id with no fallback routes', () async {
    int calls = 0;
    final FakeAdapter adapter = FakeAdapter((RequestOptions options) {
      calls++;
      return Response<dynamic>(
        requestOptions: options,
        statusCode: 404,
        data: <String, dynamic>{
          'error': <String, String>{
            'code': 'variant_not_found',
            'message': 'missing',
          },
        },
      );
    });
    final CartRepository repo =
        CartRepository(_client(adapter, FakeTokenStorage()));

    await expectLater(
      repo.addItem('128', variantId: '286'),
      throwsA(predicate<dynamic>(
          (dynamic e) => e.toString().contains('variant_not_found'))),
    );
    expect(calls, 1); // no POST /cart fallback attempt
    final Map data = adapter.requests.single.data as Map;
    expect(data['product_id'], 128);
    expect(data['variant_id'], 286);
  });

  test('register sends full_name (backend RegisterIn)', () async {
    final FakeAdapter adapter = FakeAdapter((RequestOptions options) {
      return Response<dynamic>(
        requestOptions: options,
        statusCode: 201,
        data: <String, dynamic>{
          'access_token': 'a',
          'refresh_token': 'r',
          'user': <String, dynamic>{
            'id': 77,
            'email': 'a@b.dz',
            'full_name': 'Amine Benali',
          },
        },
      );
    });
    final AuthRepository repo =
        AuthRepository(_client(adapter, FakeTokenStorage()));

    await repo.register('Amine Benali', 'a@b.dz', 'password123');
    final Map data = adapter.requests.single.data as Map;
    expect(adapter.requests.single.path, contains('/auth/register'));
    expect(data['full_name'], 'Amine Benali');
    expect(data.containsKey('name'), isFalse);
    expect(repo.lastUser?.name, 'Amine Benali');
  });

  test('address create sends address_line + clean wilaya + wilaya_code',
      () async {
    final FakeAdapter adapter = FakeAdapter((RequestOptions options) {
      return Response<dynamic>(
        requestOptions: options,
        statusCode: 201,
        data: <String, dynamic>{
          'id': 3,
          'full_name': 'Amine Benali',
          'phone': '0550123456',
          'wilaya': 'Alger',
          'wilaya_code': '16',
          'commune': 'Alger Centre',
          'address_line': '1 Rue Didouche Mourad',
          'is_default': false,
        },
      );
    });
    final UserRepository repo =
        UserRepository(_client(adapter, FakeTokenStorage()));

    await repo.createAddress(const Address(
      fullName: 'Amine Benali',
      phone: '0550123456',
      wilaya: '16 – Alger',
      commune: 'Alger Centre',
      line1: '1 Rue Didouche Mourad',
    ));
    final Map data = adapter.requests.single.data as Map;
    expect(data['address_line'], '1 Rue Didouche Mourad');
    expect(data.containsKey('address_line1'), isFalse);
    expect(data['wilaya'], 'Alger');
    expect(data['wilaya_code'], '16');
  });

  test('address payload includes lat/lng when set by GPS', () async {
    final FakeAdapter adapter = FakeAdapter((RequestOptions options) {
      return Response<dynamic>(
        requestOptions: options,
        statusCode: 201,
        data: <String, dynamic>{
          'id': 4,
          'full_name': 'Amine Benali',
          'phone': '0550123456',
          'wilaya': 'Alger',
          'wilaya_code': '16',
          'commune': 'Alger Centre',
          'address_line': '1 Rue Didouche Mourad',
          'lat': 36.7538,
          'lng': 3.0588,
          'is_default': false,
        },
      );
    });
    final UserRepository repo =
        UserRepository(_client(adapter, FakeTokenStorage()));

    final Address saved = await repo.createAddress(const Address(
      fullName: 'Amine Benali',
      phone: '0550123456',
      wilaya: '16 – Alger',
      commune: 'Alger Centre',
      line1: '1 Rue Didouche Mourad',
      lat: 36.7538,
      lng: 3.0588,
    ));
    final Map data = adapter.requests.single.data as Map;
    expect(data['lat'], 36.7538);
    expect(data['lng'], 3.0588);
    expect(saved.lat, 36.7538);
    expect(saved.lng, 3.0588);
  });

  test('checkout parses orders[0] from the checkout envelope', () async {
    final dynamic fixture = jsonDecode(
        File('test/fixtures/checkout_response.json').readAsStringSync());
    final FakeAdapter adapter = FakeAdapter((RequestOptions options) {
      return Response<dynamic>(
        requestOptions: options,
        statusCode: 201,
        data: fixture,
      );
    });
    final CheckoutRepository repo =
        CheckoutRepository(_client(adapter, FakeTokenStorage()));

    final Order order = await repo.placeOrder(
      idempotencyKey: 'idem-1',
      addressId: '3',
      deliveryMethod: 'standard',
      paymentMethod: 'cod',
    );
    expect(order.id, '9001');
    expect(order.number, 'VOR-9001');
    expect(order.items.single.name, 'Indoor Herb Garden Kit');
    final Map data = adapter.requests.single.data as Map;
    expect(data['address_id'], 3);
    expect(data['idempotency_key'], 'idem-1');
    expect(adapter.requests.single.path, contains('/checkout'));
  });

  test('notification prefs map UI keys to backend keys via PUT', () async {
    final FakeAdapter adapter = FakeAdapter((RequestOptions options) {
      return Response<dynamic>(
        requestOptions: options,
        statusCode: 200,
        data: <String, dynamic>{},
      );
    });
    final UserRepository repo =
        UserRepository(_client(adapter, FakeTokenStorage()));

    await repo.saveNotificationPreferences(<String, bool>{
      'orders': false,
      'offers': true,
      'price_alerts': true,
      'stock_alerts': false,
      'email': true,
      'push': false,
    });
    expect(adapter.requests.single.method, 'PUT');
    final Map data = adapter.requests.single.data as Map;
    expect(data['order_updates'], isFalse);
    expect(data['marketing'], isTrue);
    expect(data['email_enabled'], isTrue);
    expect(data['push_enabled'], isFalse);
    expect(data.containsKey('orders'), isFalse);
  });

  test('markRead uses PATCH /notifications/{id}/read only', () async {
    final FakeAdapter adapter = FakeAdapter((RequestOptions options) {
      return Response<dynamic>(
        requestOptions: options,
        statusCode: 200,
        data: <String, dynamic>{'id': 9, 'is_read': true},
      );
    });
    final UserRepository repo =
        UserRepository(_client(adapter, FakeTokenStorage()));

    await repo.markRead('9');
    expect(adapter.requests.single.method, 'PATCH');
    expect(adapter.requests.single.path, contains('/notifications/9/read'));
  });

  test('error envelope maps to ApiFailure code/message', () async {
    final FakeAdapter adapter = FakeAdapter((RequestOptions options) {
      return Response<dynamic>(
        requestOptions: options,
        statusCode: 404,
        data: <String, dynamic>{
          'error': <String, String>{
            'code': 'not_found',
            'message': 'Product missing',
          },
        },
      );
    });
    final CatalogRepository repo =
        CatalogRepository(_client(adapter, FakeTokenStorage()));

    await expectLater(
      repo.getProduct('nope'),
      throwsA(
        predicate<dynamic>(
          (dynamic e) =>
              e.toString().contains('not_found') &&
              e.toString().contains('Product missing'),
        ),
      ),
    );
  });
}
