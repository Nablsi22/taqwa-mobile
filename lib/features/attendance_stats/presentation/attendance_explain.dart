import 'attendance_ui.dart';

// ═══════════════════════════════════════════════════════════════════════════
// The attendance rules in plain words, worked out for the course on screen.
//
// The admin and the course director read the same numbers («الثابتون»,
// «النشِطون»), so both explain them from here, from the same rule values
// the server sends (`rules.windowDays`, `rules.regularMaxMissed`) and the
// course's own meeting days — a new course schedule changes the sentences
// by itself.
// ═══════════════════════════════════════════════════════════════════════════

/// ISO weekdays → «السبت» · «السبت والخميس» · «السبت والاثنين والأربعاء».
String weekdaysListAr(List<int> isoDays) {
  final names = [
    for (final d in isoDays)
      if (d >= 1 && d <= 7) kWeekdaysAr[d - 1],
  ];
  if (names.isEmpty) return '';
  if (names.length == 1) return names.first;
  return '${names.sublist(0, names.length - 1).join('، ')} و${names.last}';
}

/// «آخر 4 أسابيع» · «آخر أسبوعين» · «آخر أسبوع».
String lastWeeksAr(int weeks) {
  if (weeks <= 1) return 'آخر أسبوع';
  if (weeks == 2) return 'آخر أسبوعين';
  if (weeks <= 10) return 'آخر $weeks أسابيع';
  return 'آخر $weeks أسبوعاً';
}

/// What «نشِط» means, and how many absences it allows in this course.
List<String> activeRulePoints({
  required int windowWeeks,
  required List<int> requiredDays,
  List<int> optionalDays = const [],
}) {
  final window = lastWeeksAr(windowWeeks);
  final points = <String>[
    'النشِط: طالب حضر جلسة واحدة على الأقل خلال $window.',
  ];
  final perWindow = requiredDays.length * windowWeeks;
  if (perWindow > 0) {
    points.add(
      'أيام الدوام الإلزامية في هذه الدورة: ${weekdaysListAr(requiredDays)}، '
      'أي ${sessionsAr(perWindow)} في $window.',
    );
    if (perWindow > 1) {
      points.add(
        'فيبقى الطالب نشِطاً حتى لو غاب ${timesAr(perWindow - 1)} منها، '
        'ما دام حضر مرة واحدة على الأقل.',
      );
    }
    points.add('فإن غاب عنها كلها صار «منقطعاً» وخرج من عدد النشِطين.');
  }
  if (optionalDays.isNotEmpty) {
    points.add(
      'حضوره يوم ${weekdaysListAr(optionalDays)} (اليوم الاختياري) يُحسب له حضوراً أيضاً، '
      'ولا يُحسب عليه غيابه.',
    );
  }
  points.add('المتأخر يُحسب حاضراً، والغياب بعذر لا يُحسب عليه.');
  points.add('يُقاس الطالب على الجلسات التي سجّلتها حلقته فقط ومن يوم انضمامه؛ فالجلسة التي لم تسجّلها حلقته لا تُحسب عليه.');
  return points;
}

/// What «ثابت» means.
List<String> regularRulePoints({required int windowWeeks, required int maxMissed}) {
  return [
    'الثابت: طالب لم يغب عن الجلسات الإلزامية أكثر من ${timesAr(maxMissed)} خلال ${lastWeeksAr(windowWeeks)}.',
    'المتأخر يُحسب حاضراً، والغياب بعذر لا يُحسب عليه.',
    'كل ثابت نشِط، وليس كل نشِط ثابتاً: من غاب أكثر من ذلك وما زال يحضر يُسمّى «متذبذباً».',
  ];
}
