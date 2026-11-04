import '../../../core/utils/meeting_days.dart';
import '../../attendance_stats/data/attendance_stats_models.dart';

// ═══════════════════════════════════════════════════════════════════════════
// Read models for the director's numbers:
//
//   GET /supervisor/overview   the course in figures — its students, its last
//                              required session, and the rules behind both
//   GET /supervisor/sessions   every recorded day of the course, newest
//                              first, with the whole mosque's counts
//
// Coerced defensively, like the rest of the director's models: a field the
// server does not send yields a neutral value instead of throwing.
// ═══════════════════════════════════════════════════════════════════════════

int _int(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? 0;
  return 0;
}

String? _str(dynamic v) {
  final s = v?.toString().trim();
  return s == null || s.isEmpty ? null : s;
}

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : const <String, dynamic>{};

List<Map<String, dynamic>> _maps(dynamic v) => v is List
    ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
    : const <Map<String, dynamic>>[];

/// The attendance rules the server applied, so every sentence that explains
/// a number quotes the same values the number was computed with.
class AttendanceRules {
  const AttendanceRules({
    this.windowDays = 28,
    this.regularMaxMissed = 1,
    this.alertConsecutiveAbsences = 2,
  });

  /// «ثابت» / «نشِط» / «منقطع» are judged over this many days.
  final int windowDays;

  /// A «ثابت» student missed at most this many required sessions.
  final int regularMaxMissed;

  /// «يحتاج إلى اتصال» after this many unexcused absences in a row.
  final int alertConsecutiveAbsences;

  int get windowWeeks => (windowDays / 7).round();

  factory AttendanceRules.fromJson(dynamic raw) {
    final j = _map(raw);
    if (j.isEmpty) return const AttendanceRules();
    final window = _int(j['windowDays']);
    final alert = _int(j['alertConsecutiveAbsences']);
    return AttendanceRules(
      windowDays: window > 0 ? window : 28,
      regularMaxMissed: j.containsKey('regularMaxMissed') ? _int(j['regularMaxMissed']) : 1,
      alertConsecutiveAbsences: alert > 0 ? alert : 2,
    );
  }
}

/// The course's students, by how they attend (holding pool excluded).
class StudentTotals {
  const StudentTotals({
    this.total = 0,
    this.active = 0,
    this.regular = 0,
    this.irregular = 0,
    this.inactive = 0,
    this.noData = 0,
    this.frozen = 0,
    this.needsCall = 0,
  });

  final int total;

  /// ثابت + متذبذب: attended at least once in the window.
  final int active;
  final int regular;
  final int irregular;

  /// منقطع: attended nothing in the window.
  final int inactive;

  /// Their حلقة recorded no session in the window: nothing can be said.
  final int noData;

  /// Students parked in «عزل», outside every figure above.
  final int frozen;
  final int needsCall;

  factory StudentTotals.fromJson(dynamic raw) {
    final j = _map(raw);
    return StudentTotals(
      total: _int(j['total']),
      active: _int(j['active']),
      regular: _int(j['regular']),
      irregular: _int(j['irregular']),
      inactive: _int(j['inactive']),
      noData: _int(j['noData']),
      frozen: _int(j['frozen']),
      needsCall: _int(j['needsCall']),
    );
  }
}

/// The last required session that has records, across every حلقة.
class LastSessionTotals {
  const LastSessionTotals({
    this.date,
    this.halaqas = 0,
    this.halaqasNotRecorded = const [],
    this.expected = 0,
    this.present = 0,
    this.lateCount = 0,
    this.absent = 0,
    this.excused = 0,
    this.unmarked = 0,
  });

  /// YYYY-MM-DD; null while the course has no recorded required session.
  final String? date;
  final int halaqas;

  /// Names of the أساتذة whose حلقة recorded nothing that day.
  final List<String> halaqasNotRecorded;

  /// Students expected that day.
  final int expected;
  final int present;
  final int lateCount;

  /// Unexcused.
  final int absent;
  final int excused;

  /// Expected that day, nothing recorded for them.
  final int unmarked;

  /// Present or late — late counts as attended.
  int get came => present + lateCount;

  factory LastSessionTotals.fromJson(dynamic raw) {
    final j = _map(raw);
    final names = j['halaqasNotRecorded'];
    return LastSessionTotals(
      date: _str(j['date']),
      halaqas: _int(j['halaqas']),
      halaqasNotRecorded: names is List
          ? names.map((e) => e.toString()).where((s) => s.trim().isNotEmpty).toList(growable: false)
          : const [],
      expected: _int(j['expected']),
      present: _int(j['present']),
      lateCount: _int(j['late']),
      absent: _int(j['absent']),
      excused: _int(j['excused']),
      unmarked: _int(j['unmarked']),
    );
  }
}

/// GET /supervisor/overview
class CourseOverview {
  const CourseOverview({
    this.course,
    required this.lastSession,
    required this.students,
    required this.rules,
  });

  final CourseRef? course;
  final LastSessionTotals lastSession;
  final StudentTotals students;
  final AttendanceRules rules;

  factory CourseOverview.fromJson(Map<String, dynamic> j) => CourseOverview(
        course: CourseRef.fromJson(j['course']),
        lastSession: LastSessionTotals.fromJson(j['lastSession']),
        students: StudentTotals.fromJson(j['students']),
        rules: AttendanceRules.fromJson(j['rules']),
      );
}

/// One recorded day of the course, counted across every حلقة.
class SessionTotals {
  const SessionTotals({
    required this.date,
    this.kind,
    this.expected = 0,
    this.halaqas = 0,
    this.halaqasRecorded = 0,
    this.present = 0,
    this.lateCount = 0,
    this.absent = 0,
    this.excused = 0,
    this.unmarked = 0,
  });

  /// YYYY-MM-DD.
  final String date;
  final DayKind? kind;
  final int expected;
  final int halaqas;

  /// حلقات with at least one student recorded that day.
  final int halaqasRecorded;
  final int present;
  final int lateCount;

  /// Unexcused.
  final int absent;
  final int excused;
  final int unmarked;

  /// Present or late — late counts as attended.
  int get came => present + lateCount;

  /// On an optional or make-up day nobody is counted absent.
  bool get isRequired => kind == null || kind == DayKind.mandatory;

  factory SessionTotals.fromJson(Map<String, dynamic> j) => SessionTotals(
        date: _str(j['date']) ?? '',
        kind: dayKindFromServer(j['kind']),
        expected: _int(j['expected']),
        halaqas: _int(j['halaqas']),
        halaqasRecorded: _int(j['halaqasRecorded']),
        present: _int(j['present']),
        lateCount: _int(j['late']),
        absent: _int(j['absent']),
        excused: _int(j['excused']),
        unmarked: _int(j['unmarked']),
      );
}

/// GET /supervisor/sessions
class SessionsResult {
  const SessionsResult({this.course, this.today, required this.days});

  final CourseRef? course;

  /// The server's calendar day in Damascus.
  final String? today;

  /// Newest first.
  final List<SessionTotals> days;

  factory SessionsResult.fromJson(Map<String, dynamic> j) => SessionsResult(
        course: CourseRef.fromJson(j['course']),
        today: _str(j['today']),
        days: _maps(j['data'])
            .map(SessionTotals.fromJson)
            .where((d) => d.date.isNotEmpty)
            .toList(growable: false),
      );
}
