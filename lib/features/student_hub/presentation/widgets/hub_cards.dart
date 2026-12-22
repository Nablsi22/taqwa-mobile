import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_build.dart';
import '../../data/dhikr_reporter.dart';
import '../../data/hub_models.dart';
import '../../domain/damascus_clock.dart';
import 'hub_ui.dart';

/// «بقي 3 أيام» — Arabic counting of days.
String daysAr(int n) {
  if (n == 1) return 'يوم واحد';
  if (n == 2) return 'يومان';
  if (n >= 3 && n <= 10) return '$n أيام';
  return '$n يوماً';
}

// ═══════════════════════════════════════════════════════════════════════════
// Today's six times
// ═══════════════════════════════════════════════════════════════════════════

const Map<String, IconData> prayerIcons = {
  'fajr': Icons.wb_twilight,
  'sunrise': Icons.wb_sunny_outlined,
  'dhuhr': Icons.wb_sunny,
  'asr': Icons.brightness_5,
  'maghrib': Icons.brightness_4,
  'isha': Icons.nightlight_round,
};

/// The prayer panel under the sky: the next prayer with a live countdown and
/// how far the time between two prayers has run, then today's five times.
class PrayerPanel extends StatefulWidget {
  const PrayerPanel({
    super.key,
    required this.calendar,
    this.failed = false,
    this.onTap,
    this.margin = const EdgeInsets.symmetric(horizontal: 16),
  });

  final CalendarData? calendar;

  /// The calendar could not be loaded (and none is cached).
  final bool failed;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry margin;

  @override
  State<PrayerPanel> createState() => _PrayerPanelState();
}

