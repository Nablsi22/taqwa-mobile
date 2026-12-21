import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/storage/secure_storage_service.dart';
import '../../domain/hizb_nawawi.dart';
import '../widgets/hub_ui.dart';

/// «حزب الإمام النووي» — the text of a scholarly edition, with its source,
/// readable at any size; the repetition marks count your recitations.
class HizbScreen extends StatefulWidget {
  const HizbScreen({super.key});

  @override
  State<HizbScreen> createState() => _HizbScreenState();
}

class _HizbScreenState extends State<HizbScreen> {
  static const _fontKey = 'hizb_font_size';
  final _storage = SecureStorageService();
  double _size = 21;

  @override
  void initState() {
    super.initState();
    _storage.readSetting(_fontKey).then((v) {
      final s = double.tryParse(v ?? '');
      if (s != null && mounted) setState(() => _size = s.clamp(16.0, 32.0).toDouble());
    }).catchError((_) {});
  }

  void _setSize(double s) {
    setState(() => _size = s.clamp(16.0, 32.0).toDouble());
    _storage.writeSetting(_fontKey, _size.toStringAsFixed(0)).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFFBF8F1),
        appBar: AppBar(
          title: const Text(
            'حزب الإمام النووي',
            style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
          ),
          backgroundColor: HubColors.dome,
          foregroundColor: Colors.white,
          elevation: 0,
          actions: [
            IconButton(
              tooltip: 'تصغير الخط',
              onPressed: () => _setSize(_size - 2),
              icon: const Icon(Icons.zoom_out),
            ),
            IconButton(
              tooltip: 'تكبير الخط',
              onPressed: () => _setSize(_size + 2),
              icon: const Icon(Icons.zoom_in),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(0, 14, 0, 30),
          children: [
            for (var i = 0; i < hizbNawawi.length; i++)
              Reveal(
                index: i < 6 ? i : 6,
                child: HubCard(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                  child: _paragraph(hizbNawawi[i]),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _paragraph(List<HizbSpan> spans) {
    final text = TextStyle(
      fontFamily: 'Amiri',
      fontWeight: FontWeight.w700,
      fontSize: _size,
      height: 2.0,
      color: const Color(0xFF1F2A36),
    );
    final quran = TextStyle(
      fontFamily: 'AmiriQuran',
      fontSize: _size + 1,
      height: 2.2,
      color: HubColors.dome,
    );
    final ref = TextStyle(
      fontFamily: 'Cairo',
      fontSize: _size * 0.55,
      color: HubColors.muted,
    );
    final note = TextStyle(
      fontFamily: 'Cairo',
      fontSize: _size * 0.68,
      height: 1.8,
      color: HubColors.violet,
    );

    final children = <InlineSpan>[];
    for (final s in spans) {
      switch (s) {
        case HizbText t:
          children.add(TextSpan(text: '${t.text} ', style: text));
        case HizbQuran q:
          children.add(TextSpan(text: '﴿${q.verses.join(' ۝ ')}﴾', style: quran));
          children.add(TextSpan(text: ' [${q.reference}] ', style: ref));
        case HizbRepeat r:
          children.add(WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: _RepeatChip(times: r.times, label: r.label),
          ));
          children.add(const TextSpan(text: ' '));
        case HizbNote n:
          children.add(TextSpan(text: '(${n.text}) ', style: note));
      }
    }
    return Text.rich(TextSpan(children: children), textAlign: TextAlign.justify);
  }
}

/// «ثلاثاً» — tap to count, up to the number of times.
class _RepeatChip extends StatefulWidget {
  const _RepeatChip({required this.times, required this.label});

  final int times;
  final String label;

  @override
  State<_RepeatChip> createState() => _RepeatChipState();
}

class _RepeatChipState extends State<_RepeatChip> {
  int _n = 0;

  void _tap() {
    setState(() => _n = _n >= widget.times ? 0 : _n + 1);
    if (_n == widget.times) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.selectionClick();
    }
  }

  @override
  Widget build(BuildContext context) {
    final done = _n == widget.times;
    return GestureDetector(
      onTap: _tap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
        decoration: BoxDecoration(
          color: done ? HubColors.emeraldSoft : HubColors.goldSoft,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: done ? HubColors.emerald : HubColors.gold.withValues(alpha: 0.7),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              done ? Icons.check_circle_rounded : Icons.repeat_rounded,
              size: 14,
              color: done ? HubColors.emerald : HubColors.goldDeep,
            ),
            const SizedBox(width: 4),
            Text(
              _n == 0 ? widget.label : '${widget.label} · $_n/${widget.times}',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: done ? HubColors.emerald : HubColors.goldDeep,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
