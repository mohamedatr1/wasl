import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vorio_marketplace/core/models/market_models.dart';
import 'package:vorio_marketplace/core/network/api_client.dart';
import 'package:vorio_marketplace/core/network/repositories.dart';
import 'package:vorio_marketplace/core/security/token_storage.dart';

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
