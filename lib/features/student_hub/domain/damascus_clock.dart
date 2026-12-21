import '../data/hub_models.dart';

/// Syria's civil time (UTC+3 all year since October 2022), read from the
/// phone's UTC clock — a phone set to the wrong time zone still shows the
/// mosque's times. The offset comes from the server with the calendar.
class DamascusClock {
  DamascusClock._();

  static int offsetMinutes = 180;

  /// Now, as a UTC DateTime whose fields read as Damascus wall-clock time.
  static DateTime now() =>
      DateTime.now().toUtc().add(Duration(minutes: offsetMinutes));

  /// 'YYYY-MM-DD' in Damascus.
  static String today() => iso(now());

  static String iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

  /// 'YYYY-MM-DD' → midnight of that day (UTC fields).
  static DateTime parseIso(String iso) => DateTime.utc(
        int.parse(iso.substring(0, 4)),
        int.parse(iso.substring(5, 7)),
        int.parse(iso.substring(8, 10)),
      );

  static String _two(int n) => n.toString().padLeft(2, '0');
}

/// Levantine month names, as Syrians say them…
const List<String> gregorianMonthsSy = [
  'كانون الثاني',
  'شباط',
  'آذار',
  'نيسان',
  'أيار',
  'حزيران',
  'تموز',
  'آب',
  'أيلول',
  'تشرين الأول',
  'تشرين الثاني',
  'كانون الأول',
];

/// …and as the rest of the app writes them.
const List<String> gregorianMonthsAr = [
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

/// Monday = 1 … Sunday = 7, as DateTime.weekday.
const List<String> weekdaysAr = [
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
  'الأحد',
];

String gregorianLabel(DateTime d) =>
    '${weekdaysAr[d.weekday - 1]} ${d.day} ${gregorianMonthsSy[d.month - 1]} ${d.year}';

/// '15:58' → '3:58 م'.
String time12(String hhmm) {
  if (hhmm.length < 5) return hhmm;
  final h = int.tryParse(hhmm.substring(0, 2));
  final m = hhmm.substring(3, 5);
  if (h == null) return hhmm;
  final suffix = h < 12 ? 'ص' : 'م';
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:$m $suffix';
}

/// '01:23:45' (or '23:45' under an hour).
String countdownLabel(Duration d) {
  final s = d.isNegative ? 0 : d.inSeconds;
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sec = s % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '${two(h)}:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
}

/// The part of the day the sky is in — between which two prayers.
enum SkyPeriod { night, dawn, morning, noon, afternoon, dusk }

class PrayerMoment {
  const PrayerMoment(this.key, this.at);

  /// One of [prayerKeys].
  final String key;

  /// Damascus wall-clock time (UTC fields).
  final DateTime at;

  String get name => prayerNamesAr[key] ?? key;
}

class PrayerState {
  const PrayerState({
    required this.period,
    required this.previous,
    required this.next,
    required this.previousPrayer,
    required this.nextPrayer,
  });

  static const unknown = PrayerState(
    period: SkyPeriod.morning,
    previous: null,
    next: null,
    previousPrayer: null,
    nextPrayer: null,
  );

  final SkyPeriod period;

  /// Including sunrise — moves the sky.
  final PrayerMoment? previous;
  final PrayerMoment? next;

  /// The five prayers only — what the student is shown.
  final PrayerMoment? previousPrayer;
  final PrayerMoment? nextPrayer;

  bool get known => nextPrayer != null;

  Duration remaining(DateTime now) =>
      nextPrayer == null ? Duration.zero : nextPrayer!.at.difference(now);

  static double _between(PrayerMoment? a, PrayerMoment? b, DateTime now) {
    if (a == null || b == null) return 0;
    final total = b.at.difference(a.at).inSeconds;
    if (total <= 0) return 0;
    return (now.difference(a.at).inSeconds / total).clamp(0.0, 1.0).toDouble();
  }

  /// How far from the last prayer to the next one (0 → 1).
  double progress(DateTime now) => _between(previousPrayer, nextPrayer, now);

  /// How far through the current part of the sky's day (moves the sun).
  double skyProgress(DateTime now) => _between(previous, next, now);

  /// Where we are in the day, from the calendar and Damascus time.
  static PrayerState at(DateTime now, CalendarData? data) {
    if (data == null) return unknown;
    final base = DamascusClock.parseIso(DamascusClock.iso(now));
    final today = data.dayOf(DamascusClock.iso(base));
    if (today == null) return unknown;
    final tomorrow = data.dayOf(DamascusClock.iso(base.add(const Duration(days: 1))));
    final yesterday =
        data.dayOf(DamascusClock.iso(base.subtract(const Duration(days: 1))));

    PrayerMoment? next;
    PrayerMoment? previous;
    PrayerMoment? nextPrayer;
    PrayerMoment? previousPrayer;
    for (final k in prayerKeys) {
      final m = today.minutesOf(k);
      if (m == null) continue;
      final moment = PrayerMoment(k, base.add(Duration(minutes: m)));
      if (moment.at.isAfter(now)) {
        next ??= moment;
        if (k != 'sunrise') nextPrayer ??= moment;
      } else {
        previous = moment;
        if (k != 'sunrise') previousPrayer = moment;
      }
    }
    if (nextPrayer == null) {
      final f = tomorrow?.minutesOf('fajr') ?? today.minutesOf('fajr');
      if (f != null) {
        nextPrayer = PrayerMoment('fajr', base.add(Duration(days: 1, minutes: f)));
        next ??= nextPrayer;
      }
    }
    if (previousPrayer == null) {
      final i = yesterday?.minutesOf('isha') ?? today.minutesOf('isha');
      if (i != null) {
        previousPrayer = PrayerMoment(
          'isha',
          base.subtract(const Duration(days: 1)).add(Duration(minutes: i)),
        );
        previous ??= previousPrayer;
      }
    }

    final period = switch (previous?.key) {
      'fajr' => SkyPeriod.dawn,
      'sunrise' => SkyPeriod.morning,
      'dhuhr' => SkyPeriod.noon,
      'asr' => SkyPeriod.afternoon,
      'maghrib' => SkyPeriod.dusk,
      _ => SkyPeriod.night,
    };
    return PrayerState(
      period: period,
      previous: previous,
      next: next,
      previousPrayer: previousPrayer,
      nextPrayer: nextPrayer,
    );
  }
}
