import 'package:flutter/material.dart';

import '../../data/hub_api.dart';
import '../../data/hub_models.dart';
import '../../domain/damascus_clock.dart';
import '../widgets/hub_ui.dart';

const List<String> _hijriMonths = [
  'محرم',
  'صفر',
  'ربيع الأول',
  'ربيع الآخر',
  'جمادى الأولى',
  'جمادى الآخرة',
  'رجب',
  'شعبان',
  'رمضان',
  'شوال',
  'ذو القعدة',
  'ذو الحجة',
];

/// Admin: what the student page shows about time, corrected without a new
/// app — Syria's month starts, prayer-time minutes, the ministry's printed
/// days — plus the mosque's tasbih goal and the student app's newest build.
class HubSettingsScreen extends StatefulWidget {
  const HubSettingsScreen({super.key});

  @override
  State<HubSettingsScreen> createState() => _HubSettingsScreenState();
}

class _HubSettingsScreenState extends State<HubSettingsScreen> {
  final _api = HubApi();

  bool _loading = true;
  bool _saving = false;
  String? _error;

  Map<String, dynamic> _preview = const {};
  List<Map<String, dynamic>> _overrides = [];
  Map<String, int> _adjust = {};
  Map<String, Map<String, String>> _official = {};
  int _offset = 180;

