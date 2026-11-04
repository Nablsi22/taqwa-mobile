import 'package:dio/dio.dart';

/// A user-facing Arabic message for any error thrown by an API call.
///
/// The backend (NestJS) answers every refusal with `{ "message": ... }`,
/// where `message` is a string — or, for validation errors, a list of
/// strings. That text is already written for the user, so it is shown as it
/// is. Only when there is none does this fall back to a generic sentence
/// chosen by the kind of failure, so a raw `DioException [bad response] …`
/// never reaches the screen.
///
/// Refs:
///   https://docs.nestjs.com/exception-filters#built-in-http-exceptions
///   https://pub.dev/documentation/dio/latest/dio/DioExceptionType.html
String apiErrorMessage(
  Object error, {
  String fallback = 'حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.',
}) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map) {
      final message = data['message'];
      if (message is List && message.isNotEmpty) return message.join('\n');
      if (message is String && message.trim().isNotEmpty) return message;
    }

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'انتهت مهلة الاتصال بالخادم. يرجى المحاولة مرة أخرى.';
      case DioExceptionType.connectionError:
        return 'تعذّر الاتصال بالخادم. يرجى التحقق من الاتصال بالإنترنت.';
      default:
        break;
    }

    final status = error.response?.statusCode;
    if (status == 401) return 'انتهت الجلسة. يرجى تسجيل الدخول من جديد.';
    if (status == 403) return 'ليست لديك صلاحية لتنفيذ هذا الإجراء.';
    if (status == 404) return 'العنصر المطلوب غير موجود.';
    if (status != null && status >= 500) {
      return 'حدث خطأ في الخادم. يرجى المحاولة لاحقاً.';
    }
    return fallback;
  }

  // Several API wrappers already throw the extracted message as a String.
  if (error is String && error.trim().isNotEmpty) return error;
  return fallback;
}
