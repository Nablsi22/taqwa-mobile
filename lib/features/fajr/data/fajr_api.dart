import 'package:dio/dio.dart';
import '../../../core/network/api_client.dart';
import 'fajr_models.dart';

/// Any failure, with a message ready to show.
class FajrError implements Exception {
  const FajrError(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  /// The server predates «فرسان الفجر».
  bool get serverTooOld => statusCode == 404 && message.startsWith('Cannot ');

  @override
  String toString() =>
      serverTooOld ? 'ميزة «فرسان الفجر» تظهر بعد تحديث الخادم' : message;
}

/// «فرسان الفجر» — `/fajr/*`.
class FajrApi {
  FajrApi(this._client);

  final ApiClient _client;

  /// Every حلقة with its students and who attended Fajr on [date]
  /// (absent → today in Damascus).
  Future<FajrBoard> getBoard({String? date}) async {
    final body = await _call(
      () => _client.get('/fajr/board', queryParameters: {'date': ?date}),
    );
    return FajrBoard.fromJson(body);
  }

  /// One student's Fajr days, every course, current course first.
  Future<FajrHistory> getHistory(String studentId) async {
    final body = await _call(
      () => _client.get('/fajr/student/$studentId/history'),
    );
    return FajrHistory.fromJson(body);
  }

  /// Records the student's Fajr — returns his Fajr count in the course.
  Future<int?> attend(String studentId, {String? date}) async {
    final body = await _call(
      () => _client.post('/fajr/attend', data: {
        'studentId': studentId,
        'date': ?date,
      }),
    );
    final data = body['data'];
    if (data is Map && data['courseCount'] is num) {
      return (data['courseCount'] as num).toInt();
    }
    return null;
  }

  /// Undoes a recording mistake.
  Future<void> undo(String studentId, {String? date}) async {
    await _call(
      () => _client.post('/fajr/undo', data: {
        'studentId': studentId,
        'date': ?date,
      }),
    );
  }

  Future<Map<String, dynamic>> _call(Future<Response> Function() send) async {
    try {
      final res = await send();
      final data = res.data;
      if (data is Map) return Map<String, dynamic>.from(data);
      throw const FajrError('استجابة غير متوقعة من الخادم');
    } on DioException catch (e) {
      throw _map(e);
    }
  }

  FajrError _map(DioException e) {
    final status = e.response?.statusCode;
    final data = e.response?.data;
    String? serverMessage;
    if (data is Map) {
      final m = data['message'];
      if (m is String) serverMessage = m;
      if (m is List && m.isNotEmpty) serverMessage = m.first.toString();
    }
    if (serverMessage != null && serverMessage.isNotEmpty) {
      return FajrError(serverMessage, statusCode: status);
    }
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
        return const FajrError('انتهت مهلة الاتصال');
      case DioExceptionType.connectionError:
        return const FajrError('لا يمكن الاتصال بالخادم');
      default:
        return FajrError('حدث خطأ في الخادم', statusCode: status);
    }
  }
}
