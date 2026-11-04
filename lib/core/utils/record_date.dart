/// «تاريخ التسجيل» — the calendar day a points award or a Nawawi hadith is
/// filed under, chosen the same way a recitation's date is.
///
/// Pure Dart (no Flutter imports) so the data layer can use it too.
class RecordDate {
  RecordDate._();

  /// Today at midnight, device local time (the mosque's calendar).
  static DateTime today() => dateOnly(DateTime.now());

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static bool isToday(DateTime d) => dateOnly(d) == today();

  /// 'YYYY-MM-DD' — the shape every date-carrying endpoint expects.
  static String toApi(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// The `date` field to send, or null for today.
  ///
  /// Today is never sent: the server's default (now) is identical, and a
  /// same-day entry keeps working even against a backend that predates the
  /// `date` field.
  static String? apiValueOrNull(DateTime? d) =>
      d == null || isToday(d) ? null : toApi(d);

  static const List<String> _weekdays = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  static const List<String> _months = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  /// e.g. «السبت 24 أكتوبر 2026».
  static String formatArabic(DateTime d) =>
      '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]} ${d.year}';

  /// e.g. «24 أكتوبر».
  static String formatShort(DateTime d) => '${d.day} ${_months[d.month - 1]}';
}
