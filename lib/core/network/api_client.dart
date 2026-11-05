import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../constants/api_constants.dart';
import '../storage/secure_storage_service.dart';

class ApiClient {
  static ApiClient? _instance;
  late final Dio _dio;
  final SecureStorageService _storage = SecureStorageService();

  ApiClient._() {
    _dio = Dio(
      BaseOptions(
        baseUrl: ApiConstants.baseUrl,
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 30),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          // The web app's cookie endpoints require it (CSRF protection);
          // same-origin, so it costs no CORS preflight.
          if (kIsWeb) ApiConstants.webClientHeader: ApiConstants.webClientValue,
        },
      ),
    );

    _dio.interceptors.add(_AuthInterceptor(_dio, _storage));
  }

  static ApiClient get instance {
    _instance ??= ApiClient._();
    return _instance!;
  }

  // ── HTTP Methods ──────────────────────────────────────
  Future<Response> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) {
    return _dio.get(path, queryParameters: queryParameters);
  }

  Future<Response> post(
    String path, {
    dynamic data,
  }) {
    return _dio.post(path, data: data);
  }

  Future<Response> put(
    String path, {
    dynamic data,
  }) {
    return _dio.put(path, data: data);
  }

  Future<Response> delete(String path) {
    return _dio.delete(path);
  }

  Future<Response> patch(String path, {dynamic data}) {
    return _dio.patch(path, data: data);
  }

  Dio get dio => _dio;
}

// ── Auth Interceptor (auto-attach token + auto-refresh) ─────
class _AuthInterceptor extends Interceptor {
  final Dio _dio;
  final SecureStorageService _storage;

  _AuthInterceptor(this._dio, this._storage);

  /// One refresh at a time: when several requests hit 401 together (a
  /// screen loading five lists after the token expired), they all wait for
  /// the same refresh instead of each spending — and on the web rotating —
  /// the refresh token.
  Future<String?>? _refreshing;

  static bool _isAuthPath(String path) =>
      path.contains('/auth/login') ||
      path.contains('/auth/refresh') ||
      path.contains('/auth/web/');

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!_isAuthPath(options.path)) {
      final token = await _storage.getAccessToken();
      if (token != null) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }

    handler.next(options);
  }

  /// Marks a request already replayed once with a fresh token.
  static const _retriedKey = 'taqwa_retried_after_refresh';

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final path = err.requestOptions.path;
    // A refused sign-in or refresh is final: refreshing again would loop.
    final alreadyRetried = err.requestOptions.extra[_retriedKey] == true;
    if (err.response?.statusCode == 401 && !_isAuthPath(path) && !alreadyRetried) {
      try {
        final newAccessToken =
            await (_refreshing ??= _refresh().whenComplete(() => _refreshing = null));
        if (newAccessToken == null) {
          return handler.next(err);
        }

        final retryOptions = err.requestOptions;
        retryOptions.headers['Authorization'] = 'Bearer $newAccessToken';
        retryOptions.extra[_retriedKey] = true;

        final retryResponse = await _dio.fetch(retryOptions);
        return handler.resolve(retryResponse);
      } catch (_) {
        await _storage.clearTokens();
        return handler.next(err);
      }
    }

    handler.next(err);
  }

  /// A new access token, or null when there is no session to refresh.
  /// Throws when the server refuses the session.
  Future<String?> _refresh() async {
    if (kIsWeb) {
      // The browser sends the HttpOnly refresh cookie by itself.
      final response = await _dio.post(ApiConstants.webRefresh);
      final token = response.data['accessToken'] as String?;
      if (token == null || token.isEmpty) return null;
      await _storage.saveAccessToken(token);
      return token;
    }

    final refreshToken = await _storage.getRefreshToken();
    if (refreshToken == null) return null;

    final response = await _dio.post(
      ApiConstants.refresh,
      data: {'refreshToken': refreshToken},
    );

    final newAccessToken = response.data['accessToken'] as String?;
    final newRefreshToken = response.data['refreshToken'] as String?;
    if (newAccessToken == null || newAccessToken.isEmpty) return null;

    await _storage.saveAccessToken(newAccessToken);
    if (newRefreshToken != null) {
      await _storage.saveRefreshToken(newRefreshToken);
    }
    return newAccessToken;
  }
}
