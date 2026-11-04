import 'package:flutter/material.dart';

import '../../../../core/theme/taqwa_colors.dart';
import '../../../../core/utils/meeting_days.dart';
import '../../../../core/widgets/stat_tile.dart';
import '../../../attendance_stats/data/attendance_stats_models.dart';
import '../../../attendance_stats/presentation/attendance_explain.dart';
import '../../../attendance_stats/presentation/attendance_ui.dart';
import '../../data/supervisor_summary_models.dart';
import '../supervisor_ui.dart';

// ═══════════════════════════════════════════════════════════════════════════
// The director's numbers, on «الرئيسية»:
//
//   «أرقام آخر يوم دوام»  nine small tiles — the course as a whole, then its
//                          last required session — each explaining itself
//                          when tapped (what it counts, which rule, where to
//                          see the names);
//   «سجل الحضور اليومي»   every recorded day of the course, newest first:
//                          its date and how many students came, a tap away
//                          from the full day.
//
// Both are read-only and come from one read each (/supervisor/overview and
// /supervisor/sessions), so a figure here always matches the day screen.
// ═══════════════════════════════════════════════════════════════════════════

/// «حلقة واحدة» · «حلقتان» · «3 حلقات» · «11 حلقة».
String halaqasAr(int n) {
  if (n == 1) return 'حلقة واحدة';
  if (n == 2) return 'حلقتان';
  if (n % 100 >= 3 && n % 100 <= 10) return '$n حلقات';
  return '$n حلقة';
}

/// «جلستين إلزاميتين متتاليتين» · «3 جلسات إلزامية متتالية».
String _consecutiveSessionsAr(int n) {
  if (n == 2) return 'جلستين إلزاميتين متتاليتين';
  if (n >= 3 && n <= 10) return '$n جلسات إلزامية متتالية';
  return '$n جلسة إلزامية متتالية';
}

// ─────────────────────────────────────────────────────────────────────────
// «أرقام آخر يوم دوام»
// ─────────────────────────────────────────────────────────────────────────

class SupervisorNumbers extends StatelessWidget {
  const SupervisorNumbers({
    super.key,
    required this.overview,
    required this.onOpenTab,
    required this.onOpenDay,
  });

  final CourseOverview overview;

  /// 1 الأساتذة · 3 الطلاب.
  final ValueChanged<int> onOpenTab;

  /// Opens «الجلسة» on that day (YYYY-MM-DD).
  final ValueChanged<String> onOpenDay;

