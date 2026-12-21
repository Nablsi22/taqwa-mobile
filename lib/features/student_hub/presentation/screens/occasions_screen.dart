import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/hub_api.dart';
import '../../data/hub_models.dart';
import '../../domain/damascus_clock.dart';
import '../widgets/hub_ui.dart';
import '../widgets/occasion_banner.dart';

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

String _monthName(int m) => (m >= 1 && m <= 12) ? _hijriMonths[m - 1] : '$m';

/// The server keeps a picture up to 700 KB.
const int _maxImageBytes = 700 * 1024;

String _uuid() {
  final r = math.Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

/// One occasion as the admin edits it.
class _Occ {
  _Occ({
    required this.id,
    required this.title,
    this.message = '',
    this.enabled = true,
    this.decor = 'NONE',
    this.palette = 'NIGHT',
    this.dateMode = 'HIJRI',
    this.fromMonth = 9,
    this.fromDay = 1,
    this.toMonth = 9,
    this.toDay = 30,
    this.from,
    this.to,
    this.imageVersion,
  });

  String id;
  String title;
  String message;
  bool enabled;
  String decor;
  String palette;
  String dateMode;
  int fromMonth;
  int fromDay;
  int toMonth;
  int toDay;
  String? from;
  String? to;
  int? imageVersion;

  factory _Occ.fromJson(Map<String, dynamic> j) {
    Map<String, dynamic> m(dynamic v) =>
        v is Map ? Map<String, dynamic>.from(v) : const {};
    int n(dynamic v, int f) => v is num ? v.toInt() : f;
    final hf = m(j['hijriFrom']);
    final ht = m(j['hijriTo']);
    final img = j['imageVersion'];
    return _Occ(
      id: (j['id'] ?? _uuid()).toString(),
      title: (j['title'] ?? '').toString(),
      message: (j['message'] ?? '').toString(),
      enabled: j['enabled'] != false,
      decor: (j['decor'] ?? 'NONE').toString(),
      palette: (j['palette'] ?? 'NIGHT').toString(),
      dateMode: j['dateMode'] == 'GREGORIAN' ? 'GREGORIAN' : 'HIJRI',
      fromMonth: n(hf['month'], 9),
      fromDay: n(hf['day'], 1),
      toMonth: n(ht['month'], 9),
      toDay: n(ht['day'], 30),
      from: j['from']?.toString(),
      to: j['to']?.toString(),
      imageVersion: img is num && img > 0 ? img.toInt() : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title.trim(),
        'message': message.trim().isEmpty ? null : message.trim(),
        'enabled': enabled,
        'decor': decor,
        'palette': palette,
        'dateMode': dateMode,
        if (dateMode == 'HIJRI') ...{
          'hijriFrom': {'month': fromMonth, 'day': fromDay},
          'hijriTo': {'month': toMonth, 'day': toDay},
        } else ...{
          'from': from,
          'to': to,
        },
      };

  _Occ copy() => _Occ.fromJson({...toJson(), 'imageVersion': imageVersion});

  HubOccasion preview() => previewOccasion(
        id: id,
        decor: decor,
        palette: palette,
        title: title,
        message: message,
        imageVersion: imageVersion,
      );

  String get whenLabel {
    if (dateMode == 'GREGORIAN') {
      if (from == null || to == null) return '';
      final a = gregorianLabel(DamascusClock.parseIso(from!));
      if (from == to) return 'يوم $a';
      return 'من $a إلى ${gregorianLabel(DamascusClock.parseIso(to!))}';
    }
    if (fromMonth == toMonth && fromDay == toDay) {
      return 'كل عام: $fromDay ${_monthName(fromMonth)}';
    }
    if (fromMonth == toMonth && fromDay < toDay) {
      return 'كل عام: من $fromDay إلى $toDay ${_monthName(fromMonth)}';
    }
    return 'كل عام: من $fromDay ${_monthName(fromMonth)} '
        'إلى $toDay ${_monthName(toMonth)}';
  }
}

/// Ready-made occasions: one tap, then adjust.
class _Template {
  const _Template(this.label, this.icon, this.build);
  final String label;
  final IconData icon;
  final _Occ Function() build;
}

final List<_Template> _templates = [
  _Template('رمضان', Icons.light_rounded, () => _Occ(
        id: _uuid(),
        title: 'رمضان كريم',
        message: 'أهلاً بشهر الصيام والقرآن، تقبّل الله منا ومنكم صالح الأعمال.',
        decor: 'RAMADAN',
        palette: 'NIGHT',
        fromMonth: 9, fromDay: 1, toMonth: 9, toDay: 30,
      )),
  _Template('العشر الأواخر', Icons.nights_stay_rounded, () => _Occ(
        id: _uuid(),
        title: 'العشر الأواخر من رمضان',
        message: 'ليالٍ مباركة، فاجتهدوا فيها بالقيام والقرآن والدعاء.',
        decor: 'RAMADAN',
        palette: 'VIOLET',
        fromMonth: 9, fromDay: 21, toMonth: 9, toDay: 30,
      )),
  _Template('عيد الفطر', Icons.celebration_rounded, () => _Occ(
        id: _uuid(),
        title: 'عيد فطر مبارك',
        message: 'تقبّل الله منا ومنكم، وكل عام وأنتم بخير.',
        decor: 'EID',
        palette: 'GOLD',
        fromMonth: 10, fromDay: 1, toMonth: 10, toDay: 3,
      )),
  _Template('يوم عرفة', Icons.terrain_rounded, () => _Occ(
        id: _uuid(),
        title: 'يوم عرفة',
        message: 'أكثروا فيه من الذكر والدعاء.',
        decor: 'STARS',
        palette: 'EMERALD',
        fromMonth: 12, fromDay: 9, toMonth: 12, toDay: 9,
      )),
  _Template('عيد الأضحى', Icons.celebration_rounded, () => _Occ(
        id: _uuid(),
        title: 'عيد أضحى مبارك',
        message: 'تقبّل الله منا ومنكم، وكل عام وأنتم بخير.',
        decor: 'EID',
        palette: 'EMERALD',
        fromMonth: 12, fromDay: 10, toMonth: 12, toDay: 13,
      )),
  _Template('رأس السنة الهجرية', Icons.nightlight_round, () => _Occ(
        id: _uuid(),
        title: 'عام هجري جديد',
        message: 'نسأل الله أن يجعله عام خير وبركة علينا وعليكم.',
        decor: 'HIJRI_YEAR',
        palette: 'NIGHT',
        fromMonth: 1, fromDay: 1, toMonth: 1, toDay: 3,
      )),
  _Template('مناسبة خاصة بتاريخ محدد', Icons.event_rounded, () {
    final today = DamascusClock.today();
    final end = DamascusClock.iso(
        DamascusClock.parseIso(today).add(const Duration(days: 2)));
    return _Occ(
      id: _uuid(),
      title: 'مبارك لطلاب الحلقة',
      decor: 'CELEBRATION',
      palette: 'GOLD',
      dateMode: 'GREGORIAN',
      from: today,
      to: end,
    );
  }),
];

/// Admin: greetings and decorations on the student's page, by date.
class OccasionsScreen extends StatefulWidget {
  const OccasionsScreen({super.key});

  @override
  State<OccasionsScreen> createState() => _OccasionsScreenState();
}

class _OccasionsScreenState extends State<OccasionsScreen> {
  final _api = HubApi();

  bool _loading = true;
  bool _saving = false;
  String? _error;
  List<_Occ> _list = [];
  String? _activeId;
  HijriDate? _hijri;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await _api.occasions();
      if (!mounted) return;
      setState(() {
        _apply(r);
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

  void _apply(Map<String, dynamic> r) {
    _list = [
      for (final o in (r['occasions'] is List ? r['occasions'] as List : const []))
        if (o is Map) _Occ.fromJson(Map<String, dynamic>.from(o)),
    ];
    _activeId = r['activeId']?.toString();
    _hijri = HijriDate.fromJson(r['hijri']);
  }

  /// Saves [next] (and a picture change for [imageFor]); on failure the
  /// screen keeps what the server has.
  Future<void> _persist(
    List<_Occ> next, {
    String? imageFor,
    Uint8List? newImage,
    bool removeImage = false,
    String? done,
  }) async {
    setState(() => _saving = true);
    try {
      var r = await _api.saveOccasions([for (final o in next) o.toJson()]);
      if (imageFor != null && newImage != null) {
        r = await _api.setOccasionImage(imageFor, newImage);
      } else if (imageFor != null && removeImage) {
        r = await _api.clearOccasionImage(imageFor);
      }
      if (!mounted) return;
      setState(() {
        _apply(r);
        _saving = false;
      });
      if (done != null) _toast(done);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(e.toString());
      _load();
    }
  }

  void _toast(String t) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(t,
            textDirection: TextDirection.rtl,
            style: const TextStyle(fontFamily: 'Cairo')),
      ));
  }

  Future<void> _add() async {
    final t = await showModalBottomSheet<_Template>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 12),
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('اختر قالباً ثم عدّله كما تريد', style: hubTitle),
              ),
              for (final tpl in _templates)
                ListTile(
                  leading: Icon(tpl.icon, color: HubColors.dome),
                  title: Text(tpl.label, style: const TextStyle(fontFamily: 'Cairo')),
                  onTap: () => Navigator.pop(ctx, tpl),
                ),
            ],
          ),
        ),
      ),
    );
    if (t == null || !mounted) return;
    await _edit(t.build(), isNew: true);
  }

  Future<void> _edit(_Occ o, {bool isNew = false}) async {
    final res = await Navigator.of(context).push<_EditResult>(
      MaterialPageRoute(
        builder: (_) => _OccasionEditor(initial: o.copy(), isNew: isNew),
      ),
    );
    if (res == null || !mounted) return;
    final next = [
      for (final x in _list) x.id == res.occ.id ? res.occ : x,
      if (isNew) res.occ,
    ];
    await _persist(
      next,
      imageFor: res.occ.id,
      newImage: res.newImage,
      removeImage: res.removeImage,
      done: 'حُفظت المناسبة، وتظهر للطلاب في موعدها خلال دقيقة.',
    );
  }

  Future<void> _toggle(_Occ o, bool on) async {
    final next = [
      for (final x in _list) x.id == o.id ? (x.copy()..enabled = on) : x,
    ];
    await _persist(next);
  }

  Future<void> _delete(_Occ o) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('حذف المناسبة',
              style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          content: Text('ستُحذف «${o.title}» وصورتها إن وُجدت.',
              style: const TextStyle(fontFamily: 'Cairo')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: HubColors.rose),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف', style: TextStyle(fontFamily: 'Cairo')),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    await _persist([for (final x in _list) if (x.id != o.id) x],
        done: 'حُذفت المناسبة');
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: HubColors.sand,
        appBar: AppBar(
          title: const Text('المناسبات والزينة',
              style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          backgroundColor: HubColors.dome,
          foregroundColor: Colors.white,
          elevation: 0,
          bottom: _saving
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(3),
                  child: LinearProgressIndicator(minHeight: 3, color: HubColors.gold),
                )
              : null,
        ),
        floatingActionButton: _loading || _error != null
            ? null
            : FloatingActionButton.extended(
                onPressed: _saving ? null : _add,
                backgroundColor: HubColors.dome,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.add_rounded),
                label: const Text('إضافة مناسبة',
                    style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
              ),
        body: _loading
            ? const Center(child: CircularProgressIndicator(color: HubColors.dome))
            : _error != null
                ? _errorView()
                : RefreshIndicator(
                    color: HubColors.dome,
                    onRefresh: _load,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(0, 16, 0, 96),
                      children: [
                        _intro(),
                        if (_list.isEmpty) _empty(),
                        for (final o in _list) _item(o),
                      ],
                    ),
                  ),
      ),
    );
  }

  Widget _errorView() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_error!, textAlign: TextAlign.center, style: hubBody),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _load,
              child: const Text('إعادة المحاولة', style: TextStyle(fontFamily: 'Cairo')),
            ),
          ]),
        ),
      );

  Widget _intro() {
    final h = _hijri;
    return HubCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.today_rounded, color: HubColors.dome, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                h == null ? 'اليوم' : 'اليوم: ${h.day} ${h.monthName} ${h.year} هـ',
                style: hubTitle,
              ),
            ),
          ]),
          const SizedBox(height: 6),
          const Text(
            'تظهر المناسبة للطلاب أعلى صفحة «يومي» طوال أيامها، ثم تختفي وحدها. '
            'المناسبات الهجرية تتكرر كل عام وتتبع بداية الشهر المعتمدة في '
            '«التقويم ومواقيت الصلاة». إذا اجتمعت مناسبتان في يوم واحد، تظهر الأقصر مدة.',
            style: hubMuted,
          ),
        ],
      ),
    );
  }

  Widget _empty() => const Padding(
        padding: EdgeInsets.fromLTRB(24, 40, 24, 0),
        child: Column(children: [
          Icon(Icons.celebration_outlined, size: 56, color: HubColors.muted),
          SizedBox(height: 10),
          Text('لا توجد مناسبات بعد', style: hubTitle),
          SizedBox(height: 4),
          Text('اضغط «إضافة مناسبة» واختر رمضان أو العيد أو مناسبة خاصة.',
              textAlign: TextAlign.center, style: hubMuted),
        ]),
      );

  Widget _item(_Occ o) {
    final live = o.id == _activeId;
    final (String label, Color color) = live
        ? ('تظهر للطلاب الآن', HubColors.emerald)
        : o.enabled
            ? ('تظهر في موعدها', HubColors.sky)
            : ('متوقفة', HubColors.muted);
    return HubCard(
      padding: const EdgeInsets.fromLTRB(0, 0, 0, 6),
      onTap: _saving ? null : () => _edit(o),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Opacity(
            opacity: o.enabled ? 1 : 0.55,
            child: OccasionBanner(
              occasion: o.preview(),
              margin: const EdgeInsets.fromLTRB(8, 8, 8, 4),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 4, 0),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(o.whenLabel, style: hubBody),
                      const SizedBox(height: 2),
                      Row(children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 6),
                        Text(label,
                            style: TextStyle(
                                fontFamily: 'Cairo', fontSize: 12, color: color,
                                fontWeight: FontWeight.w600)),
                      ]),
                    ],
                  ),
                ),
                Switch(
                  value: o.enabled,
                  activeTrackColor: HubColors.emerald,
                  onChanged: _saving ? null : (v) => _toggle(o, v),
                ),
                PopupMenuButton<String>(
                  enabled: !_saving,
                  onSelected: (v) => v == 'edit' ? _edit(o) : _delete(o),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'edit',
                      child: Text('تعديل', style: TextStyle(fontFamily: 'Cairo')),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text('حذف',
                          style: TextStyle(fontFamily: 'Cairo', color: HubColors.rose)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EditResult {
  const _EditResult(this.occ, {this.newImage, this.removeImage = false});
  final _Occ occ;
  final Uint8List? newImage;
  final bool removeImage;
}

class _OccasionEditor extends StatefulWidget {
  const _OccasionEditor({required this.initial, required this.isNew});

  final _Occ initial;
  final bool isNew;

  @override
  State<_OccasionEditor> createState() => _OccasionEditorState();
}

class _OccasionEditorState extends State<_OccasionEditor> {
  late final _Occ _o = widget.initial;
  late final _title = TextEditingController(text: _o.title);
  late final _message = TextEditingController(text: _o.message);
  Uint8List? _newImage;
  bool _removeImage = false;
  bool _picking = false;

  @override
  void dispose() {
    _title.dispose();
    _message.dispose();
    super.dispose();
  }

  bool get _hasImage => _newImage != null || (!_removeImage && _o.imageVersion != null);

  void _toast(String t) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(t,
            textDirection: TextDirection.rtl,
            style: const TextStyle(fontFamily: 'Cairo')),
      ));
  }

  Future<void> _pickImage() async {
    setState(() => _picking = true);
    try {
      final f = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 78,
      );
      if (f == null) return;
      final bytes = await f.readAsBytes();
      if (bytes.length > _maxImageBytes) {
        _toast('الصورة كبيرة جداً، اختر صورة أصغر');
        return;
      }
      if (mounted) {
        setState(() {
          _newImage = bytes;
          _removeImage = false;
        });
      }
    } catch (_) {
      _toast('تعذّر فتح الصورة');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _pickDay(bool start) async {
    final cur = (start ? _o.from : _o.to) ?? DamascusClock.today();
    final d = DamascusClock.parseIso(cur);
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(d.year, d.month, d.day),
      firstDate: DateTime(2025, 1, 1),
      lastDate: DateTime(2040, 12, 31),
      helpText: start ? 'أول يوم' : 'آخر يوم',
    );
    if (picked == null) return;
    final iso = DamascusClock.iso(DateTime.utc(picked.year, picked.month, picked.day));
    setState(() {
      if (start) {
        _o.from = iso;
        if (_o.to == null || _o.to!.compareTo(iso) < 0) _o.to = iso;
      } else {
        _o.to = iso;
        if (_o.from == null || _o.from!.compareTo(iso) > 0) _o.from = iso;
      }
    });
  }

  void _save() {
    _o.title = _title.text.trim();
    _o.message = _message.text.trim();
    if (_o.title.isEmpty) {
      _toast('اكتب عنوان المناسبة');
      return;
    }
    if (_o.dateMode == 'GREGORIAN') {
      final today = DamascusClock.today();
      _o.from ??= today;
      _o.to ??= _o.from;
    }
    Navigator.pop(
      context,
      _EditResult(_o, newImage: _newImage, removeImage: _removeImage && _newImage == null),
    );
  }

  @override
  Widget build(BuildContext context) {
    final preview = previewOccasion(
      id: _o.id,
      decor: _o.decor,
      palette: _o.palette,
      title: _title.text,
      message: _message.text,
      imageVersion: _removeImage ? null : _o.imageVersion,
    );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: HubColors.sand,
        appBar: AppBar(
          title: Text(widget.isNew ? 'مناسبة جديدة' : 'تعديل المناسبة',
              style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          backgroundColor: HubColors.dome,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: SizedBox(
              height: 50,
              child: FilledButton.icon(
                onPressed: _save,
                style: FilledButton.styleFrom(
                  backgroundColor: HubColors.dome,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                icon: const Icon(Icons.save_rounded),
                label: const Text('حفظ المناسبة',
                    style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold, fontSize: 15)),
              ),
            ),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.only(top: 14, bottom: 24),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('هكذا تظهر للطلاب', style: hubMuted),
            ),
            OccasionBanner(occasion: preview, imageBytes: _newImage),
            _section('النص', [
              TextField(
                controller: _title,
                maxLength: 60,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(fontFamily: 'Cairo'),
                decoration: const InputDecoration(labelText: 'العنوان', hintText: 'رمضان كريم'),
              ),
              TextField(
                controller: _message,
                maxLength: 300,
                minLines: 2,
                maxLines: 5,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(fontFamily: 'Cairo'),
                decoration: const InputDecoration(labelText: 'العبارة (اختيارية)'),
              ),
            ]),
            _section('الزينة', [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final e in occasionDecorNames.entries)
                    ChoiceChip(
                      selected: _o.decor == e.key,
                      onSelected: (_) => setState(() => _o.decor = e.key),
                      avatar: Icon(occasionDecorIcons[e.key], size: 18),
                      label: Text(e.value, style: const TextStyle(fontFamily: 'Cairo', fontSize: 13)),
                    ),
                ],
              ),
            ]),
            _section('الألوان', [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final e in OccasionPalette.all.entries) _swatch(e.key, e.value),
                ],
              ),
            ]),
            _section('الموعد', [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'HIJRI',
                    icon: Icon(Icons.nightlight_round),
                    label: Text('هجري، كل عام', style: TextStyle(fontFamily: 'Cairo')),
                  ),
                  ButtonSegment(
                    value: 'GREGORIAN',
                    icon: Icon(Icons.event_rounded),
                    label: Text('تواريخ محددة', style: TextStyle(fontFamily: 'Cairo')),
                  ),
                ],
                selected: {_o.dateMode},
                onSelectionChanged: (s) => setState(() {
                  _o.dateMode = s.first;
                  if (_o.dateMode == 'GREGORIAN') {
                    _o.from ??= DamascusClock.today();
                    _o.to ??= _o.from;
                  }
                }),
              ),
              const SizedBox(height: 12),
              if (_o.dateMode == 'HIJRI') ...[
                _hijriRow('من', _o.fromDay, _o.fromMonth, (d, m) {
                  _o.fromDay = d;
                  _o.fromMonth = m;
                }),
                const SizedBox(height: 10),
                _hijriRow('إلى', _o.toDay, _o.toMonth, (d, m) {
                  _o.toDay = d;
                  _o.toMonth = m;
                }),
                const SizedBox(height: 8),
                Text(_o.whenLabel, style: hubMuted),
              ] else ...[
                _dayButton('أول يوم', _o.from, () => _pickDay(true)),
                const SizedBox(height: 10),
                _dayButton('آخر يوم', _o.to, () => _pickDay(false)),
              ],
            ]),
            _section('صورة أو تصميم (اختياري)', [
              const Text('تظهر تحت العبارة بعرض البطاقة. الأفضل صورة عرضية.',
                  style: hubMuted),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                    onPressed: _picking ? null : _pickImage,
                    icon: _picking
                        ? const SizedBox(
                            width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.image_rounded),
                    label: Text(_hasImage ? 'تغيير الصورة' : 'اختيار صورة',
                        style: const TextStyle(fontFamily: 'Cairo')),
                  ),
                ),
                if (_hasImage) ...[
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      foregroundColor: HubColors.rose,
                    ),
                    onPressed: () => setState(() {
                      _newImage = null;
                      _removeImage = true;
                    }),
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: const Text('حذف', style: TextStyle(fontFamily: 'Cairo')),
                  ),
                ],
              ]),
            ]),
            _section('الحالة', [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _o.enabled,
                activeTrackColor: HubColors.emerald,
                onChanged: (v) => setState(() => _o.enabled = v),
                title: const Text('مفعّلة', style: TextStyle(fontFamily: 'Cairo')),
                subtitle: const Text('أوقفها لإخفائها دون حذفها',
                    style: TextStyle(fontFamily: 'Cairo', fontSize: 12)),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _section(String title, List<Widget> children) => HubCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: hubTitle),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      );

  Widget _swatch(String key, OccasionPalette p) {
    final on = _o.palette == key;
    return GestureDetector(
      onTap: () => setState(() => _o.palette = key),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(colors: p.colors),
            border: Border.all(
              color: on ? HubColors.gold : Colors.transparent,
              width: 3,
            ),
          ),
          child: on ? const Icon(Icons.check_rounded, color: Colors.white, size: 20) : null,
        ),
        const SizedBox(height: 4),
        Text(p.label, style: const TextStyle(fontFamily: 'Cairo', fontSize: 11)),
      ]),
    );
  }

  Widget _hijriRow(String label, int day, int month, void Function(int d, int m) onPick) {
    return Row(children: [
      SizedBox(width: 34, child: Text(label, style: hubBody)),
      SizedBox(
        width: 84,
        child: DropdownButtonFormField<int>(
          initialValue: day,
          isDense: true,
          decoration: const InputDecoration(labelText: 'اليوم'),
          items: [
            for (var i = 1; i <= 30; i++)
              DropdownMenuItem(value: i, child: Text('$i', style: const TextStyle(fontFamily: 'Cairo'))),
          ],
          onChanged: (v) => setState(() => onPick(v ?? day, month)),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: DropdownButtonFormField<int>(
          initialValue: month,
          isDense: true,
          decoration: const InputDecoration(labelText: 'الشهر'),
          items: [
            for (var i = 1; i <= 12; i++)
              DropdownMenuItem(
                value: i,
                child: Text(_monthName(i), style: const TextStyle(fontFamily: 'Cairo')),
              ),
          ],
          onChanged: (v) => setState(() => onPick(day, v ?? month)),
        ),
      ),
    ]);
  }

  Widget _dayButton(String label, String? iso, VoidCallback onTap) {
    final text = iso == null ? 'اختر' : gregorianLabel(DamascusClock.parseIso(iso));
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
      onPressed: onTap,
      icon: const Icon(Icons.event_rounded),
      label: Text('$label: $text', style: const TextStyle(fontFamily: 'Cairo')),
    );
  }
}
