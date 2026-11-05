import 'package:flutter/foundation.dart' show kIsWeb;

class ApiConstants {
  ApiConstants._();

  /// The phone apps talk to the production server.
  static const String _productionBaseUrl =
      'https://taqwa-backend-production.up.railway.app/api/v1';

  /// Optional override for development, e.g.
  ///   flutter run --dart-define=API_BASE_URL=http://192.168.1.10:3000/api/v1
  static const String _overrideBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// The web app is served by the API server itself, so it always calls its
  /// own origin: no CORS, and the sign-in cookie stays first-party.
  static String get baseUrl {
    if (_overrideBaseUrl.isNotEmpty) return _overrideBaseUrl;
    if (kIsWeb) return '${Uri.base.origin}/api/v1';
    return _productionBaseUrl;
  }

  static const String login = '/auth/login';
  static const String refresh = '/auth/refresh';
  static const String me = '/auth/me';

  // Web app only: the refresh token travels in an HttpOnly cookie.
  static const String webLogin = '/auth/web/login';
  static const String webRefresh = '/auth/web/refresh';
  static const String webLogout = '/auth/web/logout';

  /// Sent by the web app on every request; the cookie endpoints refuse any
  /// request without it (cross-site request forgery protection).
  static const String webClientHeader = 'X-Taqwa-Client';
  static const String webClientValue = 'web';

  /// Mushaf page images for the web app, served by our own server.
  static String quranPageUrl(int page) =>
      '$baseUrl/quran-pages/${page.toString().padLeft(3, '0')}.png';

  // Student endpoints
  static const String students = '/students';

  // Instructor endpoints
  static const String instructors = '/instructors';

  // Attendance endpoints
  static const String attendanceMark = '/attendance/mark';
  static const String attendanceSheet = '/attendance/sheet';
  static const String attendanceStats = '/attendance/stats';
  static const String attendanceUnmark = '/attendance/unmark';
  static String attendanceStudent(String id) => '/attendance/student/$id';

  // Timeouts
  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 15);
}
