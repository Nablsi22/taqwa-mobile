import 'package:flutter/material.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/utils/record_date.dart';
import '../../data/fajr_api.dart';
import '../../data/fajr_models.dart';
import 'fajr_ui.dart';

/// «سجل الفجر» — every Fajr a student attended: a summary of the current
/// course, the last four weeks at a glance, then each day, course by course
/// (current course first). Loads itself; used as a tab of the student's
/// page and inside the sheet opened from «فرسان الفجر».
class FajrHistoryView extends StatefulWidget {
  const FajrHistoryView({
    super.key,
    required this.studentId,
    this.scrollController,
    this.header,
    this.footer,
  });

  final String studentId;
  final ScrollController? scrollController;

  /// Shown before the summary, edge to edge (e.g. «من أجواء الفجر»).
  final Widget? header;

  /// Shown after the list (e.g. the developer credit on the student page).
  final Widget? footer;

  @override
  State<FajrHistoryView> createState() => _FajrHistoryViewState();
}

class _FajrHistoryViewState extends State<FajrHistoryView> {
  final _api = FajrApi(ApiClient.instance);
  FajrHistory? _history;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _history == null;
      _error = null;
    });
    try {
      final h = await _api.getHistory(widget.studentId);
      if (!mounted) return;
      setState(() {
        _history = h;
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

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: FajrColors.indigo),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontFamily: 'Cairo')),
              const SizedBox(height: 10),
              TextButton(
                onPressed: _load,
                child: const Text('إعادة المحاولة',
                    style: TextStyle(fontFamily: 'Cairo')),
              ),
            ],
          ),
        ),
      );
    }

    final h = _history!;
    final current = h.courses.where((c) => c.isActive).firstOrNull;

    return RefreshIndicator(
      color: FajrColors.indigo,
      onRefresh: _load,
      child: ListView(
        controller: widget.scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(0, 16, 0, 24),
        children: [
          ?widget.header,
          for (final w in _body(h, current))
            Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: w),
        ],
      ),
    );
  }

  List<Widget> _body(FajrHistory h, FajrCourseHistory? current) {
    return [
          _summary(h, current),
          const SizedBox(height: 14),
          if (current != null) ...[
            _lastFourWeeks(current),
            const SizedBox(height: 14),
          ],
          if (h.total == 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Column(
                children: [
                  Icon(Icons.nightlight_round,
                      size: 40, color: Colors.grey.shade300),
                  const SizedBox(height: 8),
                  Text(
                    'لم يُسجَّل له حضور فجر بعد',
                    style: TextStyle(
                        fontFamily: 'Cairo', color: Colors.grey.shade600),
                  ),
                ],
              ),
            )
          else
            for (final c in h.courses)
              if (c.count > 0) _course(c),
          ?widget.footer,
    ];
  }

  Widget _summary(FajrHistory h, FajrCourseHistory? current) {
    final count = current?.count ?? 0;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        gradient: FajrColors.sky,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: FajrColors.gold.withValues(alpha: 0.15),
              border: Border.all(color: FajrColors.gold, width: 1.5),
            ),
            child: Text(
              '$count',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: FajrColors.gold,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  current == null
                      ? 'لا توجد دورة حالية'
                      : 'فجر في «${current.nameAr}»',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '+${current?.points ?? 0} نقطة من فرسان الفجر',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    color: FajrColors.gold,
                  ),
                ),
                if (h.total != count)
                  Text(
                    'المجموع في كل الدورات: ${h.total}',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      color: Colors.white60,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The last 28 days as a strip of cells, today last; a gold cell is a
  /// Fajr attended.
  Widget _lastFourWeeks(FajrCourseHistory current) {
    final attended = current.days.map((d) => d.date).toSet();
    final today = RecordDate.today();
    final days = List.generate(
        28, (i) => today.subtract(Duration(days: 27 - i)));
    final inWindow = days.where((d) => attended.contains(RecordDate.toApi(d)));

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'آخر أربعة أسابيع',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: FajrColors.night,
                ),
              ),
              const Spacer(),
              Text(
                '${inWindow.length} من 28 يوماً',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  color: Colors.grey.shade600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
            children: [
              for (final d in days)
                _dayCell(d, attended.contains(RecordDate.toApi(d)),
                    RecordDate.isToday(d)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _dayCell(DateTime d, bool on, bool today) {
    return Tooltip(
      message: RecordDate.formatArabic(d),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? FajrColors.gold : FajrColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: today
              ? Border.all(color: FajrColors.indigo, width: 1.5)
              : null,
        ),
        child: Text(
          '${d.day}',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 11.5,
            fontWeight: on ? FontWeight.bold : FontWeight.normal,
            color: on ? FajrColors.night : Colors.grey.shade500,
          ),
        ),
      ),
    );
  }

  Widget _course(FajrCourseHistory c) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 18,
                  decoration: BoxDecoration(
                    color: c.isActive ? FajrColors.goldDeep : Colors.grey,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    c.isActive ? '${c.nameAr} (الحالية)' : c.nameAr,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: FajrColors.night,
                    ),
                  ),
                ),
                Text(
                  '${c.count} فجر · ${c.points} نقطة',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              children: [
                for (var i = 0; i < c.days.length; i++) ...[
                  if (i > 0)
                    Divider(height: 1, color: Colors.grey.shade100),
                  _dayRow(c.days[i]),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _dayRow(FajrDay day) {
    final d = day.day;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          const Icon(Icons.wb_twilight_rounded,
              size: 18, color: FajrColors.goldDeep),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              d == null ? day.date : RecordDate.formatArabic(d),
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: FajrColors.night,
              ),
            ),
          ),
          if (day.recordedBy != null)
            Text(
              'سجّله ${day.recordedBy}',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11,
                color: Colors.grey.shade500,
              ),
            ),
        ],
      ),
    );
  }
}

/// Opens «سجل الفجر» for one student as a bottom sheet.
Future<void> showFajrHistorySheet(
  BuildContext context, {
  required String studentId,
  required String studentName,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: FajrColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        builder: (ctx, controller) => Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Row(
                children: [
                  const Icon(Icons.nightlight_round,
                      color: FajrColors.goldDeep, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'سجل الفجر — $studentName',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: FajrColors.night,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: FajrHistoryView(
                studentId: studentId,
                scrollController: controller,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
