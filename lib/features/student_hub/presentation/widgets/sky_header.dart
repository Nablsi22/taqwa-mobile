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
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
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
              padding: EdgeInsets.fromLTRB(16, top + 10, 16, 46),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const TaqwaSloganPlate(),
                  const SizedBox(height: 14),
                  _greetingRow(),
                  const SizedBox(height: 4),
                  _dates(today),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _greetingRow() {
    final iconColor = Colors.white.withValues(alpha: 0.85);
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
                  fontSize: 12.5,
                  height: 1.4,
                  color: Colors.white.withValues(alpha: 0.75),
                ),
              ),
              Text(
                widget.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 21,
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
            visualDensity: VisualDensity.compact,
            onPressed: widget.onRefresh,
            icon: Icon(Icons.refresh_rounded, color: iconColor, size: 22),
          ),
        if (widget.onLogout != null)
          IconButton(
            tooltip: 'تسجيل الخروج',
            visualDensity: VisualDensity.compact,
            onPressed: widget.onLogout,
            icon: Icon(Icons.logout_rounded, color: iconColor, size: 21),
          ),
      ],
    );
  }

  /// One line: the Hijri date first, then the civil one; the day's
  /// occasions (from the calendar) under it.
  Widget _dates(CalendarDay? today) {
    final h = today?.hijri;
    const goldText = Color(0xFFF7DE8A);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          runSpacing: 2,
          children: [
            if (h != null) ...[
              const Icon(Icons.nightlight_round, size: 16, color: Color(0xFFF2D16B)),
              Text(
                h.label,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: goldText,
                ),
              ),
              Container(
                width: 4,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.5),
                  shape: BoxShape.circle,
                ),
              ),
            ],
            Text(
              gregorianLabel(_now),
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12.5,
                color: Colors.white.withValues(alpha: 0.82),
              ),
            ),
          ],
        ),
        if (today != null && today.occasions.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final o in today.occasions)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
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
                      color: goldText,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// «إلهي أنت مقصودي ورضاك مطلوبي» — the mosque's motto, the first line of the
// student's page: gold Ruqaa script in a framed plate, with a light that
// sweeps across it every few seconds.
// ═══════════════════════════════════════════════════════════════════════════

class TaqwaSloganPlate extends StatefulWidget {
  const TaqwaSloganPlate({super.key});

  static const String motto = 'إلهي أنت مقصودي ورضاك مطلوبي';

  @override
  State<TaqwaSloganPlate> createState() => _TaqwaSloganPlateState();
}

class _TaqwaSloganPlateState extends State<TaqwaSloganPlate>
    with SingleTickerProviderStateMixin {
  static const Color _gold = Color(0xFFF2D16B);
  static const Color _goldDeep = Color(0xFFD9AE3F);
  static const Color _goldLight = Color(0xFFFFF6D6);

  late final AnimationController _shine = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (still) {
      _shine
        ..stop()
        ..value = 1;
    } else if (!_shine.isAnimating) {
      _shine.repeat();
    }
  }

  @override
  void dispose() {
    _shine.dispose();
    super.dispose();
  }

  /// Gold, with a bright band crossing from right to left during the
  /// first 40% of each cycle, then resting.
  Shader _shader(Rect rect, double t) {
    final sweep = (t / 0.4).clamp(0.0, 1.0).toDouble();
    final p = 1.25 - sweep * 1.5; // 1.25 → −0.25
    double at(double x) => x.clamp(0.0, 1.0).toDouble();
    return LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: const [_goldDeep, _gold, _goldLight, _gold, _goldDeep],
      stops: [0, at(p - 0.14), at(p), at(p + 0.14), 1],
    ).createShader(rect);
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.scale(scale: 0.94 + 0.06 * v, child: child),
      ),
      child: Semantics(
        header: true,
        label: TaqwaSloganPlate.motto,
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _gold.withValues(alpha: 0.5)),
            boxShadow: [
              BoxShadow(
                color: _gold.withValues(alpha: 0.16),
                blurRadius: 22,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                height: 10,
                width: double.infinity,
                child: CustomPaint(painter: _OrnamentRulePainter(_gold)),
              ),
              AnimatedBuilder(
                animation: _shine,
                builder: (context, child) => ShaderMask(
                  blendMode: BlendMode.srcIn,
                  shaderCallback: (rect) => _shader(rect, _shine.value),
                  child: child,
                ),
                child: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    TaqwaSloganPlate.motto,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'ArefRuqaa',
                      fontSize: 27,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      height: 1.55,
                    ),
                  ),
                ),
              ),
              const SizedBox(
                height: 10,
                width: double.infinity,
                child: CustomPaint(painter: _OrnamentRulePainter(_gold)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ── ◆ ── : a gold rule fading out to both sides, a diamond at its middle.
class _OrnamentRulePainter extends CustomPainter {
  const _OrnamentRulePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final reach = size.width * 0.42;

    for (final dir in const [-1.0, 1.0]) {
      final a = Offset(cx + dir * 16, cy);
      final b = Offset(cx + dir * reach, cy);
      canvas.drawLine(
        a,
        b,
        Paint()
          ..strokeWidth = 1
          ..shader = LinearGradient(
            // From the diamond outwards, whichever side this is.
            begin: dir > 0 ? Alignment.centerLeft : Alignment.centerRight,
            end: dir > 0 ? Alignment.centerRight : Alignment.centerLeft,
            colors: [color.withValues(alpha: 0.9), color.withValues(alpha: 0)],
          ).createShader(Rect.fromPoints(a, b)),
      );
      canvas.drawCircle(
          Offset(cx + dir * 10, cy), 1.4, Paint()..color = color.withValues(alpha: 0.9));
    }
    final d = Path()
      ..moveTo(cx, cy - 4)
      ..lineTo(cx + 4, cy)
      ..lineTo(cx, cy + 4)
      ..lineTo(cx - 4, cy)
      ..close();
    canvas.drawPath(d, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_OrnamentRulePainter old) => old.color != color;
}
