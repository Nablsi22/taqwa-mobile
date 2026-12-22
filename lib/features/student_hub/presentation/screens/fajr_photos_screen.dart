import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/hub_api.dart';
import '../../data/hub_models.dart';
import '../widgets/fajr_photos.dart';
import '../widgets/hub_ui.dart';

/// The server keeps a picture up to 1.2 MB; the app compresses well under it.
const int _maxBytes = 1200 * 1024;
const int _maxPerBatch = 10;
const List<int> _durations = [7, 14, 30];

String _daysAr(int n) {
  if (n <= 1) return 'يوم واحد';
  if (n == 2) return 'يومان';
  if (n <= 10) return '$n أيام';
  return '$n يوماً';
}

/// Admin: «صور الفجر» — add, caption, extend, pause or delete the pictures
/// on the students' Fajr tab.
class FajrPhotosScreen extends StatefulWidget {
  const FajrPhotosScreen({super.key});

  @override
  State<FajrPhotosScreen> createState() => _FajrPhotosScreenState();
}

class _FajrPhotosScreenState extends State<FajrPhotosScreen> {
  final _api = HubApi();

  bool _loading = true;
  String? _error;
  List<HubPhotoAdmin> _list = const [];

  /// Rebuilds the preview carousel after every change.
  int _revision = 0;

