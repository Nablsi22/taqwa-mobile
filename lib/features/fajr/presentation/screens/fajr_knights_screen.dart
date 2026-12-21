import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/utils/record_date.dart';
import '../../../../core/widgets/record_date_tile.dart';
import '../../data/fajr_api.dart';
import '../../data/fajr_models.dart';
import '../widgets/fajr_history_view.dart';
import '../widgets/fajr_ui.dart';

/// «فرسان الفجر» — record Fajr attendance for any student of any حلقة.
///
/// Every حلقة is a closed panel under its أستاذ's name; opening it lists the
/// students. One tap records the day's Fajr and adds the reward to the
/// student's balance in the current course. Independent of the halaqa
/// schedule: every day of the week counts.
class FajrKnightsScreen extends StatefulWidget {
  const FajrKnightsScreen({super.key});

  @override
  State<FajrKnightsScreen> createState() => _FajrKnightsScreenState();
}

class _FajrKnightsScreenState extends State<FajrKnightsScreen>
    with SingleTickerProviderStateMixin {
  final _api = FajrApi(ApiClient.instance);
  final _search = TextEditingController();

  late final AnimationController _sky = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4200),
  )..repeat();

  DateTime _date = RecordDate.today();
  FajrBoard? _board;
  bool _loading = true;
  String? _error;
  String _query = '';
  final Set<String> _busy = {};

  bool get _isToday => RecordDate.isToday(_date);
  String? get _dateParam => _isToday ? null : RecordDate.toApi(_date);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _sky.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _board == null;
      _error = null;
    });
    try {
      final board = await _api.getBoard(date: _dateParam);
      if (!mounted) return;
      setState(() {
        _board = board;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _pickDate() async {
    final picked = await showRecordDatePicker(context, initial: _date);
    if (picked == null || picked == _date) return;
    setState(() {
      _date = picked;
      _board = null;
    });
    await _load();
  }

  // ─────────────────────────────────────────────────────────────────────
  // Recording
  // ─────────────────────────────────────────────────────────────────────

  Future<void> _attend(FajrStudent s) async {
    if (_busy.contains(s.studentId)) return;
    setState(() => _busy.add(s.studentId));
    try {
      final count = await _api.attend(s.studentId, date: _dateParam);
      HapticFeedback.mediumImpact();
      if (!mounted) return;
      setState(() {
        s.attended = true;
        s.recordedBy = 'أنت';
        s.canUndo = true;
        s.courseCount = count ?? s.courseCount + 1;
      });
      _toast(
        'بارك الله في ${s.fullName} — أُضيفت ${_board?.points ?? 5} نقاط',
        FajrColors.attended,
        icon: Icons.nightlight_round,
      );
    } on FajrError catch (e) {
      if (!mounted) return;
      _toast(e.toString(), Colors.red.shade700);
      if (e.statusCode == 409) _load(); // someone else just recorded him
    } catch (e) {
      if (mounted) _toast(e.toString(), Colors.red.shade700);
    } finally {
      if (mounted) setState(() => _busy.remove(s.studentId));
    }
  }

  Future<void> _undo(FajrStudent s) async {
    if (!s.canUndo) {
      _toast('سجّله ${s.recordedBy ?? 'أستاذ آخر'}، ولا يُلغيه إلا هو',
          Colors.blueGrey);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text('إلغاء تسجيل الفجر',
              style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          content: Text(
            'سيُلغى حضور الفجر للطالب ${s.displayName} وتُخصم ${_board?.points ?? 5} نقاط من رصيده. هل تريد المتابعة؟',
            style: const TextStyle(fontFamily: 'Cairo', height: 1.6),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('تراجع', style: TextStyle(fontFamily: 'Cairo')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: Colors.red.shade700),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('إلغاء التسجيل',
                  style: TextStyle(fontFamily: 'Cairo')),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _busy.add(s.studentId));
    try {
      await _api.undo(s.studentId, date: _dateParam);
      if (!mounted) return;
      setState(() {
        s.attended = false;
        s.recordedBy = null;
        s.canUndo = false;
        if (s.courseCount > 0) s.courseCount--;
      });
      _toast('أُلغي تسجيل الفجر للطالب ${s.fullName}', Colors.blueGrey);
    } catch (e) {
      if (mounted) _toast(e.toString(), Colors.red.shade700);
    } finally {
      if (mounted) setState(() => _busy.remove(s.studentId));
    }
  }

  void _toast(String text, Color color, {IconData? icon}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: color,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, color: FajrColors.gold, size: 18),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(text,
                  textDirection: TextDirection.rtl,
                  style: const TextStyle(fontFamily: 'Cairo')),
            ),
          ],
        ),
      ));
  }

  // ─────────────────────────────────────────────────────────────────────
  // Build
  // ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: FajrColors.surface,
        body: RefreshIndicator(
          color: FajrColors.indigo,
          onRefresh: _load,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(child: _header()),
              if (_loading)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: CircularProgressIndicator(color: FajrColors.indigo),
                  ),
                )
              else if (_error != null)
                SliverFillRemaining(hasScrollBody: false, child: _errorView())
              else ...[
                SliverToBoxAdapter(child: _searchField()),
                ..._halaqaSlivers(),
                const SliverToBoxAdapter(child: SizedBox(height: 40)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() {
    final board = _board;
    final courseName = board?.courseName;
    return AnimatedBuilder(
      animation: _sky,
      builder: (context, _) {
        final t = _sky.value;
        return Container(
          decoration: const BoxDecoration(
            gradient: FajrColors.sky,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
          ),
          child: ClipRRect(
            borderRadius:
                const BorderRadius.vertical(bottom: Radius.circular(30)),
            child: CustomPaint(
              painter: FajrSkyPainter(t: t, starCount: 32),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                    16, MediaQuery.of(context).padding.top + 6, 16, 20),
                child: Column(
                  children: [
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'رجوع',
                          onPressed: () => Navigator.maybePop(context),
                          icon: const Icon(Icons.arrow_back_rounded,
                              color: Colors.white),
                        ),
                        const Spacer(),
                        IconButton(
                          tooltip: 'تحديث',
                          onPressed: _load,
                          icon: const Icon(Icons.refresh_rounded,
                              color: Colors.white70),
                        ),
                      ],
                    ),
                    FajrMedallion(t: t, size: 84),
                    const SizedBox(height: 10),
                    const Text(
                      'فرسان الفجر',
                      style: TextStyle(
                        fontFamily: 'ArefRuqaa',
                        fontSize: 34,
                        height: 1.2,
                        color: FajrColors.gold,
                        shadows: [
                          Shadow(color: Colors.black45, blurRadius: 8),
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        '«بَشِّرِ المَشَّائِينَ فِي الظُّلَمِ إِلَى المَسَاجِدِ بِالنُّورِ التَّامِّ يَوْمَ القِيَامَةِ»',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Amiri',
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          color: Colors.white,
                          height: 1.7,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _datePill(),
                        if (board != null)
                          _pill(
                            Icons.groups_rounded,
                            'حضر ${board.totalAttended} من ${board.totalStudents}',
                          ),
                        _pill(Icons.star_rounded,
                            '+${board?.points ?? 5} نقاط لكل فجر'),
                      ],
                    ),
                    if (courseName != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        'تُضاف النقاط إلى رصيد الطالب في «$courseName»',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11.5,
                          color: Colors.white60,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _datePill() {
    return Material(
      color: FajrColors.gold,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: _pickDate,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.calendar_month_rounded,
                  size: 16, color: FajrColors.night),
              const SizedBox(width: 6),
              Text(
                _isToday
                    ? 'فجر اليوم'
                    : 'فجر ${RecordDate.formatArabic(_date)}',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: FajrColors.night,
                ),
              ),
              const SizedBox(width: 2),
              const Icon(Icons.expand_more_rounded,
                  size: 16, color: FajrColors.night),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pill(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: FajrColors.gold),
          const SizedBox(width: 6),
          Text(text,
              style: const TextStyle(
                  fontFamily: 'Cairo', fontSize: 12, color: Colors.white)),
        ],
      ),
    );
  }

  Widget _errorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            Text(_error!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontFamily: 'Cairo')),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: FajrColors.indigo),
              onPressed: _load,
              child: const Text('إعادة المحاولة',
                  style: TextStyle(fontFamily: 'Cairo')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _searchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      child: TextField(
        controller: _search,
        onChanged: (v) => setState(() => _query = v.trim()),
        style: const TextStyle(fontFamily: 'Cairo', fontSize: 14),
        decoration: InputDecoration(
          hintText: 'ابحث عن طالب في جميع الحلقات',
          hintStyle: TextStyle(
              fontFamily: 'Cairo', fontSize: 13, color: Colors.grey.shade500),
          prefixIcon: const Icon(Icons.search_rounded, color: FajrColors.indigo),
          suffixIcon: _query.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () {
                    _search.clear();
                    setState(() => _query = '');
                  },
                ),
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(vertical: 4),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: Colors.grey.shade200),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: FajrColors.goldDeep),
          ),
        ),
      ),
    );
  }

  /// Arabic-insensitive match: ignores hamza forms, taa marbuta and alef
  /// maqsura, so «احمد» finds «أحمد».
  static String _norm(String s) => s
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .toLowerCase();

  List<Widget> _halaqaSlivers() {
    final board = _board!;
    final searching = _query.isNotEmpty;
    final q = _norm(_query);

    final rows = <Widget>[];
    for (final h in board.halaqas) {
      final students = searching
          ? h.students.where((s) => _norm(s.displayName).contains(q)).toList()
          : h.students;
      if (students.isEmpty) continue;
      rows.add(_HalaqaPanel(
        key: ValueKey('${h.instructorId}|$searching'),
        halaqa: h,
        students: students,
        expanded: searching,
        busy: _busy,
        onAttend: _attend,
        onUndo: _undo,
      ));
    }

    if (rows.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Text(
              searching ? 'لا يوجد طالب بهذا الاسم' : 'لا توجد حلقات بعد',
              style: TextStyle(fontFamily: 'Cairo', color: Colors.grey.shade600),
            ),
          ),
        ),
      ];
    }
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        sliver: SliverList(delegate: SliverChildListDelegate(rows)),
      ),
    ];
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// One حلقة — a closed panel under the أستاذ's name.
// ═══════════════════════════════════════════════════════════════════════════

