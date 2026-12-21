import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/hub_models.dart';
import '../../domain/damascus_clock.dart';
import 'hub_ui.dart';

/// The sky over the mosque, as it is now in Damascus: stars and a crescent at
/// night, a glow at dawn, the sun crossing the day, an orange dusk.
List<Color> skyColors(SkyPeriod p) {
  switch (p) {
    case SkyPeriod.night:
      return const [Color(0xFF0A1630), Color(0xFF13244A), Color(0xFF1F3466)];
    case SkyPeriod.dawn:
      return const [Color(0xFF1C2D5E), Color(0xFF59457E), Color(0xFFE0956A)];
    case SkyPeriod.morning:
      return const [Color(0xFF1F6FAD), Color(0xFF4A9AD4), Color(0xFF9CCBEA)];
    case SkyPeriod.noon:
      return const [Color(0xFF155E96), Color(0xFF2E86C1), Color(0xFF7FBCE6)];
    case SkyPeriod.afternoon:
      return const [Color(0xFF1B4F72), Color(0xFF6D7FA0), Color(0xFFE3A869)];
    case SkyPeriod.dusk:
      return const [Color(0xFF241A45), Color(0xFF6E3B63), Color(0xFFD9775C)];
  }
}

class HubSkyPainter extends CustomPainter {
  HubSkyPainter({
    required this.period,
    required this.t,
    required this.progress,
  });

  final SkyPeriod period;

  /// 0 → 1, repeating (twinkle, drifting clouds).
  final double t;

  /// How far through the current part of the day (moves the sun).
  final double progress;

  static final List<Offset> _stars = List.generate(34, (i) {
    final r = math.Random(i * 7919 + 101);
    return Offset(r.nextDouble(), r.nextDouble() * 0.62);
  });
  static final List<double> _phase =
      List.generate(34, (i) => math.Random(i * 104729 + 7).nextDouble());

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Stars.
    final starAlpha = switch (period) {
      SkyPeriod.night => 1.0,
      SkyPeriod.dawn => 0.45,
      SkyPeriod.dusk => 0.55,
      _ => 0.0,
    };
    if (starAlpha > 0) {
      final star = Paint();
      for (var i = 0; i < _stars.length; i++) {
        final tw = 0.5 + 0.5 * math.sin((t * 3 + _phase[i]) * 2 * math.pi);
        star.color =
            Colors.white.withValues(alpha: starAlpha * (0.2 + 0.7 * tw));
        canvas.drawCircle(
          Offset(_stars[i].dx * w, _stars[i].dy * h),
          i % 6 == 0 ? 1.7 : 1.0,
          star,
        );
      }
    }

    switch (period) {
      case SkyPeriod.night:
        _moon(canvas, Offset(w * 0.18, h * 0.24), 17);
      case SkyPeriod.dusk:
        _glow(canvas, Offset(w * 0.12, h * 0.92), w * 0.7,
            const Color(0xFFFFB37A), 0.55);
        _moon(canvas, Offset(w * 0.2, h * 0.26), 14);
      case SkyPeriod.dawn:
        _glow(canvas, Offset(w * 0.88, h * 0.95), w * 0.75,
            const Color(0xFFFFD27A), 0.35 + 0.35 * progress);
      case SkyPeriod.morning:
      case SkyPeriod.noon:
      case SkyPeriod.afternoon:
        _sun(canvas, size);
        _clouds(canvas, size);
    }
  }

  /// The sun along its arc: rising on the right, setting on the left.
  void _sun(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final frac = switch (period) {
      SkyPeriod.morning => 0.05 + 0.4 * progress,
      SkyPeriod.noon => 0.45 + 0.25 * progress,
      _ => 0.7 + 0.28 * progress,
    };
    final sun = Offset(
      w * (0.88 - 0.76 * frac),
      h * 0.72 - math.sin(frac * math.pi) * h * 0.5,
    );
    final warm = period == SkyPeriod.afternoon
        ? const Color(0xFFFFC27A)
        : const Color(0xFFFFF3C4);
    _glow(canvas, sun, 90, warm, 0.55);
    canvas.drawCircle(sun, 15, Paint()..color = warm);
  }

  void _glow(Canvas canvas, Offset c, double r, Color color, double a) {
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: a.clamp(0.0, 1.0).toDouble()),
            color.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
  }

  void _moon(Canvas canvas, Offset c, double r) {
    _glow(canvas, c, r * 3.2, const Color(0xFFFFF1C1), 0.28);
    final disc = Path()..addOval(Rect.fromCircle(center: c, radius: r));
    final bite = Path()
      ..addOval(Rect.fromCircle(center: c.translate(r * 0.55, -r * 0.2), radius: r));
    final crescent = Path.combine(PathOperation.difference, disc, bite);
    canvas.drawPath(crescent, Paint()..color = const Color(0xFFFFF1C1));
  }

  void _clouds(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.16);
    for (var i = 0; i < 2; i++) {
      final speed = i == 0 ? 1.0 : 0.6;
      final x = ((t * speed + i * 0.5) % 1.0) * (w + 160) - 80;
      final y = h * (0.2 + 0.16 * i);
      final s = i == 0 ? 1.0 : 0.75;
      canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: 90 * s, height: 22 * s), paint);
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x + 22 * s, y - 9 * s), width: 50 * s, height: 26 * s),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(HubSkyPainter old) =>
      old.t != t || old.period != period || old.progress != progress;
}