class _PrayerPanelState extends State<PrayerPanel> {
  Timer? _tick;
  DateTime _now = DamascusClock.now();

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DamascusClock.now());
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final cal = widget.calendar;
    final today = cal?.dayOf(DamascusClock.iso(_now));
    final state = PrayerState.at(_now, cal);

    if (today == null || !state.known) {
      return HubCard(
        margin: widget.margin,
        child: Row(
          children: [
            Icon(
              widget.failed ? Icons.cloud_off_rounded : Icons.access_time_rounded,
              color: HubColors.muted,
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                widget.failed
                    ? 'تعذّر تحميل مواقيت الصلاة، اسحب الصفحة للتحديث'
                    : 'جارٍ تحميل مواقيت الصلاة…',
                style: hubBody,
              ),
            ),
          ],
        ),
      );
    }

    final next = state.nextPrayer!;
    final nextName = next.key == 'dhuhr' && next.at.weekday == DateTime.friday
        ? 'الجمعة'
        : next.name;
    final at = time12('${_two(next.at.hour)}:${_two(next.at.minute)}');
    final nextKey = DamascusClock.iso(next.at) == today.date ? next.key : null;
    final isFriday = _now.weekday == DateTime.friday;

    return HubCard(
      margin: widget.margin,
      onTap: widget.onTap,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: HubColors.goldSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(prayerIcons[next.key], color: HubColors.goldDeep, size: 23),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('الصلاة القادمة', style: hubMuted),
                    Text(
                      '$nextName · $at',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: HubColors.ink,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      countdownLabel(state.remaining(_now)),
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 23,
                        fontWeight: FontWeight.bold,
                        color: HubColors.dome,
                        height: 1.2,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const Text('متبقٍّ', style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: HubColors.muted)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          SoftProgress(
            value: state.progress(_now),
            color: HubColors.gold,
            background: HubColors.line,
            height: 4,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final k in prayerKeys)
                if (k != 'sunrise')
                  Expanded(
                    child: _cell(
                      k,
                      k == 'dhuhr' && isFriday ? 'الجمعة' : prayerNamesAr[k]!,
                      today.prayers[k] ?? '',
                      k == nextKey,
                    ),
                  ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _cell(String key, String name, String time, bool next) {
    final color = next ? HubColors.goldDeep : HubColors.dome;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 500),
      margin: const EdgeInsets.symmetric(horizontal: 2),
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: next ? HubColors.goldSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        border: next
            ? Border.all(color: HubColors.gold.withValues(alpha: 0.6))
            : null,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(prayerIcons[key], size: 18, color: color.withValues(alpha: 0.85)),
          const SizedBox(height: 4),
          Text(
            name,
            maxLines: 1,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11,
              fontWeight: next ? FontWeight.bold : FontWeight.w600,
              color: next ? HubColors.goldDeep : HubColors.muted,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              time12(time),
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: next ? HubColors.goldDeep : HubColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Ramadan
// ═══════════════════════════════════════════════════════════════════════════

class RamadanCard extends StatelessWidget {
  const RamadanCard({super.key, required this.calendar});

  final CalendarData? calendar;

  @override
  Widget build(BuildContext context) {
    final r = calendar?.ramadan;
    if (r == null) return const SizedBox.shrink();
    final now = DamascusClock.now();
    final todayIso = DamascusClock.iso(now);
    final today = calendar!.dayOf(todayIso);

    const gradient = LinearGradient(
      begin: Alignment.topRight,
      end: Alignment.bottomLeft,
      colors: [Color(0xFF1E1B4B), Color(0xFF3B2F7A), Color(0xFF6B4C9A)],
    );

    if (r.inRamadan) {
      final maghrib = today?.prayers['maghrib'] ?? '';
      final fajr = today?.prayers['fajr'] ?? '';
      return HubCard(
        gradient: gradient,
        borderColor: Colors.transparent,
        child: Row(
          children: [
            const _Lantern(),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'رمضان ${r.hijriYear} — اليوم ${r.day ?? ''}',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'الفجر ${time12(fajr)}  ·  المغرب (الإفطار) ${time12(maghrib)}',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12.5,
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final start = DamascusClock.parseIso(r.start);
    final days = start.difference(DamascusClock.parseIso(todayIso)).inDays;
    if (days <= 0 || days > 120) return const SizedBox.shrink();
    final startLabel = gregorianLabel(start);

    return HubCard(
      gradient: gradient,
      borderColor: Colors.transparent,
      child: Row(
        children: [
          const _Lantern(),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'شهر رمضان ${r.hijriYear}',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12.5,
                    color: Colors.white.withValues(alpha: 0.8),
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      days == 1 ? 'غداً' : 'بعد',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    if (days > 1) ...[
                      const SizedBox(width: 6),
                      AnimatedCount(
                        value: days,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 30,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFF7DE8A),
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        days <= 10 ? 'أيام' : 'يوماً',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  r.confirmed
                      ? 'أول أيامه: $startLabel'
                      : 'أول أيامه المتوقع: $startLabel',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11.5,
                    color: Colors.white.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A lantern that sways gently.
class _Lantern extends StatefulWidget {
  const _Lantern();

  @override
  State<_Lantern> createState() => _LanternState();
}

class _LanternState extends State<_Lantern> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => Transform.rotate(
        angle: (Curves.easeInOut.transform(_c.value) - 0.5) * 0.18,
        alignment: Alignment.topCenter,
        child: child,
      ),
      child: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: 0.12),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFF7DE8A).withValues(alpha: 0.35),
              blurRadius: 18,
            ),
          ],
        ),
        child: const Icon(Icons.nightlight_round, color: Color(0xFFF7DE8A), size: 28),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// تحدّي اليوم
// ═══════════════════════════════════════════════════════════════════════════

class ChallengeCard extends StatefulWidget {
  const ChallengeCard({
    super.key,
    required this.challenge,
    required this.onToggle,
    this.onAction,
  });

  final HubChallenge challenge;

  /// Saves the new state; returns the server's view (or null on failure).
  final Future<HubChallenge?> Function(bool done) onToggle;
  final void Function(String action)? onAction;

  @override
  State<ChallengeCard> createState() => _ChallengeCardState();
}

class _ChallengeCardState extends State<ChallengeCard>
    with SingleTickerProviderStateMixin {
  late HubChallenge _c = widget.challenge;
  bool _busy = false;
  late final AnimationController _burst = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didUpdateWidget(covariant ChallengeCard old) {
    super.didUpdateWidget(old);
    if (!_busy) _c = widget.challenge;
  }

  @override
  void dispose() {
    _burst.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_busy) return;
    final want = !_c.done;
    setState(() {
      _busy = true;
      _c = _c.copyWith(
        done: want,
        doneCount: math.max(0, _c.doneCount + (want ? 1 : -1)),
        streak: want ? _c.streak + 1 : math.max(0, _c.streak - 1),
      );
    });
    if (want) {
      HapticFeedback.mediumImpact();
      _burst.forward(from: 0);
    }
    final saved = await widget.onToggle(want);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (saved != null) _c = saved;
    });
  }

  String? get _actionLabel => switch (_c.action) {
        'AZKAR_MORNING' || 'AZKAR_EVENING' => 'افتح الأذكار',
        'TASBIH' => 'افتح المسبحة',
        'QURAN' => 'افتح المصحف',
        'HIZB' => 'افتح الحزب',
        'FAJR' => 'سجلّي في الفجر',
        'FRIENDS' => 'إخوتي في المسجد',
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final done = c.done;
    return HubCard(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: HubColors.goldSoft,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'تحدّي اليوم',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: HubColors.goldDeep,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (c.streak > 0)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.local_fire_department_rounded,
                            size: 18, color: Color(0xFFE67E22)),
                        Text(
                          ' ${daysAr(c.streak)} متتالية',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFE67E22),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                c.title,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: HubColors.ink,
                  height: 1.4,
                ),
              ),
              if (c.hint.isNotEmpty) Text(c.hint, style: hubMuted),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 350),
                      transitionBuilder: (child, a) =>
                          ScaleTransition(scale: a, child: child),
                      child: done
                          ? _doneButton(key: const ValueKey('done'))
                          : _doButton(key: const ValueKey('todo')),
                    ),
                  ),
                  if (_actionLabel != null && widget.onAction != null) ...[
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () => widget.onAction!(c.action),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: HubColors.dome,
                        side: const BorderSide(color: HubColors.line),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 12),
                        minimumSize: const Size(0, 46),
                      ),
                      child: Text(
                        _actionLabel!,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Text(
                c.doneCount > 0
                    ? '${c.doneCount} من طلاب المسجد أنجزوه اليوم'
                    : 'كن أول من ينجزه اليوم',
                style: hubMuted,
              ),
            ],
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _burst,
                builder: (context, _) => CustomPaint(
                  painter: _BurstPainter(_burst.value),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _doButton({Key? key}) {
    return SizedBox(
      key: key,
      height: 46,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [HubColors.gold, Color(0xFFE0B93B)],
          ),
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: HubColors.gold.withValues(alpha: 0.35),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: _busy ? null : _toggle,
            child: const Center(
              child: Text(
                'أنجزته بفضل الله',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _doneButton({Key? key}) {
    return SizedBox(
      key: key,
      height: 46,
      child: Material(
        color: HubColors.emeraldSoft,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onLongPress: _busy ? null : _toggle,
          onTap: () => ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(
                'للتراجع اضغط مطوّلاً على الزر',
                textDirection: TextDirection.rtl,
                style: TextStyle(fontFamily: 'Cairo'),
              ),
            )),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.check_circle_rounded, color: HubColors.emerald, size: 20),
              SizedBox(width: 6),
              Text(
                'أحسنت! أنجزت تحدّي اليوم',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  color: HubColors.emerald,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small golden sparks flying out from the centre (one celebration).
class _BurstPainter extends CustomPainter {
  _BurstPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    final c = Offset(size.width * 0.5, size.height * 0.62);
    final ease = Curves.easeOutCubic.transform(t);
    final p = Paint();
    for (var i = 0; i < 18; i++) {
      final a = i * (2 * math.pi / 18) + (i.isEven ? 0.12 : -0.08);
      final d = 18 + ease * (60 + (i % 4) * 14);
      p.color = (i % 3 == 0 ? HubColors.emerald : HubColors.gold)
          .withValues(alpha: 1 - t);
      canvas.drawCircle(
        c + Offset(math.cos(a) * d, math.sin(a) * d),
        3.2 * (1 - t * 0.6),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => old.t != t;
}

// ═══════════════════════════════════════════════════════════════════════════
// ورد المسجد — the mosque's tasbih today
// ═══════════════════════════════════════════════════════════════════════════

class DhikrCard extends StatelessWidget {
  const DhikrCard({super.key, required this.initial, required this.onOpen});

  final HubDhikr? initial;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<HubDhikr?>(
      valueListenable: DhikrReporter.instance.latest,
      builder: (context, latest, _) {
        final d = latest ?? initial;
        if (d == null) return const SizedBox.shrink();
        final reached = d.total >= d.goal;
        return HubCard(
          onTap: onOpen,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [HubColors.emerald, Color(0xFF27AE60)],
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.radio_button_checked_rounded,
                        color: Colors.white, size: 24),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ورد المسجد اليوم', style: hubTitle),
                        Text('تسبيحات طلاب المسجد معاً نحو هدف واحد',
                            style: hubMuted),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AnimatedCount(
                    value: d.total,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: HubColors.emerald,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4, right: 6, left: 6),
                    child: Text('من ${d.goal}', style: hubMuted),
                  ),
                  const Spacer(),
                  if (reached)
                    const Text(
                      'بلغنا الهدف، الحمد لله',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: HubColors.emerald,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              SoftProgress(value: d.progress),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      d.mine != null && d.mine! > 0
                          ? 'تسبيحاتك اليوم: ${d.mine} · شارك ${d.people} طالباً'
                          : 'شارك ${d.people} طالباً — أضف تسبيحاتك',
                      style: hubMuted,
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: onOpen,
                    style: FilledButton.styleFrom(
                      backgroundColor: HubColors.emerald,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.touch_app_rounded, size: 18),
                    label: const Text(
                      'سبّح الآن',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// مسابقة اليوم
// ═══════════════════════════════════════════════════════════════════════════

class QuizCard extends StatelessWidget {
  const QuizCard({super.key, required this.board, required this.onOpen});

  final HubQuizBoard? board;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final b = board;
    final mine = b?.mine;
    return HubCard(
      onTap: onOpen,
      gradient: const LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [Color(0xFFFFFBF0), Colors.white],
      ),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFFE0B93B), HubColors.goldDeep],
              ),
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: HubColors.gold.withValues(alpha: 0.35),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Icon(Icons.quiz_rounded, color: Colors.white, size: 28),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('مسابقة اليوم', style: hubTitle),
                Text(
                  mine != null
                      ? 'نتيجتك ${mine.score}/${mine.total} — المركز ${mine.rank} من ${b!.participants}'
                      : 'عشرة أسئلة من جزء عمّ · شارك ${b?.participants ?? 0} طالباً',
                  style: hubMuted,
                ),
                if (b != null && b.top.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final e in b.top.take(3))
                        _podium(e),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: HubColors.dome,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              mine != null ? 'النتائج' : 'ابدأ',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _podium(QuizEntry e) {
    const medals = [Color(0xFFD4AC0D), Color(0xFF95A5A6), Color(0xFFCA6F1E)];
    final color = medals[(e.rank - 1).clamp(0, 2).toInt()];
    final first = e.fullName.trim().split(RegExp(r'\s+')).first;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.emoji_events_rounded, size: 13, color: color),
          const SizedBox(width: 3),
          Text(
            '$first ${e.score}/${e.total}',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: Color.lerp(color, Colors.black, 0.25),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// تحديث التطبيق
// ═══════════════════════════════════════════════════════════════════════════

class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key, required this.update});

  final HubUpdate? update;

  @override
  Widget build(BuildContext context) {
    final u = update;
    if (u == null || u.latestBuild <= kAppBuild) return const SizedBox.shrink();
    return HubCard(
      color: const Color(0xFFEAF4FB),
      borderColor: HubColors.sky.withValues(alpha: 0.3),
      onTap: u.url == null
          ? null
          : () => launchUrl(Uri.parse(u.url!), mode: LaunchMode.externalApplication),
      child: Row(
        children: [
          const Icon(Icons.system_update_rounded, color: HubColors.sky, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('تحديث جديد للتطبيق', style: hubTitle),
                Text(
                  u.note ?? 'نزّل النسخة الجديدة لتصلك أحدث المزايا.',
                  style: hubMuted,
                ),
              ],
            ),
          ),
          if (u.url != null)
            const Icon(Icons.download_rounded, color: HubColors.sky),
        ],
      ),
    );
  }
}