  /// «رفع 2 من 5» while uploading.
  ({int done, int total})? _upload;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _list.isEmpty;
      _error = null;
    });
    try {
      final l = await _api.managePhotos();
      if (!mounted) return;
      setState(() {
        _list = l;
        _loading = false;
        _revision++;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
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

  // ── Adding ──

  Future<void> _pick() async {
    List<XFile> files;
    try {
      files = await ImagePicker().pickMultiImage(
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 80,
      );
    } catch (_) {
      _toast('تعذّر فتح الصور');
      return;
    }
    if (files.isEmpty || !mounted) return;
    if (files.length > _maxPerBatch) {
      files = files.take(_maxPerBatch).toList();
      _toast('تُرفع $_maxPerBatch صور في المرة الواحدة');
    }
    final images = <Uint8List>[];
    var tooBig = 0;
    for (final f in files) {
      final b = await f.readAsBytes();
      if (b.length > _maxBytes) {
        tooBig++;
      } else {
        images.add(b);
      }
    }
    if (!mounted) return;
    if (tooBig > 0) _toast('تُركت $tooBig صورة لأن حجمها كبير جداً');
    if (images.isEmpty) return;

    final plan = await showModalBottomSheet<({String caption, int days})>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => _UploadSheet(images: images),
    );
    if (plan == null || !mounted) return;
    await _uploadAll(images, plan.caption, plan.days);
  }

  Future<void> _uploadAll(List<Uint8List> images, String caption, int days) async {
    var failed = 0;
    String? lastError;
    setState(() => _upload = (done: 0, total: images.length));
    for (var i = 0; i < images.length; i++) {
      try {
        final l = await _api.addPhoto(images[i], caption: caption, days: days);
        if (mounted) setState(() => _list = l);
      } catch (e) {
        failed++;
        lastError = e.toString();
      }
      if (mounted) setState(() => _upload = (done: i + 1, total: images.length));
    }
    if (!mounted) return;
    setState(() {
      _upload = null;
      _revision++;
    });
    final ok = images.length - failed;
    _toast(failed == 0
        ? 'رُفعت ${ok == 1 ? 'الصورة' : '$ok صور'}، وتظهر للطلاب الآن'
        : 'رُفعت $ok وتعذّر رفع $failed: $lastError');
  }

  // ── Editing ──

  Future<void> _edit(HubPhotoAdmin p) async {
    final r = await showModalBottomSheet<_EditResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => _EditSheet(item: p),
    );
    if (r == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final l = r.delete
          ? await _api.deletePhoto(p.photo.id)
          : await _api.updatePhoto(
              p.photo.id,
              caption: r.caption,
              enabled: r.enabled,
              days: r.days,
            );
      if (!mounted) return;
      setState(() {
        _list = l;
        _busy = false;
        _revision++;
      });
      _toast(r.delete ? 'حُذفت الصورة' : 'حُفظت التعديلات');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(e.toString());
    }
  }

  // ── Layout ──

  @override
  Widget build(BuildContext context) {
    final up = _upload;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: HubColors.sand,
        appBar: AppBar(
          title: const Text('صور الفجر',
              style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          backgroundColor: HubColors.dome,
          foregroundColor: Colors.white,
          elevation: 0,
          bottom: up != null || _busy
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(3),
                  child: LinearProgressIndicator(
                    minHeight: 3,
                    color: HubColors.gold,
                    value: up == null ? null : up.done / up.total,
                  ),
                )
              : null,
        ),
        floatingActionButton: _loading || _error != null
            ? null
            : FloatingActionButton.extended(
                onPressed: up != null || _busy ? null : _pick,
                backgroundColor: HubColors.dome,
                foregroundColor: Colors.white,
                icon: up != null
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.add_photo_alternate_rounded),
                label: Text(
                  up != null ? 'رفع ${up.done + 1 > up.total ? up.total : up.done + 1} من ${up.total}' : 'إضافة صور',
                  style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                ),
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
                      padding: const EdgeInsets.only(top: 14, bottom: 100),
                      children: [
                        _intro(),
                        if (_list.any((p) => p.live)) ...[
                          const Padding(
                            padding: EdgeInsetsDirectional.fromSTEB(20, 4, 20, 0),
                            child: Text('هكذا تظهر للطلاب', style: hubMuted),
                          ),
                          FajrPhotoCarousel(key: ValueKey(_revision)),
                        ],
                        if (_list.isEmpty) _empty() else _grid(),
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

  Widget _intro() => const HubCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.verified_user_outlined, color: HubColors.dome, size: 22),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'تظهر الصور للطلاب داخل التطبيق فقط، في تبويب «الفجر»، بلا زر تنزيل أو '
                'مشاركة. تختفي كل صورة وحدها بعد مدتها، وتُحذف من الخادم بعد ثلاثة أيام. '
                'الأفضل صور جماعية قبل الصلاة أو بعدها، وبموافقة الأهل.',
                style: hubMuted,
              ),
            ),
          ],
        ),
      );

  Widget _empty() => const Padding(
        padding: EdgeInsets.fromLTRB(24, 40, 24, 0),
        child: Column(children: [
          Icon(Icons.photo_library_outlined, size: 56, color: HubColors.muted),
          SizedBox(height: 10),
          Text('لا توجد صور بعد', style: hubTitle),
          SizedBox(height: 4),
          Text('اضغط «إضافة صور» واختر حتى عشر صور في المرة.',
              textAlign: TextAlign.center, style: hubMuted),
        ]),
      );

  Widget _grid() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text('كل الصور (${_list.length})', style: hubTitle),
          ),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _list.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.98,
            ),
            itemBuilder: (_, i) => _tile(_list[i]),
          ),
        ],
      ),
    );
  }

  Widget _tile(HubPhotoAdmin p) {
    final (String label, Color color) = _status(p);
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _locked ? null : () => _edit(p),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 16 / 10,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Opacity(
                    opacity: p.live ? 1 : 0.45,
                    child: PhotoImage(photo: p.photo, decodeWidth: 200),
                  ),
                  PositionedDirectional(
                    top: 6,
                    start: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(label,
                          style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.white)),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      p.photo.caption ?? 'بلا تعليق',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: p.photo.caption == null ? HubColors.muted : HubColors.ink,
                      ),
                    ),
                    Text(_remaining(p), style: hubMuted.copyWith(fontSize: 11)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool get _locked => _upload != null || _busy;

  (String, Color) _status(HubPhotoAdmin p) {
    if (p.live) return ('معروضة', HubColors.emerald);
    if (!p.enabled) return ('موقوفة', HubColors.muted);
    return ('انتهت مدتها', HubColors.rose);
  }

  String _remaining(HubPhotoAdmin p) {
    final left = p.expiresAt.difference(DateTime.now().toUtc());
    if (left.isNegative) return 'تُحذف خلال ثلاثة أيام من انتهائها';
    final days = (left.inHours / 24).ceil();
    return 'بقي ${_daysAr(days)}';
  }
}

/// Before uploading: the chosen pictures, one caption for all, how long.
class _UploadSheet extends StatefulWidget {
  const _UploadSheet({required this.images});