/// The top of the student's page: greeting, today's Hijri and civil dates,
/// and a live countdown to the next prayer under a sky that follows the day.
class HubSkyHeader extends StatefulWidget {
  const HubSkyHeader({
    super.key,
    required this.name,
    required this.calendar,
    required this.calendarFailed,
    this.onLogout,
    this.onRefresh,
    this.onOpenCalendar,
  });

  final String name;
  final CalendarData? calendar;
  final bool calendarFailed;
  final VoidCallback? onLogout;
  final VoidCallback? onRefresh;
  final VoidCallback? onOpenCalendar;

  @override
  State<HubSkyHeader> createState() => _HubSkyHeaderState();
}

class _HubSkyHeaderState extends State<HubSkyHeader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sky = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  )..repeat();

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
    _sky.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cal = widget.calendar;
    final state = PrayerState.at(_now, cal);
    final today = cal?.dayOf(DamascusClock.iso(_now));
    final colors = skyColors(state.period);
    final top = MediaQuery.of(context).padding.top;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 1200),
      curve: Curves.easeInOut,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        ),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _sky,
                builder: (context, _) => CustomPaint(
                  painter: HubSkyPainter(
                    period: state.period,
                    t: _sky.value,
                    progress: state.skyProgress(_now),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 64,
              child: CustomPaint(
                painter: MosqueSkylinePainter(
                  color: Colors.black.withValues(alpha: 0.16),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, top + 8, 10, 30),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _greetingRow(),
                  const SizedBox(height: 10),
                  _dates(today),
                  const SizedBox(height: 14),
                  _nextPrayer(state, today),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _greetingRow() {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'السلام عليكم',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  color: Colors.white.withValues(alpha: 0.75),
                ),
              ),
              Text(
                widget.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
        if (widget.onRefresh != null)
          IconButton(
            tooltip: 'تحديث',
            onPressed: widget.onRefresh,
            icon: Icon(Icons.refresh_rounded,
                color: Colors.white.withValues(alpha: 0.85), size: 22),
          ),
        if (widget.onLogout != null)
          IconButton(
            tooltip: 'تسجيل الخروج',
            onPressed: widget.onLogout,
            icon: Icon(Icons.logout_rounded,
                color: Colors.white.withValues(alpha: 0.85), size: 21),
          ),
      ],
    );
  }

  Widget _dates(CalendarDay? today) {
    final h = today?.hijri;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (h != null)
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.nightlight_round,
                      size: 18, color: Color(0xFFF2D16B)),
                  const SizedBox(width: 6),
                  Text(
                    h.label,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFF7DE8A),
                    ),
                  ),
                ],
              ),
            ),
        Text(
          gregorianLabel(_now),
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 13,
            color: Colors.white.withValues(alpha: 0.8),
          ),
        ),
        if (today != null && today.occasions.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final o in today.occasions)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                        color: const Color(0xFFF2D16B).withValues(alpha: 0.8)),
                    color: Colors.black.withValues(alpha: 0.12),
                  ),
                  child: Text(
                    o,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFF7DE8A),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _nextPrayer(PrayerState state, CalendarDay? today) {
    final glass = BoxDecoration(
      color: Colors.white.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
    );

    if (!state.known) {
      return Container(
        width: double.infinity,
        margin: const EdgeInsetsDirectional.only(end: 10),
        padding: const EdgeInsets.all(14),
        decoration: glass,
        child: Row(
          children: [
            Icon(
              widget.calendarFailed
                  ? Icons.cloud_off_rounded
                  : Icons.access_time_rounded,
              color: Colors.white70,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                widget.calendarFailed
                    ? 'تعذّر تحميل مواقيت الصلاة — اسحب الصفحة للتحديث'
                    : 'جارٍ تحميل مواقيت الصلاة…',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final next = state.nextPrayer!;
    final isFriday = next.at.weekday == DateTime.friday;
    final prayerName = next.key == 'dhuhr' && isFriday ? 'الجمعة' : next.name;
    final label = 'بقي على صلاة $prayerName';
    final hhmm =
        '${next.at.hour.toString().padLeft(2, '0')}:${next.at.minute.toString().padLeft(2, '0')}';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: widget.onOpenCalendar,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          margin: const EdgeInsetsDirectional.only(end: 10),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: glass,
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12.5,
                            color: Colors.white.withValues(alpha: 0.85),
                          ),
                        ),
                        Text(
                          '$prayerName · ${time12(hhmm)}',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      countdownLabel(state.remaining(_now)),
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SoftProgress(
                value: state.progress(_now),
                color: const Color(0xFFF2D16B),
                background: Colors.white.withValues(alpha: 0.18),
                height: 5,
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Spacer(),
                  Text(
                    'الروزنامة',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
                  ),
                  Icon(Icons.chevron_left_rounded,
                      size: 16, color: Colors.white.withValues(alpha: 0.9)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
