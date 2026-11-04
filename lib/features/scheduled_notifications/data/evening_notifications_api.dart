import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';

/// The server predates the evening notifications (404 "Cannot GET").
class EveningNotificationsUnavailable implements Exception {
  const EveningNotificationsUnavailable();

  @override
  String toString() => 'الإشعارات المسائية تظهر بعد تحديث الخادم';
}

/// Any other failure, with a message ready to show.
class EveningNotificationsError implements Exception {
  const EveningNotificationsError(this.message);

  final String message;

  @override
  String toString() => message;
}

/// One notification as the server would send it (or did).
class EveningItem {
  const EveningItem({
    required this.recipient,
    required this.role,
    required this.title,
    required this.body,
    this.hasDevice = true,
    this.sent,
    this.error,
  });

  final String recipient;

  /// INSTRUCTOR · SUBSTITUTE · SUPERVISOR (preview) or the account role (log).
  final String role;
  final String title;
  final String body;
  final bool hasDevice;

  /// Log only: whether Firebase accepted it.
  final bool? sent;
  final String? error;

  factory EveningItem.fromJson(Map<String, dynamic> j) => EveningItem(
        recipient: (j['recipient'] ?? '').toString(),
        role: (j['role'] ?? '').toString(),
        title: (j['title'] ?? '').toString(),
        body: (j['body'] ?? '').toString(),
        hasDevice: j['hasDevice'] != false,
        sent: j['sent'] is bool ? j['sent'] as bool : null,
        error: j['error']?.toString(),
      );
}

class EveningSection {
  const EveningSection({this.skipped, this.items = const []});

  /// Why nothing goes out, when that is the case.
  final String? skipped;
  final List<EveningItem> items;

  factory EveningSection.fromJson(Object? raw) {
    if (raw is! Map) return const EveningSection();
    final items = raw['items'];
    return EveningSection(
      skipped: raw['skipped']?.toString(),
      items: items is List
          ? items
              .whereType<Map>()
              .map((e) => EveningItem.fromJson(Map<String, dynamic>.from(e)))
              .toList(growable: false)
          : const [],
    );
  }
}

class EveningPreview {
  const EveningPreview({
    required this.date,
    required this.label,
    required this.reminders,
    required this.absenceAlerts,
    required this.directorSummary,
  });

  final String date;
  final String label;
  final EveningSection reminders;
  final EveningSection absenceAlerts;
  final EveningSection directorSummary;
}

/// `/scheduled-notifications/*` — ADMIN only.
class EveningNotificationsApi {
  EveningNotificationsApi(this._client);

  final ApiClient _client;

  /// What would go out for [date] (default today). Sends nothing.
  Future<EveningPreview> preview({String? date}) async {
    final body = await _call(() => _client.get(
          '/scheduled-notifications/preview',
          queryParameters: {'date': ?date},
        ));
    return EveningPreview(
      date: (body['date'] ?? '').toString(),
      label: (body['label'] ?? '').toString(),
      reminders: EveningSection.fromJson(body['reminders']),
      absenceAlerts: EveningSection.fromJson(body['absenceAlerts']),
      directorSummary: EveningSection.fromJson(body['directorSummary']),
    );
  }

  /// What was sent on [date].
  Future<List<EveningItem>> log(String date) async {
    final body = await _call(() => _client.get(
          '/scheduled-notifications/log',
          queryParameters: {'date': date},
        ));
    final data = body['data'];
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((e) => EveningItem.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  /// The last session's summary, sent to this admin's own phone.
  Future<({bool sent, String title})> sendTest() async {
    final body = await _call(() => _client.post('/scheduled-notifications/test'));
    return (sent: body['sent'] == true, title: (body['title'] ?? '').toString());
  }

  Future<Map<String, dynamic>> _call(Future<Response> Function() send) async {
    try {
      final res = await send();
      final data = res.data;
      if (data is Map) return Map<String, dynamic>.from(data);
      throw const EveningNotificationsError('استجابة غير متوقعة من الخادم');
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      final data = e.response?.data;
      String? message;
      if (data is Map) {
        final m = data['message'];
        if (m is String) message = m;
        if (m is List && m.isNotEmpty) message = m.first.toString();
      }
      if (status == 404 && (message == null || message.startsWith('Cannot '))) {
        throw const EveningNotificationsUnavailable();
      }
      throw EveningNotificationsError(message ?? 'تعذّر الاتصال بالخادم');
    }
  }
}
