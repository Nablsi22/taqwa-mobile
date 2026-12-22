import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import '../../../core/network/api_client.dart';
import 'hub_models.dart';

/// Any failure, with a message ready to show.
class HubError implements Exception {
  const HubError(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  /// The server predates «بيت الطالب».
  bool get serverTooOld => statusCode == 404 && message.startsWith('Cannot ');

  /// The server refused for good (no point retrying).
  bool get rejected => statusCode != null && statusCode! >= 400 && statusCode! < 500;

  @override
  String toString() =>
      serverTooOld ? 'هذه الميزة تظهر بعد تحديث الخادم' : message;
}

/// «بيت الطالب» — `/hub/*`.
class HubApi {
  HubApi([ApiClient? client]) : _client = client ?? ApiClient.instance;

  final ApiClient _client;

  /// [days] civil days from [from] (default: today in Damascus), ≤ 62.
  Future<Map<String, dynamic>> calendarRaw({String? from, int days = 45}) =>
      _call(() => _client.get('/hub/calendar', queryParameters: {
            'from': ?from,
            'days': days,
          }));

  Future<CalendarData> calendar({String? from, int days = 45}) async =>
      CalendarData.fromJson(await calendarRaw(from: from, days: days));

  Future<HubHome> home() async =>
      HubHome.fromJson(await _call(() => _client.get('/hub/home')));

  /// «أنا في التطبيق» — returns {onlineCount, unreadSalam}.
  Future<({int onlineCount, int unreadSalam})> heartbeat() async {
    final b = await _call(() => _client.post('/hub/heartbeat'));
    return (
      onlineCount: (b['onlineCount'] as num?)?.toInt() ?? 0,
      unreadSalam: (b['unreadSalam'] as num?)?.toInt() ?? 0,
    );
  }

  /// Left the app. Never throws.
  Future<void> leave() async {
    try {
      await _client.post('/hub/leave');
    } catch (_) {}
  }

  Future<HubPeople> people() async =>
      HubPeople.fromJson(await _call(() => _client.get('/hub/people')));

  /// Returns the server's confirmation sentence.
  Future<String> sendSalam(String toStudentId, String code) async {
    final b = await _call(() => _client.post('/hub/salam', data: {
          'toStudentId': toStudentId,
          'code': code,
        }));
    return (b['message'] ?? 'وصلت رسالتك').toString();
  }

  Future<SalamInbox> inbox() async =>
      SalamInbox.fromJson(await _call(() => _client.get('/hub/salam')));

  Future<void> markSalamRead() async {
    await _call(() => _client.post('/hub/salam/read'));
  }

  Future<HubChallenge?> setChallenge(bool done) async => HubChallenge.fromJson(
        await _call(() => _client.post('/hub/challenge', data: {'done': done})),
      );

  Future<HubDhikr?> dhikr() async =>
      HubDhikr.fromJson(await _call(() => _client.get('/hub/dhikr')));

  Future<HubDhikr?> addDhikr(int count) async => HubDhikr.fromJson(
        await _call(() => _client.post('/hub/dhikr', data: {'count': count})),
      );

  Future<HubQuizBoard?> quiz() async =>
      HubQuizBoard.fromJson(await _call(() => _client.get('/hub/quiz')));

  Future<HubQuizBoard?> saveQuiz({
    required int score,
    required int total,
    required int durationMs,
  }) async =>
      HubQuizBoard.fromJson(await _call(() => _client.post('/hub/quiz', data: {
            'score': score,
            'total': total,
            'durationMs': durationMs,
          })));

  Future<HubFajrToday?> fajrToday() async =>
      HubFajrToday.fromJson(await _call(() => _client.get('/hub/fajr-today')));

  // ── «المناسبات» ──

  /// Pictures already fetched, by `id@version`.
  static final Map<String, Uint8List> _images = {};

  /// An occasion's picture; cached for as long as the app runs.
  Future<Uint8List> occasionImage(String id, int version) async {
    final key = '$id@$version';
    final hit = _images[key];
    if (hit != null) return hit;
    final b = await _call(() => _client.get('/hub/occasions/$id/image'));
    final bytes = base64Decode((b['data'] ?? '').toString());
    _images[key] = bytes;
    return bytes;
  }

  /// Admin: `{occasions, today, hijri, activeId}`.
  Future<Map<String, dynamic>> occasions() =>
      _call(() => _client.get('/hub/occasions'));

  Future<Map<String, dynamic>> saveOccasions(List<Map<String, dynamic>> list) =>
      _call(() => _client.put('/hub/occasions', data: {'occasions': list}));