class _HalaqaPanel extends StatelessWidget {
  const _HalaqaPanel({
    super.key,
    required this.halaqa,
    required this.students,
    required this.expanded,
    required this.busy,
    required this.onAttend,
    required this.onUndo,
  });

  final FajrHalaqa halaqa;
  final List<FajrStudent> students;
  final bool expanded;
  final Set<String> busy;
  final ValueChanged<FajrStudent> onAttend;
  final ValueChanged<FajrStudent> onUndo;

  @override
  Widget build(BuildContext context) {
    final total = halaqa.students.length;
    final done = halaqa.attended;
    final progress = total == 0 ? 0.0 : done / total;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: halaqa.isMine
              ? FajrColors.goldDeep.withValues(alpha: 0.45)
              : Colors.grey.shade200,
        ),
        boxShadow: [
          BoxShadow(
            color: FajrColors.night.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: expanded,
          shape: const RoundedRectangleBorder(),
          collapsedShape: const RoundedRectangleBorder(),
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
          iconColor: FajrColors.indigo,
          collapsedIconColor: FajrColors.indigo,
          leading: Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: FajrColors.sky,
            ),
            child: Text(
              halaqa.instructorName.isEmpty
                  ? '؟'
                  : halaqa.instructorName.characters.first,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.bold,
                color: FajrColors.gold,
                fontSize: 17,
              ),
            ),
          ),
          title: Row(
            children: [
              Flexible(
                child: Text(
                  'أ. ${halaqa.instructorName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: FajrColors.night,
                  ),
                ),
              ),
              if (halaqa.isMine) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                  decoration: BoxDecoration(
                    color: FajrColors.goldSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text('حلقتي',
                      style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: FajrColors.goldDeep)),
                ),
              ],
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: progress),
                      duration: const Duration(milliseconds: 600),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, _) => LinearProgressIndicator(
                        value: v,
                        minHeight: 6,
                        backgroundColor: Colors.grey.shade100,
                        color: FajrColors.goldDeep,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '$done / $total',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: done > 0 ? FajrColors.goldDeep : Colors.grey,
                  ),
                ),
              ],
            ),
          ),
          children: [
            for (final s in students)
              _StudentRow(
                student: s,
                busy: busy.contains(s.studentId),
                onAttend: () => onAttend(s),
                onUndo: () => onUndo(s),
                onOpen: () => showFajrHistorySheet(
                  context,
                  studentId: s.studentId,
                  studentName: s.displayName,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StudentRow extends StatelessWidget {
  const _StudentRow({
    required this.student,
    required this.busy,
    required this.onAttend,
    required this.onUndo,
    required this.onOpen,
  });

  final FajrStudent student;
  final bool busy;
  final VoidCallback onAttend;
  final VoidCallback onUndo;

  /// Opens the student's «سجل الفجر».
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final s = student;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.symmetric(vertical: 3),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: s.attended
            ? FajrColors.attended.withValues(alpha: 0.06)
            : FajrColors.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onOpen,
              borderRadius: BorderRadius.circular(8),
              child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: FajrColors.night,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    const Icon(Icons.nightlight_round,
                        size: 12, color: FajrColors.goldDeep),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        s.attended && s.recordedBy != null
                            ? '${s.courseCount} فجر في الدورة · سجّله ${s.recordedBy}'
                            : '${s.courseCount} فجر في الدورة',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.history_rounded,
                        size: 14,
                        color: FajrColors.indigo.withValues(alpha: 0.55)),
                  ],
                ),
              ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 350),
            transitionBuilder: (child, a) => ScaleTransition(
              scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack),
              child: child,
            ),
            child: busy
                ? const SizedBox(
                    key: ValueKey('busy'),
                    width: 96,
                    height: 36,
                    child: Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.2, color: FajrColors.goldDeep),
                      ),
                    ),
                  )
                : s.attended
                    ? _attendedChip(key: const ValueKey('done'))
                    : _attendButton(key: const ValueKey('todo')),
          ),
        ],
      ),
    );
  }

  Widget _attendButton({Key? key}) {
    return SizedBox(
      key: key,
      height: 36,
      child: OutlinedButton.icon(
        onPressed: onAttend,
        style: OutlinedButton.styleFrom(
          // The app theme gives outlined buttons an infinite minimum width
          // (full-width form buttons); inside this row that cannot be laid
          // out and the whole row renders blank.
          minimumSize: const Size(0, 36),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          foregroundColor: FajrColors.goldDeep,
          side: const BorderSide(color: FajrColors.goldDeep, width: 1.3),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          padding: const EdgeInsets.symmetric(horizontal: 12),
        ),
        icon: const Icon(Icons.wb_twilight_rounded, size: 17),
        label: const Text('حضر الفجر',
            style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12.5,
                fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _attendedChip({Key? key}) {
    return Material(
      key: key,
      color: FajrColors.attended,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onUndo,
        child: const SizedBox(
          height: 36,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.check_circle_rounded, size: 17, color: Colors.white),
                SizedBox(width: 6),
                Text('حضر',
                    style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: Colors.white)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