  final _goal = TextEditingController();
  final _build = TextEditingController();
  final _url = TextEditingController();
  final _note = TextEditingController();
  final _paste = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _goal.dispose();
    _build.dispose();
    _url.dispose();
    _note.dispose();
    _paste.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await _api.settings();
      if (!mounted) return;
      _apply(r);
      setState(() => _loading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  void _apply(Map<String, dynamic> r) {
    final s = r['settings'] is Map
        ? Map<String, dynamic>.from(r['settings'] as Map)
        : <String, dynamic>{};
    _preview = r['preview'] is Map
        ? Map<String, dynamic>.from(r['preview'] as Map)
        : <String, dynamic>{};
    _overrides = [
      for (final o in (s['hijriOverrides'] is List ? s['hijriOverrides'] as List : const []))
        if (o is Map) Map<String, dynamic>.from(o),
    ];
    final adj = s['prayerAdjustMinutes'];
    _adjust = {
      if (adj is Map)
        for (final e in adj.entries)
          if (e.value is num) e.key.toString(): (e.value as num).toInt(),
    };
    final off = s['officialTimes'];
    _official = {
      if (off is Map)
        for (final e in off.entries)
          if (e.value is Map)
            e.key.toString(): {
              for (final t in (e.value as Map).entries)
                t.key.toString(): t.value.toString(),
            },
    };
    _offset = (s['utcOffsetMinutes'] as num?)?.toInt() ?? 180;
    _goal.text = '${(s['dhikrDailyGoal'] as num?)?.toInt() ?? 10000}';
    _build.text = s['latestStudentBuild'] == null ? '' : '${s['latestStudentBuild']}';
    _url.text = s['updateUrl']?.toString() ?? '';
    _note.text = s['updateNote']?.toString() ?? '';
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final body = <String, dynamic>{
      'hijriOverrides': _overrides,
      'prayerAdjustMinutes': _adjust,
      'officialTimes': _official,
      'utcOffsetMinutes': _offset,
      'dhikrDailyGoal': int.tryParse(_goal.text.trim()) ?? 10000,
      'latestStudentBuild': int.tryParse(_build.text.trim()),
      'updateUrl': _url.text.trim().isEmpty ? null : _url.text.trim(),
      'updateNote': _note.text.trim().isEmpty ? null : _note.text.trim(),
    };
    try {
      final r = await _api.saveSettings(body);
      if (!mounted) return;
      setState(() {
        _apply(r);
        _saving = false;
      });
      _toast('حُفظت الإعدادات، وتظهر للطلاب خلال دقيقة.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(e.toString());
    }
  }

  void _toast(String t) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(t, textDirection: TextDirection.rtl, style: const TextStyle(fontFamily: 'Cairo')),
      ));
  }

  // ── Hijri month starts ──

  String _monthName(int m) => (m >= 1 && m <= 12) ? _hijriMonths[m - 1] : '$m';

  Future<void> _addOverride({int? year, int? month, String? start}) async {
    final hijri = HijriDate.fromJson(_preview['hijri']);
    var y = year ?? hijri?.year ?? 1448;
    var m = month ?? hijri?.month ?? 1;
    var day = start != null ? DamascusClock.parseIso(start) : DamascusClock.parseIso(DamascusClock.today());
    var confirmed = true;
    final yearCtrl = TextEditingController(text: '$y');

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (ctx, setD) => AlertDialog(
            title: const Text('بداية شهر هجري في سوريا',
                style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<int>(
                    initialValue: m,
                    decoration: const InputDecoration(labelText: 'الشهر'),
                    items: [
                      for (var i = 1; i <= 12; i++)
                        DropdownMenuItem(
                          value: i,
                          child: Text(_monthName(i), style: const TextStyle(fontFamily: 'Cairo')),
                        ),
                    ],
                    onChanged: (v) => setD(() => m = v ?? m),
                  ),
                  TextField(
                    controller: yearCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'السنة الهجرية'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: DateTime(day.year, day.month, day.day),
                        firstDate: DateTime(2025, 1, 1),
                        lastDate: DateTime(2038, 12, 31),
                        helpText: 'اليوم الأول من الشهر',
                      );
                      if (picked != null) {
                        setD(() => day = DateTime.utc(picked.year, picked.month, picked.day));
                      }
                    },
                    icon: const Icon(Icons.event_rounded),
                    label: Text(
                      'أول يوم: ${gregorianLabel(day)}',
                      style: const TextStyle(fontFamily: 'Cairo'),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: confirmed,
                    onChanged: (v) => setD(() => confirmed = v),
                    title: const Text('معلن رسمياً في سوريا',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 14)),
                    subtitle: const Text('يظهر للطلاب «معتمد» بدل «أم القرى»',
                        style: TextStyle(fontFamily: 'Cairo', fontSize: 12)),
                  ),
                  const Text(
                    'يقبل الخادم تاريخاً لا يبعد أكثر من ثلاثة أيام عن تقويم أم القرى.',
                    style: hubMuted,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('إضافة', style: TextStyle(fontFamily: 'Cairo')),
              ),
            ],
          ),
        ),
      ),
    );
    y = int.tryParse(yearCtrl.text.trim()) ?? y;
    yearCtrl.dispose();
    if (ok != true || !mounted) return;
    setState(() {
      _overrides.removeWhere((o) => o['year'] == y && o['month'] == m);
      _overrides.add({
        'year': y,
        'month': m,
        'start': DamascusClock.iso(day),
        'confirmed': confirmed,
      });
    });
  }

  // ── Official timetable ──

  void _importPasted() {
    final rows = <String, Map<String, String>>{};
    final bad = <int>[];
    final lines = _paste.text.split(RegExp(r'[\r\n]+'));
    final time = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty || line.startsWith('date')) continue;
      final p = line.split(RegExp(r'[,\t;]')).map((e) => e.trim()).toList();
      if (p.length < 7 ||
          !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(p[0]) ||
          !p.sublist(1, 7).every(time.hasMatch)) {
        bad.add(i + 1);
        continue;
      }
      rows[p[0]] = {
        for (var k = 0; k < prayerKeys.length; k++) prayerKeys[k]: p[k + 1],
      };
    }
    setState(() {
      _official.addAll(rows);
      if (bad.isEmpty) _paste.clear();
    });
    _toast(bad.isEmpty
        ? 'أُضيف ${rows.length} يوماً — اضغط «حفظ» لاعتمادها'
        : 'أُضيف ${rows.length} يوماً، وتعذّر فهم الأسطر: ${bad.take(8).join('، ')}');
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: HubColors.sand,
        appBar: AppBar(
          title: const Text(
            'التقويم ومواقيت الصلاة',
            style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
          ),
          backgroundColor: HubColors.dome,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        bottomNavigationBar: _loading || _error != null
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                  child: SizedBox(
                    height: 50,
                    child: FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      style: FilledButton.styleFrom(
                        backgroundColor: HubColors.dome,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.save_rounded),
                      label: const Text('حفظ',
                          style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 15)),
                    ),
                  ),
                ),
              ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: HubColors.dome))
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error!, style: hubBody, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: _load,
                            child: const Text('إعادة المحاولة', style: TextStyle(fontFamily: 'Cairo')),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.only(top: 12, bottom: 24),
                    children: [
                      _previewCard(),
                      _hijriCard(),
                      _adjustCard(),
                      _officialCard(),
                      _otherCard(),
                    ],
                  ),
      ),
    );
  }

  Widget _previewCard() {
    final h = HijriDate.fromJson(_preview['hijri']);
    final plain = HijriDate.fromJson(_preview['hijriUmmAlQura']);
    final day = _preview['day'] is Map
        ? CalendarDay.fromJson(Map<String, dynamic>.from(_preview['day'] as Map))
        : null;
    final ramadan = RamadanInfo.fromJson(_preview['ramadan']);
    return HubCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('ما يراه الطلاب اليوم', style: hubTitle),
          const SizedBox(height: 6),
          Text('اليوم: ${_preview['today'] ?? ''}', style: hubBody),
          if (h != null)
            Text(
              'الهجري: ${h.label}${h.adjusted ? (h.confirmed ? ' — معتمد' : ' — معدّل') : ' — أم القرى'}',
              style: hubBody.copyWith(fontWeight: FontWeight.bold, color: HubColors.goldDeep),
            ),
          if (plain != null && h != null && plain.day != h.day)
            Text('تقويم أم القرى وحده: ${plain.label}', style: hubMuted),
          if (day != null) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 10,
              runSpacing: 4,
              children: [
                for (final k in prayerKeys)
                  Text('${prayerNamesAr[k]} ${day.prayers[k]}', style: hubMuted.copyWith(color: HubColors.ink)),
              ],
            ),
            Text(day.official ? 'المصدر: جدول الوزارة' : 'المصدر: الحساب', style: hubMuted),
          ],
          if (ramadan != null)
            Text(
              'رمضان ${ramadan.hijriYear}: ${ramadan.start}${ramadan.confirmed ? ' (معتمد)' : ' (متوقع)'}',
              style: hubMuted,
            ),
        ],
      ),
    );
  }

  Widget _hijriCard() {
    final h = HijriDate.fromJson(_preview['hijri']);
    final computed = _preview['currentMonthComputedStart']?.toString();
    final sorted = [..._overrides]
      ..sort((a, b) => '${b['start']}'.compareTo('${a['start']}'));
    return HubCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('بداية الشهر الهجري في سوريا', style: hubTitle),
          const SizedBox(height: 4),
          const Text(
            'تبدأ الشهور في سوريا برؤية الهلال. إذا أُعلن أن الشهر بدأ في يوم غير ما '
            'يحسبه تقويم أم القرى، أضِف بدايته هنا ليظهر التاريخ الصحيح لكل الطلاب.',
            style: hubMuted,
          ),
          if (h != null && computed != null) ...[
            const SizedBox(height: 10),
            Text(
              'الشهر الحالي: ${h.monthName} ${h.year} — يبدأ حسب أم القرى ${gregorianLabel(DamascusClock.parseIso(computed))}',
              style: hubBody,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final shift in [-1, 0, 1])
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                    onPressed: () => _addOverride(
                      year: h.year,
                      month: h.month,
                      start: DamascusClock.iso(
                        DamascusClock.parseIso(computed).add(Duration(days: shift)),
                      ),
                    ),
                    child: Text(
                      shift == 0
                          ? 'اعتماد يوم أم القرى'
                          : shift > 0
                              ? 'بدأ بعده بيوم'
                              : 'بدأ قبله بيوم',
                      style: const TextStyle(fontFamily: 'Cairo', fontSize: 12.5),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          for (final o in sorted)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(
                o['confirmed'] == true ? Icons.verified_rounded : Icons.edit_calendar_rounded,
                color: o['confirmed'] == true ? HubColors.emerald : HubColors.muted,
              ),
              title: Text(
                '${_monthName((o['month'] as num?)?.toInt() ?? 0)} ${o['year']}',
                style: hubBody.copyWith(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                'أول يوم: ${o['start'] is String ? gregorianLabel(DamascusClock.parseIso(o['start'] as String)) : ''}',
                style: hubMuted,
              ),
              trailing: IconButton(
                tooltip: 'حذف',
                icon: const Icon(Icons.delete_outline_rounded, color: HubColors.rose),
                onPressed: () => setState(() => _overrides.remove(o)),
              ),
            ),
          TextButton.icon(
            onPressed: () => _addOverride(),
            icon: const Icon(Icons.add_rounded),
            label: const Text('إضافة بداية شهر آخر', style: TextStyle(fontFamily: 'Cairo')),
          ),
        ],
      ),
    );
  }

  Widget _adjustCard() {
    return HubCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('تعديل المواقيت بالدقائق', style: hubTitle),
          const SizedBox(height: 4),
          const Text(
            'اتركها صفراً ما دامت المواقيت مطابقة لتقويم وزارة الأوقاف. يُضاف التعديل '
            'إلى كل الأيام المحسوبة (لا إلى أيام الجدول الرسمي).',
            style: hubMuted,
          ),
          const SizedBox(height: 8),
          for (final k in prayerKeys)
            Row(
              children: [
                Expanded(child: Text(prayerNamesAr[k]!, style: hubBody)),
                IconButton(
                  onPressed: (_adjust[k] ?? 0) <= -10
                      ? null
                      : () => setState(() => _adjust[k] = (_adjust[k] ?? 0) - 1),
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                ),
                SizedBox(
                  width: 44,
                  child: Text(
                    '${_adjust[k] ?? 0}',
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.ltr,
                    style: hubBody.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  onPressed: (_adjust[k] ?? 0) >= 10
                      ? null
                      : () => setState(() => _adjust[k] = (_adjust[k] ?? 0) + 1),
                  icon: const Icon(Icons.add_circle_outline_rounded),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _officialCard() {
    final days = _official.keys.toList()..sort();
    return HubCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('أيام من جدول الوزارة (اختياري)', style: hubTitle),
          const SizedBox(height: 4),
          const Text(
            'لنقل أيام الإمساكية الرسمية كما هي. الصق سطراً لكل يوم:\n'
            'التاريخ،الفجر،الشروق،الظهر،العصر،المغرب،العشاء — مثل:\n'
            '2027-02-08,05:12,06:35,12:45,15:57,18:42,19:59',
            style: hubMuted,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _paste,
            minLines: 3,
            maxLines: 8,
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
            decoration: InputDecoration(
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              hintText: '2027-02-08,05:12,06:35,12:45,15:57,18:42,19:59',
              hintTextDirection: TextDirection.ltr,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              FilledButton.tonal(
                onPressed: _importPasted,
                child: const Text('إضافة الأسطر', style: TextStyle(fontFamily: 'Cairo')),
              ),
              const Spacer(),
              if (days.isNotEmpty)
                TextButton(
                  onPressed: () => setState(() => _official.clear()),
                  child: const Text('مسح الجدول', style: TextStyle(fontFamily: 'Cairo', color: HubColors.rose)),
                ),
            ],
          ),
          Text(
            days.isEmpty
                ? 'لا أيام رسمية محفوظة — تُحسب كل المواقيت.'
                : '${days.length} يوماً: من ${days.first} إلى ${days.last}',
            style: hubMuted,
          ),
        ],
      ),
    );
  }

  Widget _otherCard() {
    return HubCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('إعدادات أخرى', style: hubTitle),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            initialValue: _offset == 120 ? 120 : 180,
            decoration: const InputDecoration(labelText: 'توقيت سوريا'),
            items: const [
              DropdownMenuItem(value: 180, child: Text('غرينتش +3 (المعمول به منذ تشرين الأول 2022)', style: TextStyle(fontFamily: 'Cairo', fontSize: 13))),
              DropdownMenuItem(value: 120, child: Text('غرينتش +2', style: TextStyle(fontFamily: 'Cairo', fontSize: 13))),
            ],
            onChanged: (v) => setState(() => _offset = v ?? 180),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _goal,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'هدف «ورد المسجد» اليومي (عدد التسبيحات)'),
          ),
          const SizedBox(height: 16),
          const Text('تحديث تطبيق الطلاب', style: hubTitle),
          const Text(
            'إذا كان رقم الإصدار هنا أكبر من إصدار التطبيق على هاتف الطالب، تظهر له بطاقة «تحديث جديد».',
            style: hubMuted,
          ),
          TextField(
            controller: _build,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'أحدث رقم إصدار (الرقم بعد + في الإصدار)'),
          ),
          TextField(
            controller: _url,
            keyboardType: TextInputType.url,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(labelText: 'رابط التنزيل (اختياري)'),
          ),
          TextField(
            controller: _note,
            decoration: const InputDecoration(labelText: 'رسالة التحديث (اختياري)'),
          ),
        ],
      ),
    );
  }
}