  final List<Uint8List> images;

  @override
  State<_UploadSheet> createState() => _UploadSheetState();
}

class _UploadSheetState extends State<_UploadSheet> {
  final _caption = TextEditingController();
  int _days = 14;

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.images.length;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(n == 1 ? 'صورة واحدة' : '$n صور', style: hubTitle),
              const SizedBox(height: 10),
              SizedBox(
                height: 74,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: n,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(widget.images[i],
                        width: 110, height: 74, fit: BoxFit.cover, cacheWidth: 330),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _caption,
                maxLength: 120,
                style: const TextStyle(fontFamily: 'Cairo'),
                decoration: const InputDecoration(
                  labelText: 'تعليق (اختياري)',
                  hintText: 'فجر الجمعة في الجامع',
                ),
              ),
              const SizedBox(height: 4),
              const Text('مدة العرض', style: hubBody),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  for (final d in _durations)
                    ChoiceChip(
                      selected: _days == d,
                      onSelected: (_) => setState(() => _days = d),
                      label: Text(_daysAr(d), style: const TextStyle(fontFamily: 'Cairo')),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 50,
                child: FilledButton.icon(
                  onPressed: () => Navigator.pop(
                    context,
                    (caption: _caption.text.trim(), days: _days),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: HubColors.dome,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.cloud_upload_rounded),
                  label: Text(n == 1 ? 'رفع الصورة' : 'رفع $n صور',
                      style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditResult {
  const _EditResult({this.caption, this.enabled, this.days, this.delete = false});

  final String? caption;
  final bool? enabled;
  final int? days;
  final bool delete;
}

class _EditSheet extends StatefulWidget {
  const _EditSheet({required this.item});

  final HubPhotoAdmin item;

  @override
  State<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends State<_EditSheet> {
  late final _caption = TextEditingController(text: widget.item.photo.caption ?? '');
  late bool _enabled = widget.item.enabled;

  /// Show again for this many days from today; null keeps the end date.
  int? _days;

  @override
  void initState() {
    super.initState();
    // An expired picture needs new days to show again.
    if (!widget.item.live && widget.item.enabled) _days = 14;
  }

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('حذف الصورة',
              style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          content: const Text('تُحذف من الخادم نهائياً ولا تظهر لأحد بعدها.',
              style: TextStyle(fontFamily: 'Cairo')),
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
    if (ok == true && mounted) Navigator.pop(context, const _EditResult(delete: true));
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: AspectRatio(
                    aspectRatio: 16 / 10,
                    child: PhotoImage(photo: item.photo, decodeWidth: 400),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _caption,
                  maxLength: 120,
                  style: const TextStyle(fontFamily: 'Cairo'),
                  decoration: const InputDecoration(labelText: 'التعليق (اختياري)'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _enabled,
                  activeTrackColor: HubColors.emerald,
                  onChanged: (v) => setState(() => _enabled = v),
                  title: const Text('تظهر للطلاب', style: TextStyle(fontFamily: 'Cairo')),
                  subtitle: const Text('أوقفها لإخفائها دون حذفها',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 12)),
                ),
                const Text('مدة العرض من اليوم', style: hubBody),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    if (item.live)
                      ChoiceChip(
                        selected: _days == null,
                        onSelected: (_) => setState(() => _days = null),
                        label: const Text('كما هي', style: TextStyle(fontFamily: 'Cairo')),
                      ),
                    for (final d in _durations)
                      ChoiceChip(
                        selected: _days == d,
                        onSelected: (_) => setState(() => _days = d),
                        label: Text(_daysAr(d), style: const TextStyle(fontFamily: 'Cairo')),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: FilledButton(
                          onPressed: () => Navigator.pop(
                            context,
                            _EditResult(
                              caption: _caption.text.trim(),
                              enabled: _enabled,
                              days: _days,
                            ),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: HubColors.dome,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                          ),
                          child: const Text('حفظ',
                              style: TextStyle(
                                  fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      height: 48,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          foregroundColor: HubColors.rose,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: _confirmDelete,
                        icon: const Icon(Icons.delete_outline_rounded),
                        label: const Text('حذف', style: TextStyle(fontFamily: 'Cairo')),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
