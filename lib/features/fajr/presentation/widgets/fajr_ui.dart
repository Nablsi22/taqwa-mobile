import 'dart:math' as math;
import 'package:flutter/material.dart';

/// «فرسان الفجر» identity: the night sky just before dawn, with the gold of
/// the first light on the horizon.
class FajrColors {
  FajrColors._();

  static const Color night = Color(0xFF0A1630);
  static const Color indigo = Color(0xFF1C2D5E);
  static const Color dawnViolet = Color(0xFF3B3570);
  static const Color gold = Color(0xFFF2C94C);
  static const Color goldDeep = Color(0xFFB8860B);
  static const Color goldSoft = Color(0xFFFFF4D6);
  static const Color surface = Color(0xFFF4F5FA);
  static const Color attended = Color(0xFF1E8449);

  static const LinearGradient sky = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [night, indigo, dawnViolet],
    stops: [0.0, 0.6, 1.0],
  );
}

/// Twinkling stars, a soft dawn glow on the horizon and a band of light that
/// sweeps across now and then. [t] runs 0 → 1 and repeats.
class FajrSkyPainter extends CustomPainter {
  FajrSkyPainter({required this.t, this.starCount = 18, this.sweep = true});

  final double t;
  final int starCount;
  final bool sweep;

  // Fixed pseudo-random positions so stars never jump between frames.
  static final List<Offset> _stars = List.generate(40, (i) {
    final r = math.Random(i * 7919 + 17);
    return Offset(r.nextDouble(), r.nextDouble() * 0.75);
  });
  static final List<double> _phase =
      List.generate(40, (i) => math.Random(i * 104729).nextDouble());

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // Dawn glow rising from the bottom edge, breathing slowly.
    final breathe = 0.5 + 0.5 * math.sin(t * 2 * math.pi);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, 1.6),
          radius: 1.2,
          colors: [
            FajrColors.gold.withValues(alpha: 0.22 + 0.12 * breathe),
            FajrColors.gold.withValues(alpha: 0.0),
          ],
        ).createShader(rect),
    );

    // Stars.
    final star = Paint();
    for (var i = 0; i < starCount && i < _stars.length; i++) {
      final twinkle =
          0.5 + 0.5 * math.sin((t + _phase[i]) * 2 * math.pi * 2);
      final p = Offset(_stars[i].dx * size.width, _stars[i].dy * size.height);
      final radius = i % 5 == 0 ? 1.6 : 1.0;
      star.color = Colors.white.withValues(alpha: 0.25 + 0.65 * twinkle);
      canvas.drawCircle(p, radius, star);
      if (i % 5 == 0 && twinkle > 0.8) {
        // A brief cross-shaped sparkle on the brightest stars.
        final s = Paint()
          ..color = Colors.white.withValues(alpha: (twinkle - 0.8) * 3)
          ..strokeWidth = 0.8;
        canvas.drawLine(p.translate(-4, 0), p.translate(4, 0), s);
        canvas.drawLine(p.translate(0, -4), p.translate(0, 4), s);
      }
    }

    // The light sweep: crosses during the first 35 % of each cycle, then
    // rests, so it reads as a deliberate glint rather than a flicker.
    if (sweep && t < 0.35) {
      final p = t / 0.35;
      final w = size.width;
      final x = -w * 0.4 + p * w * 1.8;
      canvas.save();
      canvas.clipRect(rect);
      final band = Rect.fromLTWH(x - w * 0.25, 0, w * 0.5, size.height);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            transform: const GradientRotation(-0.35),
            colors: [
              Colors.white.withValues(alpha: 0.0),
              FajrColors.goldSoft.withValues(alpha: 0.28),
              Colors.white.withValues(alpha: 0.0),
            ],
            stops: const [0.0, 0.5, 1.0],
          ).createShader(band),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(FajrSkyPainter old) => old.t != t;
}

/// The mosque logo in a white medallion with a breathing golden halo.
class FajrMedallion extends StatelessWidget {
  const FajrMedallion({super.key, required this.t, this.size = 50});

  final double t;
  final double size;

  @override
  Widget build(BuildContext context) {
    final glow = 0.5 + 0.5 * math.sin(t * 2 * math.pi);
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.06),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: SweepGradient(
          transform: GradientRotation(t * 2 * math.pi),
          colors: const [
            FajrColors.gold,
            FajrColors.goldSoft,
            FajrColors.goldDeep,
            FajrColors.gold,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: FajrColors.gold.withValues(alpha: 0.30 + 0.40 * glow),
            blurRadius: 10 + 10 * glow,
            spreadRadius: 1 + 2 * glow,
          ),
        ],
      ),
      child: Container(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
        ),
        padding: EdgeInsets.all(size * 0.08),
        child: ClipOval(
          child: Image.asset(
            'assets/images/mosque_logo.png',
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }
}

/// «فرسان الفجر» — the always-animated entry on the instructor's home.
class FajrKnightsButton extends StatefulWidget {
  const FajrKnightsButton({super.key, required this.onTap, this.points = 5});

  final VoidCallback onTap;
  final int points;

  @override
  State<FajrKnightsButton> createState() => _FajrKnightsButtonState();
}

class _FajrKnightsButtonState extends State<FajrKnightsButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4200),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'فرسان الفجر',
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          return Container(
            decoration: BoxDecoration(
              gradient: FajrColors.sky,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: FajrColors.gold.withValues(
                  alpha: 0.35 + 0.30 * (0.5 + 0.5 * math.sin(t * 2 * math.pi)),
                ),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: widget.onTap,
                  splashColor: FajrColors.gold.withValues(alpha: 0.2),
                  child: CustomPaint(
                    painter: FajrSkyPainter(t: t),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      child: Row(
                        children: [
                          FajrMedallion(t: t, size: 50),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ShaderMask(
                                  shaderCallback: (r) => LinearGradient(
                                    colors: const [
                                      FajrColors.goldDeep,
                                      FajrColors.goldSoft,
                                      FajrColors.gold,
                                    ],
                                    stops: [
                                      0,
                                      (t * 1.4).clamp(0.0, 1.0),
                                      1,
                                    ],
                                  ).createShader(r),
                                  child: const Text(
                                    'فرسان الفجر',
                                    style: TextStyle(
                                      fontFamily: 'ArefRuqaa',
                                      fontSize: 22,
                                      height: 1.3,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                Text(
                                  'سجّل حضور صلاة الفجر · +${widget.points} نقاط لكل فجر',
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 11.5,
                                    color: Colors.white70,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.nightlight_round,
                            color: FajrColors.gold,
                            size: 20,
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: Colors.white70,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
