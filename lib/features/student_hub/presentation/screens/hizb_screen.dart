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

  /// A paragraph as blocks. A repetition mark belongs to exactly the piece
  /// the edition puts it after, so that piece gets its own framed block with
  /// the counter in its corner — never a mark trailing the whole paragraph.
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
    final note = TextStyle(
      fontFamily: 'Cairo',
      fontSize: _size * 0.68,
      height: 1.8,
      color: HubColors.violet,
    );

    final units = <_Unit>[];
    for (final s in spans) {
      if (s is HizbRepeat && units.isNotEmpty && units.last.repeat == null) {
        units.last.repeat = s;
      } else {
        units.add(_Unit(s));
      }
    }

    final blocks = <Widget>[];
    for (final u in units) {
      final r = u.repeat;
      final chip = r == null ? null : _RepeatChip(times: r.times, label: r.label);
      switch (u.span) {
        case HizbText t:
          final body = Text(t.text, style: text, textAlign: TextAlign.justify);
          blocks.add(chip == null ? body : _RepeatBlock(chip: chip, child: body));
        case HizbQuran q:
          blocks.add(_QuranBlock(
            title: q.reference.contains(':') ? q.reference : 'سورة ${q.reference}',
            chip: chip,
            size: _size,
            child: Text(
              '﴿${q.verses.join(' ۝ ')}﴾',
              style: quran,
              textAlign: TextAlign.justify,
            ),
          ));
        case HizbNote n:
          blocks.add(Text('(${n.text})', style: note));
        case HizbRepeat lone:
          blocks.add(Align(
            alignment: AlignmentDirectional.centerEnd,
            child: _RepeatChip(times: lone.times, label: lone.label),
          ));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < blocks.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          blocks[i],
        ],
      ],
    );
  }
}

class _Unit {
  _Unit(this.span);

  final HizbSpan span;
  HizbRepeat? repeat;
}

/// Words said more than once: a gold frame around exactly those words, the
/// counter on its top edge.
class _RepeatBlock extends StatelessWidget {
  const _RepeatBlock({required this.chip, required this.child});

  final Widget chip;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      decoration: BoxDecoration(
        color: HubColors.goldSoft.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: HubColors.gold.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(alignment: AlignmentDirectional.centerEnd, child: chip),
          child,
        ],
      ),
    );
  }
}

/// Verses of the Quran: their own block, headed by the surah (and the
/// counter, when the edition repeats them).
class _QuranBlock extends StatelessWidget {
  const _QuranBlock({
    required this.title,
    required this.size,
    required this.child,
    this.chip,
  });

  final String title;
  final double size;
  final Widget child;
  final Widget? chip;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F5FA),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: HubColors.dome.withValues(alpha: 0.14)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.menu_book_rounded, size: 15, color: HubColors.dome),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: (size * 0.6).clamp(11.0, 16.0).toDouble(),
                    fontWeight: FontWeight.bold,
                    color: HubColors.dome,
                  ),
                ),
              ),
              ?chip,
            ],
          ),
          child,
        ],
      ),
    );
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