  @override
  Widget build(BuildContext context) {
    final last = overview.lastSession;
    final date = last.date;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _GroupLabel(icon: Icons.event_available_rounded, text: 'الدورة كلها'),
        StatTileGrid(columns: 3, spacing: 8, tiles: _courseTiles()),
        const SizedBox(height: 14),
        _GroupLabel(
          icon: Icons.today_rounded,
          text: date == null ? 'آخر يوم دوام' : 'آخر يوم دوام · ${dayLabel(date)}',
        ),
        StatTileGrid(columns: 3, spacing: 8, tiles: _dayTiles()),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Text(
            'اضغط على أي رقم لمعرفة معناه وكيف حُسب.',
            style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, color: Colors.grey.shade600),
          ),
        ),
      ],
    );
  }

  // ── The course as a whole ──────────────────────────────────────────────

  List<StatTile> _courseTiles() {
    final s = overview.students;
    final rules = overview.rules;
    final meeting = overview.course?.meetingDays ?? const MeetingDays();
    void openStudents() => onOpenTab(3);

    return [
      StatTile(
        icon: Icons.groups_rounded,
        label: 'طلاب الدورة',
        value: '${s.total}',
        color: TaqwaColors.skyBlue,
        explanation: StatExplanation(
          title: 'طلاب الدورة',
          points: [
            'جميع طلاب الدورة الحالية في كل الحلقات.',
            if (s.frozen > 0)
              'لا يدخل فيه طلاب حلقة «عزل» المتوقفون مؤقتاً، وعددهم ${studentsAr(s.frozen)}.'
            else
              'لا يدخل فيه طلاب حلقة «عزل» المتوقفون مؤقتاً.',
            'النشِطون منهم الآن: ${studentsAr(s.active)}، والمنقطعون: ${studentsAr(s.inactive)}.',
          ],
          actionLabel: 'عرض الطلاب',
          onAction: openStudents,
        ),
      ),
      StatTile(
        icon: Icons.how_to_reg_rounded,
        label: 'النشِطون حالياً',
        value: '${s.active}',
        color: TaqwaColors.domeBlue,
        explanation: StatExplanation(
          title: 'الطلاب النشِطون حالياً',
          points: [
            ...activeRulePoints(
              windowWeeks: rules.windowWeeks,
              requiredDays: meeting.requiredDays,
              optionalDays: meeting.optionalDays,
            ),
            'الثابتون منهم: ${studentsAr(s.regular)}، والمتذبذبون: ${studentsAr(s.irregular)}.',
            if (s.noData > 0)
              'من لم تسجّل حلقته أي جلسة في هذه المدة لا يُحكم عليه بنشاط ولا انقطاع، '
                  'وعددهم: ${studentsAr(s.noData)}.',
          ],
          note: 'النشِطون الآن: ${studentsAr(s.active)} من أصل ${studentsAr(s.total)} في الدورة.',
          actionLabel: 'عرض الطلاب',
          onAction: openStudents,
        ),
      ),
      StatTile(
        icon: Icons.person_off_rounded,
        label: 'المنقطعون',
        value: '${s.inactive}',
        color: classStyle(AttendanceClass.inactive).color,
        explanation: StatExplanation(
          title: 'المنقطعون',
          points: [
            'طلاب لم يحضروا أي جلسة خلال ${lastWeeksAr(rules.windowWeeks)}.',
            'لا يدخلون في عدد النشِطين حتى يعودوا إلى الحضور.',
            'يُستحسن أن يتواصل أستاذ كل منهم مع أهله.',
          ],
          actionLabel: 'عرض الطلاب',
          onAction: openStudents,
        ),
      ),
    ];
  }

  // ── The last required session ──────────────────────────────────────────

  List<StatTile> _dayTiles() {
    final last = overview.lastSession;
    final s = overview.students;
    final date = last.date;
    final dayText = date == null ? '' : 'آخر يوم دوام (${dayLabel(date)})';
    String value(int n) => date == null ? '—' : '$n';

    /// Explains a figure of the last session; there is none yet without one.
    StatExplanation explain(
      String title,
      List<String> points, {
      String? note,
      String actionLabel = 'عرض الجلسة',
      VoidCallback? onAction,
    }) {
      if (date == null) {
        return StatExplanation(
          title: title,
          points: const ['لا توجد جلسة إلزامية مسجّلة في هذه الدورة بعد.'],
        );
      }
      return StatExplanation(
        title: title,
        points: points,
        note: note,
        actionLabel: actionLabel,
        onAction: onAction ?? () => onOpenDay(date),
      );
    }

    final notRecorded = last.halaqasNotRecorded;
    return [
      StatTile(
        icon: Icons.check_circle_rounded,
        label: 'حضروا',
        value: value(last.came),
        color: AttendanceColors.present,
        explanation: explain(
          'حضروا',
          [
            'من حضر في $dayText من كل الحلقات.',
            if (last.lateCount > 0)
              'المتأخرون منهم: ${studentsAr(last.lateCount)}، والمتأخر يُحسب حاضراً.'
            else
              'المتأخر يُحسب حاضراً.',
            'من أصل ${studentsAr(last.expected)} في الدورة يومها.',
          ],
          note: 'آخر يوم دوام: أقرب يوم دوام إلزامي سُجّل فيه حضور، وقد يكون اليوم نفسه.',
        ),
      ),
      StatTile(
        icon: Icons.cancel_rounded,
        label: 'غابوا دون عذر',
        value: value(last.absent),
        color: AttendanceColors.absent,
        explanation: explain('غابوا دون عذر', [
          'من سُجّل غائباً دون عذر في $dayText.',
          'تُخصم منه نقاط الغياب لأنه يوم دوام إلزامي.',
          'إن غاب ${_consecutiveSessionsAr(overview.rules.alertConsecutiveAbsences)} أو أكثر '
              'ظهر في «يحتاجون إلى اتصال».',
          'لترى أسماءهم افتح الجلسة ثم اضغط على الحلقة.',
        ]),
      ),
      StatTile(
        icon: Icons.event_busy_rounded,
        label: 'غابوا بعذر',
        value: value(last.excused),
        color: AttendanceColors.excused,
        explanation: explain('غابوا بعذر', [
          'من سجّله أستاذه «غائب بعذر» في $dayText، أي غاب لعذر أخبر به.',
          'لا تُخصم منه نقاط، ولا يُحسب غيابه انقطاعاً، ولا يدخل في «يحتاجون إلى اتصال».',
        ]),
      ),
      StatTile(
        icon: Icons.pending_outlined,
        label: 'لم تُسجَّل حالتهم',
        value: value(last.unmarked),
        color: AttendanceColors.unmarked,
        explanation: explain('لم تُسجَّل حالتهم', [
          'طلاب لم يسجّل أستاذهم حضورهم ولا غيابهم في $dayText.',
          'لا يُحسبون حاضرين ولا غائبين.',
          if (notRecorded.isNotEmpty) 'أكثرهم من الحلقات التي لم تسجّل ذلك اليوم.',
        ]),
      ),
      StatTile(
        icon: Icons.edit_off_rounded,
        label: 'حلقات لم تسجّل',
        value: date == null ? '—' : '${notRecorded.length}',
        color: notRecorded.isEmpty ? AttendanceColors.present : DisciplineColors.missed,
        explanation: explain(
          'حلقات لم تسجّل',
          notRecorded.isEmpty
              ? ['سجّلت جميع الحلقات (${halaqasAr(last.halaqas)}) حضور $dayText.']
              : [
                  'لم يسجّل أستاذ هذه الحلقات حضور الطلاب في $dayText:',
                  '${notRecorded.map((n) => 'أ. $n').join('، ')}.',
                  'من أصل ${halaqasAr(last.halaqas)} في الدورة.',
                ],
          actionLabel: 'عرض الأساتذة',
          onAction: () => onOpenTab(1),
        ),
      ),
      StatTile(
        icon: Icons.phone_in_talk_rounded,
        label: 'يحتاجون إلى اتصال',
        value: '${s.needsCall}',
        color: s.needsCall == 0 ? AttendanceColors.present : AttendanceColors.lateArrival,
        explanation: StatExplanation(
          title: 'يحتاجون إلى اتصال',
          points: [
            'طلاب غابوا ${_consecutiveSessionsAr(overview.rules.alertConsecutiveAbsences)} أو أكثر دون عذر.',
            'يُستحسن أن يتصل أستاذ كل منهم بأهله ليطمئن عليه.',
            'الغياب بعذر لا يُحسب هنا.',
          ],
          actionLabel: 'عرض الطلاب',
          onAction: () => onOpenTab(3),
        ),
      ),
    ];
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Row(
        children: [
          Icon(icon, size: 16, color: TaqwaColors.domeBlue.withValues(alpha: 0.7)),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: TaqwaColors.domeBlue,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// «سجل الحضور اليومي»
// ─────────────────────────────────────────────────────────────────────────

/// Every recorded day of the course, newest first: its date, how many came,
/// and a tap to open the day. The latest [initialCount] days show at first.
class SessionLog extends StatefulWidget {
  const SessionLog({
    super.key,
    required this.days,
    required this.onOpenDay,
    this.today,
    this.partial = false,
    this.initialCount = 6,
  });

  /// Newest first.
  final List<SessionTotals> days;
  final ValueChanged<String> onOpenDay;

  /// YYYY-MM-DD in Damascus, to mark today's row.
  final String? today;

  /// The server cannot list every day yet; [days] holds the last one only.
  final bool partial;
  final int initialCount;

  @override
  State<SessionLog> createState() => _SessionLogState();
}

class _SessionLogState extends State<SessionLog> {
  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    final days = widget.days;
    if (days.isEmpty) {
      return SoftCard(
        child: QuietNote(
          icon: widget.partial ? Icons.cloud_off_rounded : Icons.event_busy_rounded,
          text: widget.partial
              ? 'يظهر سجل كل الأيام بعد تحديث الخادم.'
              : 'لا توجد أيام دوام مسجّلة في هذه الدورة بعد.',
        ),
      );
    }
    final foldable = days.length > widget.initialCount;
    final shown = _showAll || !foldable ? days : days.take(widget.initialCount).toList(growable: false);
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 74, endIndent: 16),
            _SessionRow(
              day: shown[i],
              isToday: shown[i].date == widget.today,
              onTap: () => widget.onOpenDay(shown[i].date),
            ),
          ],
          if (foldable) ...[
            const Divider(height: 1),
            InkWell(
              onTap: () => setState(() => _showAll = !_showAll),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      _showAll ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                      color: TaqwaColors.domeBlue,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _showAll ? 'عرض أقل' : 'عرض كل الأيام (${days.length})',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: TaqwaColors.domeBlue,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (widget.partial)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 14),
              child: QuietNote(
                icon: Icons.cloud_off_rounded,
                text: 'يظهر هنا آخر يوم دوام فقط؛ ويظهر سجل كل الأيام بعد تحديث الخادم.',
              ),
            ),
        ],
      ),
    );
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({required this.day, required this.isToday, required this.onTap});

  final SessionTotals day;
  final bool isToday;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = parseIsoDay(day.date);
    final weekday = d == null ? day.date : kWeekdaysAr[d.weekday - 1];
    final required = day.isRequired;
    final allRecorded = day.halaqas > 0 && day.halaqasRecorded >= day.halaqas;

    final details = <String>[
      if (required) 'غاب ${day.absent}' else 'لا يُحسب فيه غياب',
      if (required && day.excused > 0) 'بعذر ${day.excused}',
      if (day.halaqas > 0)
        allRecorded ? 'سجّلت جميع الحلقات' : 'سجّلت ${day.halaqasRecorded} من ${halaqasAr(day.halaqas)}',
    ];

    return Semantics(
      button: true,
      label: '$weekday ${d == null ? '' : '${d.day}/${d.month}'}: حضر ${day.came} من ${day.expected}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(
            children: [
              _DateBadge(date: d, kind: day.kind),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          weekday,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 14.5,
                            fontWeight: FontWeight.bold,
                            color: AttendanceColors.ink,
                          ),
                        ),
                        if (isToday) const TintPill(label: 'اليوم', color: TaqwaColors.skyBlue, dense: true),
                        if (day.kind == DayKind.optional)
                          const TintPill(label: 'اختياري', color: AttendanceColors.irregular, dense: true),
                        if (day.kind == DayKind.extra)
                          const TintPill(label: 'تعويض', color: AttendanceColors.unmarked, dense: true),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      details.join(' · '),
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 12, height: 1.5, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${day.came}',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      height: 1.15,
                      color: AttendanceColors.present,
                    ),
                  ),
                  Text(
                    day.expected > 0 ? 'حضروا من ${day.expected}' : 'حضروا',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, color: Colors.grey.shade600),
                  ),
                ],
              ),
              const SizedBox(width: 2),
              Icon(Icons.chevron_right_rounded, color: Colors.grey.shade400),
            ],
          ),
        ),
      ),
    );
  }
}

/// The day of the month over its month name, tinted by the kind of day.
class _DateBadge extends StatelessWidget {
  const _DateBadge({required this.date, required this.kind});

  final DateTime? date;
  final DayKind? kind;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg) = switch (kind) {
      DayKind.optional => (TaqwaColors.lightGold, const Color(0xFF9A7D0A)),
      DayKind.extra => (const Color(0xFFF2F4F5), AttendanceColors.unmarked),
      _ => (TaqwaColors.lightBlue, TaqwaColors.domeBlue),
    };
    final d = date;
    return Container(
      width: 48,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            d == null ? '—' : '${d.day}',
            style: TextStyle(fontFamily: 'Cairo', fontSize: 18, fontWeight: FontWeight.bold, height: 1.2, color: fg),
          ),
          Text(
            d == null ? '' : kMonthsAr[d.month - 1],
            maxLines: 1,
            overflow: TextOverflow.fade,
            softWrap: false,
            style: TextStyle(fontFamily: 'Cairo', fontSize: 10, height: 1.3, color: fg),
          ),
        ],
      ),
    );
  }
}
