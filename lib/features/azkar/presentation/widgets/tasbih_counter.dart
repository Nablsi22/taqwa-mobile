import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/storage/secure_storage_service.dart';
import '../../../../core/theme/taqwa_colors.dart';

/// «المسبحة» — a tasbih counter that keeps its count.
///
/// • The count survives leaving the page and closing the app.
/// • «متابعة العدّ عند تغيير الذكر»: off (as before) → choosing another
///   phrase starts it from zero; on → the count carries on, so «سبحان الله»
///   and «الحمد لله» can be counted together, with a tally per phrase.
/// • An optional target (33 / 100) fills a ring and gives a gentle buzz on
///   reaching it — it never resets the count by itself.
/// • Resetting asks first.
class TasbihCounter extends StatefulWidget {
  const TasbihCounter({super.key, this.onCount, this.compact = false});

  /// Called with 1 on every tap (e.g. to add it to the mosque's count).
  final ValueChanged<int>? onCount;

  /// Smaller ring, for use inside another page.
  final bool compact;

  @override
  State<TasbihCounter> createState() => _TasbihCounterState();
}

class _TasbihCounterState extends State<TasbihCounter>
    with SingleTickerProviderStateMixin {
  static const _storageKey = 'tasbih_state_v1';

  static const List<String> phrases = [
    'سُبْحَانَ اللَّهِ',
    'الْحَمْدُ لِلَّهِ',
    'اللَّهُ أَكْبَرُ',
    'لَا إِلَهَ إِلَّا اللَّهُ',
    'أَسْتَغْفِرُ اللَّهَ',
    'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ',
    'اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ',
  ];

  static const List<int> targets = [0, 33, 100];

  final _storage = SecureStorageService();

  int _selected = 0;
  int _count = 0;
  bool _carryOn = false;
  int _target = 33;
  Map<int, int> _perPhrase = {};
  bool _loaded = false;

  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 120),
    lowerBound: 0,
    upperBound: 1,
  );

  @override
  void initState() {
    super.initState();
    _restore();
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    try {
      final raw = await _storage.readSetting(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final j = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        _selected = ((j['i'] as num?)?.toInt() ?? 0).clamp(0, phrases.length - 1).toInt();
        _count = math.max(0, (j['c'] as num?)?.toInt() ?? 0);
        _carryOn = j['k'] == true;
        final t = (j['t'] as num?)?.toInt() ?? 33;
        _target = targets.contains(t) ? t : 33;
        final per = j['p'];
        if (per is Map) {
          _perPhrase = {
            for (final e in per.entries)
              if (int.tryParse(e.key.toString()) != null && e.value is num)
                int.parse(e.key.toString()): (e.value as num).toInt(),
          };
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loaded = true);
  }

  void _save() {
    final j = {
      'i': _selected,
      'c': _count,
      'k': _carryOn,
      't': _target,
      'p': {for (final e in _perPhrase.entries) '${e.key}': e.value},
    };
    _storage.writeSetting(_storageKey, jsonEncode(j)).catchError((_) {});
  }

  void _tap() {
    _press.forward().then((_) {
      if (mounted) _press.reverse();
    });
    setState(() {
      _count++;
      _perPhrase[_selected] = (_perPhrase[_selected] ?? 0) + 1;
    });
    if (_target > 0 && _count % _target == 0) {
      HapticFeedback.heavyImpact();
    } else {
      HapticFeedback.selectionClick();
    }
    widget.onCount?.call(1);
    _save();
  }

  void _choose(int i) {
    if (i == _selected) return;
    setState(() {
      _selected = i;
      if (!_carryOn) {
        _count = 0;
        _perPhrase = {};
      }
    });
    _save();
  }

  Future<void> _reset() async {
    if (_count == 0) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تصفير العدّاد؟',
              style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          content: Text('سيعود العدّ ($_count) إلى الصفر.',
              style: const TextStyle(fontFamily: 'Cairo')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('تصفير', style: TextStyle(fontFamily: 'Cairo')),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _count = 0;
      _perPhrase = {};
    });
    _save();
  }

  @override
  Widget build(BuildContext context) {
    final ring = widget.compact ? 170.0 : 220.0;
    final inTarget = _target > 0 ? (_count % _target) : 0;
    final rounds = _target > 0 ? _count ~/ _target : 0;
    final progress = _target > 0
        ? (inTarget == 0 && _count > 0 ? 1.0 : inTarget / _target)
        : 0.0;

    return AnimatedOpacity(
      opacity: _loaded ? 1 : 0,
      duration: const Duration(milliseconds: 300),
      child: Column(
        children: [
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              itemCount: phrases.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final selected = i == _selected;
                return GestureDetector(
                  onTap: () => _choose(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: selected ? TaqwaColors.domeBlue : const Color(0xFFF0F2F5),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      phrases[i],
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13,
                        fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                        color: selected ? Colors.white : Colors.grey.shade700,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          SizedBox(height: widget.compact ? 16 : 24),
          // The ring is the button: a big target for small hands.
          GestureDetector(
            onTap: _tap,
            child: AnimatedBuilder(
              animation: _press,
              builder: (context, child) => Transform.scale(
                scale: 1 - 0.05 * _press.value,
                child: child,
              ),
              child: SizedBox(
                width: ring,
                height: ring,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF1B4F72), Color(0xFF2E86C1)],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: TaqwaColors.domeBlue.withValues(alpha: 0.35),
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                    ),
                    if (_target > 0)
                      SizedBox(
                        width: ring - 14,
                        height: ring - 14,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: progress),
                          duration: const Duration(milliseconds: 250),
                          builder: (context, v, _) => CircularProgressIndicator(
                            value: v,
                            strokeWidth: 6,
                            strokeCap: StrokeCap.round,
                            backgroundColor: Colors.white.withValues(alpha: 0.15),
                            valueColor: const AlwaysStoppedAnimation(Color(0xFFF2D16B)),
                          ),
                        ),
                      ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 160),
                          transitionBuilder: (child, a) =>
                              ScaleTransition(scale: a, child: child),
                          child: Text(
                            '$_count',
                            key: ValueKey(_count),
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: widget.compact ? 46 : 58,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                              height: 1.1,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                        if (_target > 0)
                          Text(
                            rounds > 0 ? '$inTarget / $_target · $rounds' : '$inTarget / $_target',
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              color: Colors.white.withValues(alpha: 0.8),
                            ),
                          ),
                        const SizedBox(height: 2),
                        Icon(Icons.touch_app_rounded,
                            size: 18, color: Colors.white.withValues(alpha: 0.75)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Text(
              phrases[_selected],
              key: ValueKey(_selected),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 19,
                fontWeight: FontWeight.w600,
                color: Color(0xFF34495E),
              ),
            ),
          ),
          if (_carryOn && _perPhrase.length > 1) ...[
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final e in _perPhrase.entries)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF2F8),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${phrases[e.key]}  ${e.value}',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
                        color: TaqwaColors.domeBlue,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              _roundButton(
                icon: Icons.refresh_rounded,
                tooltip: 'تصفير',
                onTap: _reset,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 0, label: Text('مفتوح', style: TextStyle(fontFamily: 'Cairo', fontSize: 12))),
                    ButtonSegment(value: 33, label: Text('33', style: TextStyle(fontFamily: 'Cairo', fontSize: 12))),
                    ButtonSegment(value: 100, label: Text('100', style: TextStyle(fontFamily: 'Cairo', fontSize: 12))),
                  ],
                  selected: {_target},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) {
                    setState(() => _target = s.first);
                    _save();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SwitchListTile(
            value: _carryOn,
            onChanged: (v) {
              setState(() => _carryOn = v);
              _save();
            },
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'متابعة العدّ عند تغيير الذكر',
              style: TextStyle(fontFamily: 'Cairo', fontSize: 14, fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              _carryOn
                  ? 'مثلاً: «سبحان الله» ثم «الحمد لله» في عدٍّ واحد'
                  : 'عند اختيار ذكر آخر يبدأ العدّ من الصفر',
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _roundButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: const Color(0xFFF0F2F5),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: SizedBox(
            width: 48,
            height: 44,
            child: Icon(icon, color: Colors.grey.shade700),
          ),
        ),
      ),
    );
  }
}
