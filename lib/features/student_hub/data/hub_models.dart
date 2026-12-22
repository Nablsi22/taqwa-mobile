// ═══════════════════════════════════════════════════════════════════════════
// «بيت الطالب» — read models for /hub/*.
//
// Coerced defensively: a field an older server does not send yields a neutral
// value instead of throwing.
// ═══════════════════════════════════════════════════════════════════════════

int _int(dynamic v, [int fallback = 0]) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? fallback;
  return fallback;
}

int? _intOrNull(dynamic v) => v == null ? null : _int(v);

bool _bool(dynamic v) {
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v is String) return v == 'true' || v == '1';
  return false;
}

String _text(dynamic v, [String fallback = '']) =>
    v == null ? fallback : v.toString();

Map<String, dynamic> _map(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : const <String, dynamic>{};

List<Map<String, dynamic>> _maps(dynamic v) => v is List
    ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
    : const <Map<String, dynamic>>[];

// ─────────────────────────────────────────────────────────────────────────
// Prayer times & calendar
// ─────────────────────────────────────────────────────────────────────────

const List<String> prayerKeys = [
  'fajr',
  'sunrise',
  'dhuhr',
  'asr',
  'maghrib',
  'isha',
];

const Map<String, String> prayerNamesAr = {
  'fajr': 'الفجر',
  'sunrise': 'الشروق',
  'dhuhr': 'الظهر',
  'asr': 'العصر',
  'maghrib': 'المغرب',
  'isha': 'العشاء',
};

class HijriDate {
  const HijriDate({
    required this.year,
    required this.month,
    required this.day,
    required this.monthName,
    required this.adjusted,
    required this.confirmed,
  });

  final int year;
  final int month;
  final int day;
  final String monthName;

  /// The month's start was corrected by the mosque's admin.
  final bool adjusted;

  /// …and marked as officially announced in Syria.
  final bool confirmed;

  String get label => '$day $monthName $year هـ';

  static HijriDate? fromJson(dynamic v) {
    if (v is! Map) return null;
    final j = Map<String, dynamic>.from(v);
    return HijriDate(
      year: _int(j['year']),
      month: _int(j['month']),
      day: _int(j['day']),
      monthName: _text(j['monthName']),
      adjusted: _bool(j['adjusted']),
      confirmed: _bool(j['confirmed']),
    );
  }
}

class CalendarDay {
  const CalendarDay({
    required this.date,
    required this.weekday,
    required this.hijri,
    required this.prayers,
    required this.official,
    required this.occasions,
    required this.sacredMonth,
  });

  /// 'YYYY-MM-DD'.
  final String date;
  final String weekday;
  final HijriDate? hijri;

  /// prayer key → 'HH:MM' (Syria's civil time).
  final Map<String, String> prayers;

  /// Copied from the ministry's printed timetable (not computed).
  final bool official;
  final List<String> occasions;
  final bool sacredMonth;

  int get year => int.parse(date.substring(0, 4));
  int get month => int.parse(date.substring(5, 7));
  int get dayOfMonth => int.parse(date.substring(8, 10));

  /// Minutes after midnight of a prayer, or null if missing.
  int? minutesOf(String key) {
    final t = prayers[key];
    if (t == null || t.length < 5) return null;
    final h = int.tryParse(t.substring(0, 2));
    final m = int.tryParse(t.substring(3, 5));
    if (h == null || m == null) return null;
    return h * 60 + m;
  }

  factory CalendarDay.fromJson(Map<String, dynamic> j) {
    final p = _map(j['prayers']);
    return CalendarDay(
      date: _text(j['date']),
      weekday: _text(j['weekday']),
      hijri: HijriDate.fromJson(j['hijri']),
      prayers: {for (final k in prayerKeys) k: _text(p[k])},
      official: _text(j['source']) == 'OFFICIAL',
      occasions: [
        for (final o in (j['occasions'] is List ? j['occasions'] as List : const []))
          o.toString(),
      ],
      sacredMonth: _bool(j['sacredMonth']),
    );
  }
}

class RamadanInfo {
  const RamadanInfo({
    required this.hijriYear,
    required this.start,
    required this.confirmed,
    required this.inRamadan,
    required this.day,
    required this.eidStart,
    required this.eidConfirmed,
  });

  final int hijriYear;

  /// First day of Ramadan, 'YYYY-MM-DD'.
  final String start;

  /// Announced in Syria — otherwise expected (Umm al-Qura).
  final bool confirmed;
  final bool inRamadan;
  final int? day;
  final String? eidStart;
  final bool eidConfirmed;

  static RamadanInfo? fromJson(dynamic v) {
    if (v is! Map) return null;
    final j = Map<String, dynamic>.from(v);
    final start = _text(j['start']);
    if (start.isEmpty) return null;
    return RamadanInfo(
      hijriYear: _int(j['hijriYear']),
      start: start,
      confirmed: _bool(j['confirmed']),
      inRamadan: _bool(j['inRamadan']),
      day: _intOrNull(j['day']),
      eidStart: j['eidStart']?.toString(),
      eidConfirmed: _bool(j['eidConfirmed']),
    );
  }
}

/// `GET /hub/calendar`.
class CalendarData {
  const CalendarData({
    required this.today,
    required this.utcOffsetMinutes,
    required this.method,
    required this.ramadan,
    required this.days,
  });

  final String today;
  final int utcOffsetMinutes;

  /// name / fajr / isha / asr / place — shown on the calendar screen.
  final Map<String, String> method;
  final RamadanInfo? ramadan;
  final List<CalendarDay> days;

  CalendarDay? dayOf(String iso) {
    for (final d in days) {
      if (d.date == iso) return d;
    }
    return null;
  }

  factory CalendarData.fromJson(Map<String, dynamic> j) {
    final m = _map(j['method']);
    return CalendarData(
      today: _text(j['today']),
      utcOffsetMinutes: _int(j['utcOffsetMinutes'], 180),
      method: {for (final e in m.entries) e.key: _text(e.value)},
      ramadan: RamadanInfo.fromJson(j['ramadan']),
      days: _maps(j['days']).map(CalendarDay.fromJson).toList(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// The student's corner
// ─────────────────────────────────────────────────────────────────────────

class HubChallenge {
  const HubChallenge({
    required this.code,
    required this.title,
    required this.hint,
    required this.action,
    required this.done,
    required this.doneCount,
    required this.streak,
  });

  final String code;
  final String title;
  final String hint;

  /// AZKAR_MORNING · AZKAR_EVENING · TASBIH · QURAN · HIZB · FAJR · FRIENDS · NONE
  final String action;
  final bool done;
  final int doneCount;
  final int streak;

  HubChallenge copyWith({bool? done, int? doneCount, int? streak}) =>
      HubChallenge(
        code: code,
        title: title,
        hint: hint,
        action: action,
        done: done ?? this.done,
        doneCount: doneCount ?? this.doneCount,
        streak: streak ?? this.streak,
      );

  static HubChallenge? fromJson(dynamic v) {
    if (v is! Map) return null;
    final j = Map<String, dynamic>.from(v);
    if (_text(j['title']).isEmpty) return null;
    return HubChallenge(
      code: _text(j['code']),
      title: _text(j['title']),
      hint: _text(j['hint']),
      action: _text(j['action'], 'NONE'),
      done: _bool(j['done']),
      doneCount: _int(j['doneCount']),
      streak: _int(j['streak']),
    );
  }
}

class HubDhikr {
  const HubDhikr({
    required this.total,
    required this.goal,
    required this.people,
    required this.mine,
  });

  final int total;
  final int goal;
  final int people;
  final int? mine;

  double get progress =>
      goal <= 0 ? 0 : (total / goal).clamp(0.0, 1.0).toDouble();

  static HubDhikr? fromJson(dynamic v) {
    if (v is! Map) return null;
    final j = Map<String, dynamic>.from(v);
    return HubDhikr(
      total: _int(j['total']),
      goal: _int(j['goal'], 10000),
      people: _int(j['people']),
      mine: _intOrNull(j['mine']),
    );
  }
}

class HubPersonLite {
  const HubPersonLite({required this.studentId, required this.fullName});
  final String studentId;
  final String fullName;
}

class HubFajrToday {
  const HubFajrToday({
    required this.count,
    required this.me,
    required this.knights,
  });

  final int count;

  /// The signed-in student was recorded today (null for other accounts).
  final bool? me;
  final List<HubPersonLite> knights;

  static HubFajrToday? fromJson(dynamic v) {
    if (v is! Map) return null;
    final j = Map<String, dynamic>.from(v);
    return HubFajrToday(
      count: _int(j['count']),
      me: j['me'] == null ? null : _bool(j['me']),
      knights: [
        for (final k in _maps(j['knights']))
          HubPersonLite(
            studentId: _text(k['studentId']),
            fullName: _text(k['fullName'], 'طالب'),
          ),
      ],
    );
  }
}

class QuizEntry {
  const QuizEntry({
    required this.rank,
    required this.studentId,
    required this.fullName,
    required this.score,
    required this.total,
    required this.durationMs,
  });

  final int rank;
  final String? studentId;
  final String fullName;
  final int score;
  final int total;
  final int durationMs;

  factory QuizEntry.fromJson(Map<String, dynamic> j) => QuizEntry(
        rank: _int(j['rank']),
        studentId: j['studentId']?.toString(),
        fullName: _text(j['fullName'], 'طالب'),
        score: _int(j['score']),
        total: _int(j['total']),
        durationMs: _int(j['durationMs']),
      );
}

class HubQuizBoard {
  const HubQuizBoard({
    required this.participants,
    required this.top,
    required this.mine,
    this.recorded,
  });

  final int participants;
  final List<QuizEntry> top;
  final QuizEntry? mine;

  /// After POST: whether this attempt was the day's first (the one counted).
  final bool? recorded;

  static HubQuizBoard? fromJson(dynamic v) {
    if (v is! Map) return null;
    final j = Map<String, dynamic>.from(v);
    return HubQuizBoard(
      participants: _int(j['participants']),
      top: _maps(j['top']).map(QuizEntry.fromJson).toList(),
      mine: j['mine'] is Map
          ? QuizEntry.fromJson(Map<String, dynamic>.from(j['mine'] as Map))
          : null,
      recorded: j['recorded'] == null ? null : _bool(j['recorded']),
    );
  }
}

class HubUpdate {
  const HubUpdate({required this.latestBuild, this.url, this.note});
  final int latestBuild;
  final String? url;
  final String? note;

  static HubUpdate? fromJson(dynamic v) {
    if (v is! Map) return null;
    final j = Map<String, dynamic>.from(v);
    final build = _int(j['latestBuild']);
    if (build <= 0) return null;
    final url = j['url']?.toString();
    final note = j['note']?.toString();
    return HubUpdate(
      latestBuild: build,
      url: (url == null || url.isEmpty) ? null : url,
      note: (note == null || note.isEmpty) ? null : note,
    );
  }
}

/// Today's greeting and decorations (`home.occasion`), set by the admin.
class HubOccasion {
  const HubOccasion({
    required this.id,
    required this.decor,
    required this.palette,
    required this.title,
    this.message,
    this.imageVersion,
  });

  final String id;

  /// RAMADAN · EID · STARS · CELEBRATION · HIJRI_YEAR · NONE
  final String decor;

  /// NIGHT · GOLD · EMERALD · ROSE · VIOLET · SKY
  final String palette;
  final String title;
  final String? message;
  final int? imageVersion;

  static HubOccasion? fromJson(dynamic v) {
    if (v is! Map) return null;
    final j = Map<String, dynamic>.from(v);
    final title = _text(j['title']).trim();
    if (title.isEmpty) return null;
    final message = j['message']?.toString().trim();
    final img = _intOrNull(j['imageVersion']);
    return HubOccasion(
      id: _text(j['id']),
      decor: _text(j['decor'], 'NONE'),
      palette: _text(j['palette'], 'NIGHT'),
      title: title,
      message: (message == null || message.isEmpty) ? null : message,
      imageVersion: (img == null || img <= 0) ? null : img,
    );
  }
}

/// `GET /hub/home` — the student's page in one request.
class HubHome {
  const HubHome({
    required this.day,
    required this.onlineCount,
    required this.unreadSalam,
    required this.challenge,
    required this.dhikr,
    required this.fajr,
    required this.quiz,
    required this.update,
    this.occasion,
  });

  final String day;
  final int onlineCount;
  final int unreadSalam;
  final HubChallenge? challenge;
  final HubDhikr? dhikr;
  final HubFajrToday? fajr;
  final HubQuizBoard? quiz;
  final HubUpdate? update;
  final HubOccasion? occasion;

  HubHome copyWith({
    int? onlineCount,
    int? unreadSalam,
    HubChallenge? challenge,
    HubDhikr? dhikr,
    HubQuizBoard? quiz,
  }) =>
      HubHome(
        day: day,
        onlineCount: onlineCount ?? this.onlineCount,
        unreadSalam: unreadSalam ?? this.unreadSalam,
        challenge: challenge ?? this.challenge,
        dhikr: dhikr ?? this.dhikr,
        fajr: fajr,
        quiz: quiz ?? this.quiz,
        update: update,
        occasion: occasion,
      );

  factory HubHome.fromJson(Map<String, dynamic> j) => HubHome(
        day: _text(j['day']),
        onlineCount: _int(j['onlineCount']),
        unreadSalam: _int(j['unreadSalam']),
        challenge: HubChallenge.fromJson(j['challenge']),
        dhikr: HubDhikr.fromJson(j['dhikr']),
        fajr: HubFajrToday.fromJson(j['fajr']),
        quiz: HubQuizBoard.fromJson(j['quiz']),
        update: HubUpdate.fromJson(j['update']),
        occasion: HubOccasion.fromJson(j['occasion']),
      );
}

class HubPerson {
  const HubPerson({
    required this.studentId,
    required this.fullName,
    this.halaqa,
    this.sameHalaqa = false,
    required this.online,
  });

  final String studentId;
  final String fullName;
  final String? halaqa;
  final bool sameHalaqa;
  final bool online;

  factory HubPerson.fromJson(Map<String, dynamic> j) => HubPerson(
        studentId: _text(j['studentId']),
        fullName: _text(j['fullName'], 'طالب'),
        halaqa: j['halaqa']?.toString(),
        sameHalaqa: _bool(j['sameHalaqa']),
        online: _bool(j['online']),
      );
}

/// `GET /hub/people`.
class HubPeople {
  const HubPeople({
    required this.onlineCount,
    required this.online,
    required this.classmates,
  });

  final int onlineCount;
  final List<HubPerson> online;
  final List<HubPerson> classmates;

  factory HubPeople.fromJson(Map<String, dynamic> j) => HubPeople(
        onlineCount: _int(j['onlineCount']),
        online: _maps(j['online']).map(HubPerson.fromJson).toList(),
        classmates: _maps(j['classmates']).map(HubPerson.fromJson).toList(),
      );
}

class SalamItem {
  const SalamItem({
    required this.id,
    required this.code,
    required this.text,
    required this.at,
    required this.read,
    required this.from,
  });

  final String id;
  final String code;
  final String text;
  final DateTime? at;
  final bool read;
  final HubPerson from;

  factory SalamItem.fromJson(Map<String, dynamic> j) => SalamItem(
        id: _text(j['id']),
        code: _text(j['code']),
        text: _text(j['text']),
        at: DateTime.tryParse(_text(j['at'])),
        read: _bool(j['read']),
        from: HubPerson.fromJson(_map(j['from'])),
      );
}

/// `GET /hub/salam`.
class SalamInbox {
  const SalamInbox({required this.unread, required this.items});
  final int unread;
  final List<SalamItem> items;

  factory SalamInbox.fromJson(Map<String, dynamic> j) => SalamInbox(
        unread: _int(j['unread']),
        items: _maps(j['items']).map(SalamItem.fromJson).toList(),
      );
}

/// The fixed greetings a student can send (same codes as the server).
const Map<String, String> salamMessages = {
  'SALAM': 'السلام عليكم ورحمة الله وبركاته',
  'JAZAK': 'جزاك الله خيراً',
  'BARAK': 'بارك الله فيك',
  'FAJR': 'نلتقي في صلاة الفجر إن شاء الله',
  'DUA': 'لا تنسني من دعائك',
  'TAQABBAL': 'تقبّل الله منا ومنك',
  'QUIZ': 'جرّب مسابقة اليوم، وأرني نتيجتك!',
};

const String salamReplyCode = 'REPLY';
const String salamReplyText = 'وعليكم السلام ورحمة الله وبركاته';

// ─────────────────────────────────────────────────────────────────────────
// «صور الفجر»
// ─────────────────────────────────────────────────────────────────────────

/// A picture on the students' Fajr tab.
class HubPhoto {
  const HubPhoto({
    required this.id,
    required this.caption,
    required this.createdAt,
    required this.version,
  });

  final String id;
  final String? caption;

  /// When it was added (UTC).
  final DateTime createdAt;

  /// Changes only with the picture itself: the key of every cache.
  final int version;

  static HubPhoto? fromJson(dynamic v) {
    if (v is! Map) return null;
    final j = Map<String, dynamic>.from(v);
    final id = _text(j['id']);
    if (id.isEmpty) return null;
    final caption = j['caption']?.toString().trim();
    final at = DateTime.tryParse(_text(j['createdAt']))?.toUtc() ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    return HubPhoto(
      id: id,
      caption: (caption == null || caption.isEmpty) ? null : caption,
      createdAt: at,
      version: _int(j['version'], at.millisecondsSinceEpoch),
    );
  }

  static List<HubPhoto> listOf(dynamic v) => v is List
      ? v.map(HubPhoto.fromJson).whereType<HubPhoto>().toList()
      : const <HubPhoto>[];
}

/// The admin's view of a picture.
class HubPhotoAdmin {
  const HubPhotoAdmin({
    required this.photo,
    required this.enabled,
    required this.expiresAt,
    required this.bytes,
    required this.live,
  });

  final HubPhoto photo;
  final bool enabled;
  final DateTime expiresAt;
  final int bytes;

  /// Shown to students right now.
  final bool live;

  static HubPhotoAdmin? fromJson(dynamic v) {
    final p = HubPhoto.fromJson(v);
    if (p == null) return null;
    final j = Map<String, dynamic>.from(v as Map);
    return HubPhotoAdmin(
      photo: p,
      enabled: _bool(j['enabled']),
      expiresAt: DateTime.tryParse(_text(j['expiresAt']))?.toUtc() ?? p.createdAt,
      bytes: _int(j['bytes']),
      live: _bool(j['live']),
    );
  }

  static List<HubPhotoAdmin> listOf(dynamic v) => v is List
      ? v.map(HubPhotoAdmin.fromJson).whereType<HubPhotoAdmin>().toList()
      : const <HubPhotoAdmin>[];
}
