import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../../../../core/constants/api_constants.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/storage/secure_storage_service.dart';
import '../models/auth_response_model.dart';
import '../models/user_model.dart';

class AuthRepository {
  final ApiClient _apiClient;
  final SecureStorageService _storage;

  AuthRepository({
    required ApiClient apiClient,
    required SecureStorageService storage,
  })  : _apiClient = apiClient,
        _storage = storage;

  /// Login and store tokens.
  ///
  /// Web: the server answers with the access token only and puts the
  /// refresh token in an HttpOnly cookie, so nothing long-lived is ever
  /// within reach of the page's scripts.
  Future<UserModel> login({
    required String username,
    required String password,
  }) async {
    try {
      final response = await _apiClient.post(
        kIsWeb ? ApiConstants.webLogin : ApiConstants.login,
        data: {
          'username': username,
          'password': password,
        },
      );

      final authResponse = AuthResponseModel.fromJson(response.data);

      await _storage.saveAccessToken(authResponse.accessToken);
      if (!kIsWeb && authResponse.refreshToken != null) {
        await _storage.saveRefreshToken(authResponse.refreshToken!);
      }

      // Fetch user profile
      return await getProfile();
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  /// Get current user profile
  Future<UserModel> getProfile() async {
    try {
      final response = await _apiClient.get(ApiConstants.me);
      return UserModel.fromJson(response.data);
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  /// Check if user has a valid saved session.
  ///
  /// Web: the page starts with no token in memory; the HttpOnly cookie, if
  /// the browser still has one, is exchanged for a fresh access token.
  Future<UserModel?> tryAutoLogin() async {
    if (kIsWeb) {
      try {
        final response = await _apiClient.post(ApiConstants.webRefresh);
        final token = response.data['accessToken'];
        if (token is! String || token.isEmpty) return null;
        await _storage.saveAccessToken(token);
      } catch (_) {
        await _storage.clearTokens();
        return null; // no session, or it expired: show the sign-in screen
      }
    }

    final token = await _storage.getAccessToken();
    if (token == null) return null;

    try {
      return await getProfile();
    } catch (_) {
      await _storage.clearTokens();
      return null;
    }
  }

  /// Logout
  Future<void> logout() async {
    if (kIsWeb) {
      try {
        // Only the server can delete an HttpOnly cookie.
        await _apiClient.post(ApiConstants.webLogout);
      } catch (_) {
        // Offline: the memory token is still dropped below, and the cookie
        // ends by itself (WEB_REFRESH_TTL / WEB_SESSION_MAX on the server).
      }
    }
    await _storage.clearTokens();
  }

  /// Convert DioException to readable error message (Arabic)
  String _handleError(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.sendTimeout:
        return 'انتهت مهلة الاتصال. تحقق من اتصالك بالإنترنت';
      case DioExceptionType.connectionError:
        return 'لا يوجد اتصال بالإنترنت — تحقّق من الشبكة وأعد المحاولة';
      case DioExceptionType.badResponse:
        final statusCode = e.response?.statusCode;
        if (statusCode == 401) {
          return 'اسم المستخدم أو كلمة المرور غير صحيحة';
        } else if (statusCode == 403) {
          return 'ليس لديك صلاحية للوصول';
        } else if (statusCode == 429) {
          // The server says how long to wait (an account locked after
          // repeated wrong passwords, or too many requests at once).
          final data = e.response?.data;
          final message = data is Map ? data['message'] : null;
          if (message is String && message.trim().isNotEmpty) return message;
          return 'محاولات كثيرة. حاول مرة أخرى لاحقاً';
        }
        return 'حدث خطأ في الخادم';
      default:
        return 'حدث خطأ غير متوقع. حاول مرة أخرى';
    }
  }
}
