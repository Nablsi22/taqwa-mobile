import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../network/storage_service.dart';
import '../web/web_bridge.dart';

/// Where the app keeps its sign-in tokens and small settings.
///
/// Phones: everything in the OS keystore (flutter_secure_storage).
///
/// Web: nothing a script could steal is ever persisted.
///   • access token → this page's memory only (gone on reload);
///   • refresh token → never seen by the app: the server keeps it in an
///     HttpOnly cookie (see ApiConstants.webRefresh);
///   • settings such as "the guided tour was seen" → localStorage, because
///     they are not secrets and should survive a reload.
class SecureStorageService {
  static final SecureStorageService _instance = SecureStorageService._();
  factory SecureStorageService() => _instance;
  SecureStorageService._();

  /// In-memory store, used for the web access token only.
  final StorageService _webMemory = StorageService();

  static const _nativeStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static const _accessTokenKey = 'access_token';
  static const _refreshTokenKey = 'refresh_token';

  Future<void> saveAccessToken(String token) async {
    if (kIsWeb) {
      await _webMemory.write(key: _accessTokenKey, value: token);
    } else {
      await _nativeStorage.write(key: _accessTokenKey, value: token);
    }
  }

  Future<String?> getAccessToken() async {
    if (kIsWeb) return _webMemory.read(key: _accessTokenKey);
    return _nativeStorage.read(key: _accessTokenKey);
  }

  /// No-op on the web: the browser holds the refresh token as an HttpOnly
  /// cookie the app cannot read or write.
  Future<void> saveRefreshToken(String token) async {
    if (kIsWeb) return;
    await _nativeStorage.write(key: _refreshTokenKey, value: token);
  }

  /// Always null on the web (see [saveRefreshToken]).
  Future<String?> getRefreshToken() async {
    if (kIsWeb) return null;
    return _nativeStorage.read(key: _refreshTokenKey);
  }

  Future<void> clearTokens() async {
    if (kIsWeb) {
      await _webMemory.delete(key: _accessTokenKey);
      return;
    }
    await _nativeStorage.delete(key: _accessTokenKey);
    await _nativeStorage.delete(key: _refreshTokenKey);
  }

  // ── Small per-device settings (e.g. "the guided tour was seen"). They are
  //    not cleared on sign-out, so a tour is shown once per phone. A read
  //    that fails returns null, so a broken keystore never blocks a screen. ──

  Future<String?> readSetting(String key) async {
    try {
      if (kIsWeb) return WebBridge.readLocal(key);
      return await _nativeStorage.read(key: key);
    } catch (_) {
      return null;
    }
  }

  Future<void> writeSetting(String key, String value) async {
    try {
      if (kIsWeb) {
        WebBridge.writeLocal(key, value);
        return;
      }
      await _nativeStorage.write(key: key, value: value);
    } catch (_) {}
  }

  Future<void> deleteSetting(String key) async {
    try {
      if (kIsWeb) {
        WebBridge.deleteLocal(key);
        return;
      }
      await _nativeStorage.delete(key: key);
    } catch (_) {}
  }
}
