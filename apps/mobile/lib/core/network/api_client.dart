import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import '../errors/api_error.dart';
import '../models/market_models.dart';
import '../security/token_storage.dart';

typedef SessionExpiredCallback = void Function();

/// Dio wrapper for the WASL API (`/api/v1`).
///
/// - Attaches the Bearer access token from secure storage.
/// - On a 401 (once per request) silently refreshes via
///   `POST /auth/refresh` and retries the original request.
/// - Maps the `{error:{code,message}}` envelope to [ApiFailure].
/// - Idempotency keys are sent by callers on checkout via [postIdempotent].
class ApiClient {
  ApiClient({
    TokenStorage? tokenStorage,
    Dio? dio,
    SessionExpiredCallback? onSessionExpired,
    String? baseUrl,
  })  : tokenStorage = tokenStorage ?? SecureTokenStorage(),
        onSessionExpired = onSessionExpired {
    this.dio = dio ??
        Dio(BaseOptions(
          baseUrl: baseUrl ?? AppConfig.apiBaseUrl,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 20),
          sendTimeout: const Duration(seconds: 20),
          headers: <String, dynamic>{
            'Accept': 'application/json',
            'Content-Type': 'application/json',
          },
        ));
    this.dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: _onRequest,
            onError: _onError,
          ),
        );
  }

  final TokenStorage tokenStorage;
  final SessionExpiredCallback? onSessionExpired;
  late final Dio dio;

  Completer<AuthTokens?>? _refreshCompleter;

  static const String _guestTokenKey = 'guest_token';

  Future<String?> _storedGuestToken() async {
    try {
      return (await SharedPreferences.getInstance()).getString(_guestTokenKey);
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveGuestToken(String? token) async {
    if (token == null || token.isEmpty) return;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      if (prefs.getString(_guestTokenKey) != token) {
        await prefs.setString(_guestTokenKey, token);
      }
    } catch (_) {
      // Guest carts also work without persistence (new token per install).
    }
  }

  /// Captures the guest-cart token from the `X-Guest-Token` response
  /// header or the `guest_token` body field (backend cart_out).
  void _captureGuestToken(Response<dynamic> response) {
    final String? header = response.headers.value('x-guest-token');
    if (header != null && header.isNotEmpty) {
      _saveGuestToken(header);
      return;
    }
    final dynamic data = response.data;
    if (data is Map) {
      dynamic token = data['guest_token'];
      if (token == null && data['data'] is Map) {
        token = (data['data'] as Map)['guest_token'];
      }
      if (token is String && token.isNotEmpty) _saveGuestToken(token);
    }
  }

  Future<void> _onRequest(
      RequestOptions options, RequestInterceptorHandler handler) async {
    final bool skipAuth = options.extra['skipAuth'] == true;
    if (!skipAuth) {
      final String? token = await tokenStorage.accessToken();
      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }
    if (options.path.contains('/cart') || options.path.contains('/checkout')) {
      final String? guestToken = await _storedGuestToken();
      if (guestToken != null && guestToken.isNotEmpty) {
        options.headers['X-Guest-Token'] = guestToken;
      }
    }
    handler.next(options);
  }

  Future<void> _onError(
      DioException error, ErrorInterceptorHandler handler) async {
    final RequestOptions options = error.requestOptions;
    final bool alreadyRetried = options.extra['__retried'] == true;
    final bool skipAuth = options.extra['skipAuth'] == true;
    final bool isRefreshCall = options.path.contains('/auth/refresh');
    final bool isAuthCall = options.path.contains('/auth/login') ||
        options.path.contains('/auth/register');

    if (error.response?.statusCode == 401 &&
        !alreadyRetried &&
        !skipAuth &&
        !isRefreshCall &&
        !isAuthCall) {
      final AuthTokens? tokens = await _refreshTokens();
      if (tokens != null) {
        final RequestOptions retryOptions =
            options.copyWith(headers: <String, dynamic>{
          ...options.headers,
          'Authorization': 'Bearer ${tokens.accessToken}',
        });
        retryOptions.extra = <String, dynamic>{
          ...options.extra,
          '__retried': true,
        };
        try {
          final Response<dynamic> response =
              await dio.fetch<dynamic>(retryOptions);
          _captureGuestToken(response);
          handler.resolve(response);
          return;
        } on DioException catch (retryError) {
          handler.next(retryError);
          return;
        }
      }
      await tokenStorage.clear();
      onSessionExpired?.call();
    }
    handler.next(error);
  }

  Future<AuthTokens?> _refreshTokens() async {
    // Single-flight: concurrent 401s share one refresh request.
    if (_refreshCompleter != null) return _refreshCompleter!.future;
    _refreshCompleter = Completer<AuthTokens?>();
    try {
      final String? refresh = await tokenStorage.refreshToken();
      AuthTokens? result;
      if (refresh != null && refresh.isNotEmpty) {
        try {
          final Response<dynamic> response = await dio.post<dynamic>(
            '/auth/refresh',
            data: <String, dynamic>{'refresh_token': refresh},
            options: Options(extra: <String, dynamic>{
              'skipAuth': true,
              '__retried': true,
            }),
          );
          result = parseTokens(response.data);
          if (result != null) {
            await tokenStorage.saveTokens(
                result.accessToken, result.refreshToken);
          }
        } catch (_) {
          result = null;
        }
      }
      _refreshCompleter!.complete(result);
      return result;
    } finally {
      _refreshCompleter = null;
    }
  }

  static AuthTokens? parseTokens(dynamic body) {
    final dynamic data = unwrapData(body);
    if (data is! Map) return null;
    final Map<String, dynamic> m =
        data.map((dynamic k, dynamic v) => MapEntry('$k', v));
    final String access = (m['access_token'] ?? m['access'] ?? '').toString();
    // Refresh token may be absent on rotation responses; keep the old one.
    final String refresh =
        (m['refresh_token'] ?? m['refresh'] ?? '').toString();
    if (access.isEmpty) return null;
    return AuthTokens(accessToken: access, refreshToken: refresh);
  }

  ApiFailure _toFailure(DioException error) {
    if (error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
      return const ApiFailure(
          code: 'network_error', message: '', statusCode: 0);
    }
    return failureFromBody(error.response?.data, error.response?.statusCode);
  }

  Future<dynamic> _run(Future<Response<dynamic>> Function() call) async {
    try {
      final Response<dynamic> response = await call();
      _captureGuestToken(response);
      return response.data;
    } on DioException catch (e) {
      throw _toFailure(e);
    } catch (e) {
      if (e is ApiFailure) rethrow;
      throw ApiFailure(code: 'server_error', message: e.toString());
    }
  }

  Future<dynamic> get(String path,
          {Map<String, dynamic>? query, CancelToken? cancelToken}) =>
      _run(() => dio.get<dynamic>(path,
          queryParameters: query, cancelToken: cancelToken));

  Future<dynamic> post(String path,
          {dynamic data, Map<String, dynamic>? query}) =>
      _run(() => dio.post<dynamic>(path, data: data, queryParameters: query));

  /// POST carrying an `Idempotency-Key` header (used by checkout so a
  /// double-tap / retry can never create a duplicate order).
  Future<dynamic> postIdempotent(String path,
          {required dynamic data, required String idempotencyKey}) =>
      _run(() => dio.post<dynamic>(
            path,
            data: data,
            options: Options(headers: <String, dynamic>{
              'Idempotency-Key': idempotencyKey,
            }),
          ));

  Future<dynamic> put(String path, {dynamic data}) =>
      _run(() => dio.put<dynamic>(path, data: data));

  Future<dynamic> patch(String path, {dynamic data}) =>
      _run(() => dio.patch<dynamic>(path, data: data));

  Future<dynamic> delete(String path, {dynamic data}) =>
      _run(() => dio.delete<dynamic>(path, data: data));

  /// Upload an image file (multipart/form-data) and return its stored URL.
  Future<String> uploadImage(String filePath, {String kind = 'avatar'}) async {
    final String name = filePath.split(RegExp(r'[/\\]')).last;
    final FormData form = FormData.fromMap(<String, dynamic>{
      'file': await MultipartFile.fromFile(
        filePath,
        filename: name.isEmpty ? 'image.jpg' : name,
      ),
      'kind': kind,
    });
    final dynamic data = await _run(() => dio.post<dynamic>(
          '/uploads/image',
          data: form,
          options: Options(contentType: 'multipart/form-data'),
        ));
    final dynamic body = unwrapData(data);
    final Map<String, dynamic> m = body is Map
        ? body.map((dynamic k, dynamic v) => MapEntry('$k', v))
        : <String, dynamic>{};
    final String url = (m['url'] ?? m['path'] ?? '').toString();
    if (url.isEmpty) {
      throw const ApiFailure(code: 'invalid_response', message: '');
    }
    return url;
  }

  /// Server-Sent Events stream of messaging events (message / typing / read).
  /// Ends gracefully when the connection drops; callers may retry by
  /// re-subscribing and reloading the thread snapshot.
  Stream<Map<String, dynamic>> conversationStream() async* {
    try {
      final Response<ResponseBody> res = await dio.get<ResponseBody>(
        '/conversations/stream',
        options: Options(
          responseType: ResponseType.stream,
          receiveTimeout: const Duration(seconds: 60),
          headers: <String, dynamic>{'Accept': 'text/event-stream'},
        ),
      );
      final ResponseBody? body = res.data;
      if (body == null) return;
      String buffer = '';
      await for (final List<int> chunk in body.stream) {
        buffer += utf8.decode(chunk, allowMalformed: true);
        int idx = buffer.indexOf('\n\n');
        while (idx >= 0) {
          final String block = buffer.substring(0, idx);
          buffer = buffer.substring(idx + 2);
          final List<String> dataLines = <String>[];
          for (final String line in block.split('\n')) {
            final String trimmed = line.trimRight();
            if (trimmed.startsWith('data:')) {
              dataLines.add(trimmed.substring(5).trim());
            }
          }
          if (dataLines.isNotEmpty) {
            try {
              final dynamic parsed = jsonDecode(dataLines.join('\n'));
              if (parsed is Map) {
                yield parsed.map((dynamic k, dynamic v) => MapEntry('$k', v));
              }
            } catch (_) {
              // Ignore keepalive / malformed frames.
            }
          }
          idx = buffer.indexOf('\n\n');
        }
      }
    } catch (_) {
      // Connection closed or network unavailable; snapshot still works.
    }
  }
}
