// ═══════════════════════════════════════════════════════════════════════════
// «فرسان الفجر» — read models for GET /fajr/board.
//
// Coerced defensively: a field an older server does not send yields a
// neutral value instead of throwing.
// ═══════════════════════════════════════════════════════════════════════════

int _int(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? 0;
  return 0;
}

bool _bool(dynamic v) {
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v is String) return v == 'true' || v == '1';
  return false;
}

String _text(dynamic v, [String fallback = '']) =>
    v == null ? fallback : v.toString();

List<Map<String, dynamic>> _maps(dynamic v) => v is List
    ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
    : const <Map<String, dynamic>>[];

class FajrStudent {
  FajrStudent({
    required this.studentId,
    required this.fullName,
    required this.fatherName,
    required this.attended,
    required this.recordedBy,
    required this.canUndo,
    required this.courseCount,
  });

  final String studentId;
  final String fullName;
  final String fatherName;
  bool attended;
  String? recordedBy;
  bool canUndo;

  /// Fajr prayers attended in the current course.
  int courseCount;

  /// The student's own name only — the mosque asked that fathers' names
  /// not be shown on this screen.
  String get displayName => fullName;

  factory FajrStudent.fromJson(Map<String, dynamic> j) => FajrStudent(
        studentId: _text(j['studentId']),
        fullName: _text(j['fullName'], 'طالب'),
        fatherName: _text(j['fatherName']),
        attended: _bool(j['attended']),
        recordedBy: j['recordedBy']?.toString(),
        canUndo: _bool(j['canUndo']),
        courseCount: _int(j['courseCount']),
      );
}

class FajrHalaqa {
  FajrHalaqa({
    required this.instructorId,
    required this.instructorName,
    required this.isMine,
    required this.students,
  });

  final String instructorId;
  final String instructorName;
  final bool isMine;
  final List<FajrStudent> students;

  int get attended => students.where((s) => s.attended).length;

  factory FajrHalaqa.fromJson(Map<String, dynamic> j) => FajrHalaqa(
        instructorId: _text(j['instructorId']),
        instructorName: _text(j['instructorName'], 'أستاذ'),
        isMine: _bool(j['isMine']),
        students: _maps(j['students']).map(FajrStudent.fromJson).toList(),
      );
}

class FajrBoard {
  FajrBoard({
    required this.date,
    required this.today,
    required this.points,
    required this.courseName,
    required this.halaqas,
  });

  final String date;
  final String today;
  final int points;
  final String? courseName;
  final List<FajrHalaqa> halaqas;

  int get totalStudents =>
      halaqas.fold(0, (sum, h) => sum + h.students.length);
  int get totalAttended => halaqas.fold(0, (sum, h) => sum + h.attended);

  factory FajrBoard.fromJson(Map<String, dynamic> j) {
    final course = j['course'];
    return FajrBoard(
      date: _text(j['date']),
      today: _text(j['today']),
      points: j['points'] == null ? 5 : _int(j['points']),
      courseName: course is Map ? course['nameAr']?.toString() : null,
      halaqas: _maps(j['halaqas']).map(FajrHalaqa.fromJson).toList(),
    );
  }
}

/// One attended Fajr.
class FajrDay {
  const FajrDay({required this.date, required this.recordedBy});

  /// 'YYYY-MM-DD'.
  final String date;
  final String? recordedBy;

  DateTime? get day => DateTime.tryParse(date);

  factory FajrDay.fromJson(Map<String, dynamic> j) => FajrDay(
        date: _text(j['date']),
        recordedBy: j['recordedBy']?.toString(),
      );
}

/// A student's Fajr days within one course.
class FajrCourseHistory {
  const FajrCourseHistory({
    required this.termId,
    required this.nameAr,
    required this.isActive,
    required this.count,
    required this.points,
    required this.days,
  });

  final int termId;
  final String nameAr;
  final bool isActive;
  final int count;
  final int points;
  final List<FajrDay> days;

  factory FajrCourseHistory.fromJson(Map<String, dynamic> j) =>
      FajrCourseHistory(
        termId: _int(j['termId']),
        nameAr: _text(j['nameAr'], 'دورة'),
        isActive: _bool(j['isActive']),
        count: _int(j['count']),
        points: _int(j['points']),
        days: _maps(j['days']).map(FajrDay.fromJson).toList(),
      );
}

/// `GET /fajr/student/:id/history` — current course first.
class FajrHistory {
  const FajrHistory({
    required this.fullName,
    required this.pointsPerFajr,
    required this.total,
    required this.courses,
  });

  final String fullName;
  final int pointsPerFajr;
  final int total;
  final List<FajrCourseHistory> courses;

  factory FajrHistory.fromJson(Map<String, dynamic> j) => FajrHistory(
        fullName: _text(j['fullName'], 'طالب'),
        pointsPerFajr: j['pointsPerFajr'] == null ? 5 : _int(j['pointsPerFajr']),
        total: _int(j['total']),
        courses:
            _maps(j['courses']).map(FajrCourseHistory.fromJson).toList(),
      );
}
