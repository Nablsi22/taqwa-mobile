import 'package:flutter/material.dart';

import '../../data/calendar_repository.dart';
import '../../data/hub_models.dart';
import '../../domain/damascus_clock.dart';
import '../widgets/hub_cards.dart' show prayerIcons;
import '../widgets/hub_ui.dart';

/// «الروزنامة» — a month at a time: each day's Hijri date, the days worth
/// marking, and the prayer times of Damascus for any day.
class HubCalendarScreen extends StatefulWidget {
  const HubCalendarScreen({super.key, this.initial});

  /// What the student page already has (used while a month loads, and
  /// offline).
  final CalendarData? initial;

  @override
  State<HubCalendarScreen> createState() => _HubCalendarScreenState();
}

class _HubCalendarScreenState extends State<HubCalendarScreen> {
  late int _year;
  late int _month;
  late String _selected;
  late final String _today;
  final Map<String, CalendarData> _months = {};
  bool _loading = false;
  String? _error;

  /// Saturday first, as Syrian calendars are printed.
  static const _weekHeads = ['سبت', 'أحد', 'اثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة'];

  String get _key => '$_year-$_month';

  @override
  void initState() {
    super.initState();
    final now = DamascusClock.now();
    _year = now.year;
    _month = now.month;
    _today = DamascusClock.iso(now);
    _selected = _today;
    _load();
  }

  Future<void> _load() async {
    final key = _key;
    if (_months.containsKey(key)) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await CalendarRepository.instance.month(_year, _month);
      if (!mounted) return;
      setState(() {
        _months[key] = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  void _shift(int delta) {
    var m = _month + delta;
    var y = _year;
    if (m < 1) {
      m = 12;
      y--;
    } else if (m > 12) {
      m = 1;
      y++;
    }
    setState(() {
      _year = y;
      _month = m;
      _selected = DamascusClock.iso(DateTime.utc(y, m, 1));
      if (_today.startsWith('${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}')) {
        _selected = _today;
      }
    });
    _load();
  }

  CalendarDay? _day(String iso) =>
      _months[_key]?.dayOf(iso) ?? widget.initial?.dayOf(iso);

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: HubColors.sand,
        appBar: AppBar(
          title: const Text(
            'الروزنامة ومواقيت الصلاة',
            style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
          ),
          backgroundColor: HubColors.dome,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        body: ListView(
          padding: const EdgeInsets.only(top: 12, bottom: 30),
          children: [
            _monthCard(),
            _selectedDayCard(),
          ],
        ),
      ),
    );
  }

  Widget _monthCard() {
    final first = DateTime.utc(_year, _month, 1);
    final daysInMonth = DateTime.utc(_year, _month + 1, 1).difference(first).inDays;
    final lead = (first.weekday + 1) % 7; // Saturday = 0
    final firstH = _day(DamascusClock.iso(first))?.hijri;
    final lastH = _day(DamascusClock.iso(DateTime.utc(_year, _month, daysInMonth)))?.hijri;
    String hijriSpan = '';
    if (firstH != null && lastH != null) {
      hijriSpan = firstH.month == lastH.month
          ? '${firstH.monthName} ${firstH.year} هـ'
          : firstH.year == lastH.year
              ? '${firstH.monthName} – ${lastH.monthName} ${lastH.year} هـ'
              : '${firstH.monthName} ${firstH.year} – ${lastH.monthName} ${lastH.year} هـ';
    }

    return HubCard(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 14),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'الشهر السابق',
                onPressed: () => _shift(-1),
                icon: const Icon(Icons.chevron_right_rounded, color: HubColors.dome),
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      '${gregorianMonthsSy[_month - 1]} ${gregorianMonthsAr[_month - 1]} $_year',
                      textAlign: TextAlign.center,
                      style: hubTitle,
                    ),
                    if (hijriSpan.isNotEmpty)
                      Text(
                        hijriSpan,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: HubColors.goldDeep,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'الشهر التالي',
                onPressed: () => _shift(1),
                icon: const Icon(Icons.chevron_left_rounded, color: HubColors.dome),
              ),
            ],
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: LinearProgressIndicator(minHeight: 2, color: HubColors.gold),
            ),
          if (_error != null && !_months.containsKey(_key))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  const Icon(Icons.cloud_off_rounded, size: 18, color: HubColors.rose),
                  const SizedBox(width: 6),
                  Expanded(child: Text(_error!, style: hubMuted)),
                  TextButton(
                    onPressed: () {
                      _months.remove(_key);
                      _load();
                    },
                    child: const Text('إعادة', style: TextStyle(fontFamily: 'Cairo')),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Center(
                    child: Text(
                      _weekHeads[i],
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: i == 6 ? HubColors.emerald : HubColors.muted,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          for (var row = 0; row * 7 < lead + daysInMonth; row++)
            Row(
              children: [
                for (var col = 0; col < 7; col++)
                  Expanded(child: _cell(row * 7 + col - lead + 1, daysInMonth, col == 6)),
              ],
            ),
        ],
      ),
    );
  }

  Widget _cell(int dayNumber, int daysInMonth, bool friday) {
    if (dayNumber < 1 || dayNumber > daysInMonth) {
      return const SizedBox(height: 52);
    }
    final iso = DamascusClock.iso(DateTime.utc(_year, _month, dayNumber));
    final d = _day(iso);
    final isToday = iso == _today;
    final isSelected = iso == _selected;
    final marked = d != null && d.occasions.isNotEmpty;

    return GestureDetector(
      onTap: () => setState(() => _selected = iso),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        height: 52,
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: isToday
              ? HubColors.dome
              : friday
                  ? HubColors.emeraldSoft.withValues(alpha: 0.6)
                  : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? HubColors.gold : Colors.transparent,
            width: 2,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '$dayNumber',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: isToday ? Colors.white : HubColors.ink,
                height: 1.1,
              ),
            ),
            if (d?.hijri != null)
              Text(
                '${d!.hijri!.day}',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: isToday ? const Color(0xFFF7DE8A) : HubColors.goldDeep,
                  height: 1.1,
                ),
              ),
            if (marked)
              Container(
                width: 5,
                height: 5,
                margin: const EdgeInsets.only(top: 2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isToday ? Colors.white : HubColors.rose,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _selectedDayCard() {
    final d = _day(_selected);
    final date = DamascusClock.parseIso(_selected);
    return Reveal(
      key: ValueKey(_selected),
      child: HubCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(gregorianLabel(date), style: hubTitle),
            if (d?.hijri != null)
              Text(
                d!.hijri!.label,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: HubColors.goldDeep,
                ),
              ),
            if (d != null && d.occasions.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final o in d.occasions)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                      decoration: BoxDecoration(
                        color: HubColors.roseSoft,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        o,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: HubColors.rose,
                        ),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            if (d == null)
              Text(
                _loading ? 'جارٍ التحميل…' : 'لا تتوفر مواقيت هذا اليوم الآن.',
                style: hubMuted,
              )
            else ...[
              for (final k in prayerKeys)
                if (k != 'sunrise')
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: HubColors.line)),
                  ),
                  child: Row(
                    children: [
                      Icon(prayerIcons[k], size: 19, color: HubColors.dome),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          k == 'dhuhr' && date.weekday == DateTime.friday
                              ? 'الظهر (الجمعة)'
                              : prayerNamesAr[k]!,
                          style: hubBody.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Text(
                        time12(d.prayers[k] ?? ''),
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: HubColors.ink,
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 44,
                        child: Text(
                          d.prayers[k] ?? '',
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.left,
                          style: hubMuted.copyWith(fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