  Future<Map<String, dynamic>> setOccasionImage(String id, Uint8List bytes) =>
      _call(() => _client.put('/hub/occasions/$id/image',
          data: {'data': base64Encode(bytes)}));

  Future<Map<String, dynamic>> clearOccasionImage(String id) =>
      _call(() => _client.delete('/hub/occasions/$id/image'));

  // ── «صور الفجر» ──

  /// Recently shown pictures, newest kept; a few dozen at most in memory.
  static final Map<String, Uint8List> _photoCache = {};
  static final Map<String, Future<Uint8List>> _photoLoading = {};
  static const int _photoCacheSize = 24;

  Future<List<HubPhoto>> photos() async =>
      HubPhoto.listOf(await _callAny(() => _client.get('/hub/photos')));

  /// A picture's bytes: from memory, from a request already under way, or
  /// fetched once (the browser may also keep it: the server marks it
  /// immutable under its version).
  Future<Uint8List> photoBytes(String id, int version) {
    final key = '$id@$version';
    final hit = _photoCache.remove(key);
    if (hit != null) {
      _photoCache[key] = hit; // most recently used last
      return Future.value(hit);
    }
    return _photoLoading[key] ??= () async {
      try {
        final res = await _client.dio.get<List<int>>(
          '/hub/photos/$id/image',
          queryParameters: {'v': version},
          options: Options(responseType: ResponseType.bytes),
        );
        final bytes = Uint8List.fromList(res.data ?? const []);
        _photoCache[key] = bytes;
        while (_photoCache.length > _photoCacheSize) {
          _photoCache.remove(_photoCache.keys.first);
        }
        return bytes;
      } on DioException catch (e) {
        throw _map(e);
      } finally {
        _photoLoading.remove(key);
      }
    }();
  }

  /// Admin: every picture kept.
  Future<List<HubPhotoAdmin>> managePhotos() async =>
      HubPhotoAdmin.listOf(await _callAny(() => _client.get('/hub/photos/manage')));

  Future<List<HubPhotoAdmin>> addPhoto(Uint8List bytes, {String? caption, int? days}) async =>
      HubPhotoAdmin.listOf(await _callAny(() => _client.post('/hub/photos', data: {
            'data': base64Encode(bytes),
            if (caption != null && caption.trim().isNotEmpty) 'caption': caption.trim(),
            'days': ?days,
          })));

  Future<List<HubPhotoAdmin>> updatePhoto(String id,
          {String? caption, bool? enabled, int? days}) async =>
      HubPhotoAdmin.listOf(await _callAny(() => _client.patch('/hub/photos/$id', data: {
            'caption': ?caption,
            'enabled': ?enabled,
            'days': ?days,
          })));

  Future<List<HubPhotoAdmin>> deletePhoto(String id) async =>
      HubPhotoAdmin.listOf(await _callAny(() => _client.delete('/hub/photos/$id')));

  // ── Admin ──

  Future<Map<String, dynamic>> settings() =>
      _call(() => _client.get('/hub/settings'));

  Future<Map<String, dynamic>> saveSettings(Map<String, dynamic> settings) =>
      _call(() => _client.put('/hub/settings', data: {'settings': settings}));

  /// For answers that are a list.
  Future<dynamic> _callAny(Future<Response> Function() send) async {
    try {
      return (await send()).data;
    } on DioException catch (e) {
      throw _map(e);
    }
  }

  Future<Map<String, dynamic>> _call(Future<Response> Function() send) async {
    try {
      final res = await send();
      final data = res.data;
      if (data is Map) return Map<String, dynamic>.from(data);
      throw const HubError('استجابة غير متوقعة من الخادم');
    } on DioException catch (e) {
      throw _map(e);
    }
  }

  HubError _map(DioException e) {
    final status = e.response?.statusCode;
    final data = e.response?.data;
    String? serverMessage;
    if (data is Map) {
      final m = data['message'];
      if (m is String) serverMessage = m;
      if (m is List && m.isNotEmpty) serverMessage = m.first.toString();
    }
    if (serverMessage != null && serverMessage.isNotEmpty) {
      return HubError(serverMessage, statusCode: status);
    }
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
        return const HubError('انتهت مهلة الاتصال');
      case DioExceptionType.connectionError:
        return const HubError('لا يمكن الاتصال بالخادم');
      default:
        return HubError('حدث خطأ في الخادم', statusCode: status);
    }
  }
}
