import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../data/hub_api.dart';
import '../../data/hub_models.dart';

// ═══════════════════════════════════════════════════════════════════════════
// «المناسبات» — the admin's greeting for the day, with decorations that ship
// inside the app (lanterns, bunting, balloons, stars) in one of six colour
// schemes. The server only chooses which, so a new occasion needs no update.
// ═══════════════════════════════════════════════════════════════════════════

/// A colour scheme: the card's gradient and the colour its ornaments glow in.
class OccasionPalette {
  const OccasionPalette(this.label, this.colors, this.accent, this.light);

  final String label;
  final List<Color> colors;
  final Color accent;
  final Color light;

  static const Map<String, OccasionPalette> all = {
    'NIGHT': OccasionPalette(
      'ليلي',
      [Color(0xFF0B1E3A), Color(0xFF1B3A6B), Color(0xFF2C4F86)],
      Color(0xFFF4D27A),
      Color(0xFF9FB8E0),
    ),
    'GOLD': OccasionPalette(
      'ذهبي',
      [Color(0xFF6B4700), Color(0xFFA87A0C), Color(0xFFD9A63E)],
      Color(0xFFFFF1C9),
      Color(0xFFFFD98A),
    ),
    'EMERALD': OccasionPalette(
      'زمردي',
      [Color(0xFF083D2E), Color(0xFF0F6E50), Color(0xFF239C74)],
      Color(0xFFF4D27A),
      Color(0xFFA8E6CF),
    ),
    'ROSE': OccasionPalette(
      'وردي',
      [Color(0xFF6E1A35), Color(0xFFA33656), Color(0xFFD5708A)],
      Color(0xFFFFE3B3),
      Color(0xFFFFC2CF),
    ),
    'VIOLET': OccasionPalette(
      'بنفسجي',
      [Color(0xFF26154F), Color(0xFF4E338A), Color(0xFF7D60BC)],
      Color(0xFFF4D27A),
      Color(0xFFD2C2F2),
    ),
    'SKY': OccasionPalette(
      'سماوي',
      [Color(0xFF0D4269), Color(0xFF2479B5), Color(0xFF55A6DC)],
      Color(0xFFFFF2B0),
      Color(0xFFCDE8FA),
    ),
  };

  static OccasionPalette of(String key) => all[key] ?? all['NIGHT']!;
}

/// The decorations, with the names the admin picks from.
const Map<String, String> occasionDecorNames = {
  'RAMADAN': 'فوانيس وهلال',
  'EID': 'زينة وبالونات',
  'STARS': 'هلال ونجوم',
  'CELEBRATION': 'زينة وقصاصات ملونة',
  'HIJRI_YEAR': 'هلال كبير',
  'NONE': 'بدون زينة',
};

const Map<String, IconData> occasionDecorIcons = {
  'RAMADAN': Icons.light_rounded,
  'EID': Icons.celebration_rounded,
  'STARS': Icons.auto_awesome_rounded,
  'CELEBRATION': Icons.festival_rounded,
  'HIJRI_YEAR': Icons.nightlight_round,
  'NONE': Icons.text_fields_rounded,
};

/// The greeting card at the top of «يومي».
class OccasionBanner extends StatefulWidget {
  const OccasionBanner({
    super.key,
    required this.occasion,
    this.imageBytes,
    this.margin = const EdgeInsets.fromLTRB(16, 0, 16, 14),
  });

  final HubOccasion occasion;

  /// A picture not yet uploaded (the admin's preview); otherwise the
  /// occasion's own picture is fetched.
  final Uint8List? imageBytes;
  final EdgeInsetsGeometry margin;

  @override
  State<OccasionBanner> createState() => _OccasionBannerState();
}

class _OccasionBannerState extends State<OccasionBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (still) {
      _t.stop();
      _t.value = 0.2;
    } else if (!_t.isAnimating) {
      _t.repeat();
    }
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.occasion;
    final p = OccasionPalette.of(o.palette);
    final decorated = o.decor != 'NONE';
    final hasBunting = o.decor == 'EID' || o.decor == 'CELEBRATION';
    final hasImage = widget.imageBytes != null || o.imageVersion != null;

    return Container(
      margin: widget.margin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: p.colors,
        ),
        boxShadow: [
          BoxShadow(
            color: p.colors.first.withValues(alpha: 0.28),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LayoutBuilder(
              builder: (context, box) {
                final reserve = decorated ? box.maxWidth * 0.34 : 20.0;
                return Stack(
                  children: [
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: AnimatedBuilder(
                          animation: _t,
                          builder: (context, _) => CustomPaint(
                            painter: OccasionDecorPainter(
                              decor: o.decor,
                              palette: p,
                              t: _t.value,
                            ),
                          ),
                        ),
                      ),
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 136),
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                            reserve, hasBunting ? 38 : 22, 20, hasImage ? 12 : 22),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              o.title,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 23,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                                height: 1.35,
                                shadows: [
                                  Shadow(
                                    color: Colors.black.withValues(alpha: 0.25),
                                    blurRadius: 8,
                                  ),
                                ],
                              ),
                            ),
                            if (o.message != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                o.message!,
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 14,
                                  height: 1.65,
                                  color: Colors.white.withValues(alpha: 0.92),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            if (hasImage)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: _OccasionImage(
                  id: o.id,
                  version: o.imageVersion,
                  bytes: widget.imageBytes,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _OccasionImage extends StatefulWidget {
  const _OccasionImage({required this.id, this.version, this.bytes});

  final String id;
  final int? version;
  final Uint8List? bytes;

  @override
  State<_OccasionImage> createState() => _OccasionImageState();
}

class _OccasionImageState extends State<_OccasionImage> {
  Uint8List? _bytes;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_OccasionImage old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id ||
        old.version != widget.version ||
        old.bytes != widget.bytes) {
      _load();
    }
  }

  Future<void> _load() async {
    if (widget.bytes != null) {
      setState(() {
        _bytes = widget.bytes;
        _failed = false;
      });
      return;
    }
    final v = widget.version;
    if (v == null) return;
    try {
      final b = await HubApi().occasionImage(widget.id, v);
      if (mounted) setState(() => _bytes = b);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return const SizedBox.shrink();
    final b = _bytes;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 400),
        child: b == null
            ? Container(
                key: const ValueKey('wait'),
                height: 140,
                color: Colors.white.withValues(alpha: 0.12),
              )
            : ConstrainedBox(
                key: ValueKey(b.hashCode),
                constraints: const BoxConstraints(maxHeight: 320),
                child: Image.memory(
                  b,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
      ),
    );
  }
}

/// Paints one of the built-in decorations; [t] runs 0 → 1 and loops
/// seamlessly (every motion is a whole number of cycles per loop).
class OccasionDecorPainter extends CustomPainter {
  OccasionDecorPainter({
    required this.decor,
    required this.palette,
    required this.t,
  });

  final String decor;
  final OccasionPalette palette;
  final double t;

  static const double _tau = math.pi * 2;

  @override
  void paint(Canvas canvas, Size size) {
    switch (decor) {
      case 'RAMADAN':
        _stars(canvas, size, 16, 0.55);
        _crescent(canvas, Offset(size.width * 0.07, size.height * 0.78),
            size.height * 0.13);
        _lantern(canvas, size, size.width * 0.12, 30, 15, 0.0);
        _lantern(canvas, size, size.width * 0.235, 58, 19, 0.33);
        _lantern(canvas, size, size.width * 0.30, 22, 13, 0.66);
      case 'EID':
        _stars(canvas, size, 10, 0.45);
        _balloons(canvas, size);
        _bunting(canvas, size);
      case 'STARS':
        _stars(canvas, size, 26, 0.85);
        _crescent(canvas, Offset(size.width * 0.17, size.height * 0.42),
            size.height * 0.2);
      case 'CELEBRATION':
        _confetti(canvas, size);
        _bunting(canvas, size);
      case 'HIJRI_YEAR':
        _stars(canvas, size, 22, 0.7);
        _crescent(canvas, Offset(size.width * 0.16, size.height * 0.5),
            size.height * 0.3);
      default:
        _stars(canvas, size, 8, 0.25);
    }
  }

  double _wave(double cycles, double phase) =>
      math.sin(_tau * (t * cycles + phase));

  void _stars(Canvas canvas, Size size, int count, double strength) {
    final r = math.Random(11);
    final paint = Paint();
    for (var i = 0; i < count; i++) {
      final x = r.nextDouble() * size.width;
      final y = r.nextDouble() * size.height;
      final radius = 0.7 + r.nextDouble() * 1.3;
      final cycles = 1 + r.nextInt(3);
      final phase = r.nextDouble();
      final a = (0.25 + 0.75 * (0.5 + 0.5 * _wave(cycles.toDouble(), phase))) *
          strength;
      paint.color = Colors.white.withValues(alpha: a.clamp(0.0, 1.0).toDouble());
      if (radius > 1.6) {
        _sparkle(canvas, Offset(x, y), radius * 2.2, paint);
      } else {
        canvas.drawCircle(Offset(x, y), radius, paint);
      }
    }
  }

  void _sparkle(Canvas canvas, Offset c, double r, Paint paint) {
    final p = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(p, paint);
  }

  void _crescent(Canvas canvas, Offset c, double r) {
    final glow = Paint()
      ..color = palette.accent.withValues(alpha: 0.28 + 0.08 * _wave(1, 0))
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.6);
    canvas.drawCircle(c, r * 1.05, glow);
    final moon = Path.combine(
      PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: c, radius: r)),
      Path()
        ..addOval(Rect.fromCircle(
            center: c.translate(r * 0.42, -r * 0.18), radius: r * 0.86)),
    );
    canvas.drawPath(moon, Paint()..color = palette.accent);
  }

  /// A fanous hanging from the card's top edge, swinging gently.
  void _lantern(Canvas canvas, Size size, double x, double string, double s,
      double phase) {
    final swing = 0.07 * _wave(1, phase);
    final flicker = 0.5 + 0.5 * _wave(3, phase * 2);
    canvas.save();
    canvas.translate(x, 0);
    canvas.rotate(swing);

    final gold = palette.accent;
    final frame = Paint()
      ..color = Color.lerp(gold, Colors.black, 0.25)!
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeJoin = StrokeJoin.round;
    canvas.drawLine(
      Offset.zero,
      Offset(0, string),
      Paint()
        ..color = gold.withValues(alpha: 0.7)
        ..strokeWidth = 1,
    );

    final top = string;
    // Ring and dome.
    canvas.drawCircle(Offset(0, top + s * 0.08), s * 0.1, frame);
    final dome = Path()
      ..moveTo(0, top + s * 0.16)
      ..quadraticBezierTo(s * 0.42, top + s * 0.36, s * 0.42, top + s * 0.5)
      ..lineTo(-s * 0.42, top + s * 0.5)
      ..quadraticBezierTo(-s * 0.42, top + s * 0.36, 0, top + s * 0.16)
      ..close();
    canvas.drawPath(dome, Paint()..color = gold);

    // Body.
    final b0 = top + s * 0.5;
    final body = Path()
      ..moveTo(-s * 0.36, b0)
      ..lineTo(s * 0.36, b0)
      ..lineTo(s * 0.52, b0 + s * 0.55)
      ..lineTo(s * 0.36, b0 + s * 1.1)
      ..lineTo(-s * 0.36, b0 + s * 1.1)
      ..lineTo(-s * 0.52, b0 + s * 0.55)
      ..close();
    final light = Color.lerp(const Color(0xFFFFB347), const Color(0xFFFFE08A),
        flicker)!;
    canvas.drawCircle(
      Offset(0, b0 + s * 0.55),
      s * 1.1,
      Paint()
        ..color = light.withValues(alpha: 0.22 + 0.12 * flicker)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.7),
    );
    canvas.drawPath(body, Paint()..color = light);
    canvas.drawPath(body, frame);
    canvas.drawLine(Offset(0, b0), Offset(0, b0 + s * 1.1), frame);
    canvas.drawLine(Offset(-s * 0.52, b0 + s * 0.55),
        Offset(s * 0.52, b0 + s * 0.55), frame);

    // Base and drop.
    final base = Path()
      ..moveTo(-s * 0.36, b0 + s * 1.1)
      ..lineTo(s * 0.36, b0 + s * 1.1)
      ..lineTo(s * 0.18, b0 + s * 1.32)
      ..lineTo(-s * 0.18, b0 + s * 1.32)
      ..close();
    canvas.drawPath(base, Paint()..color = gold);
    canvas.drawCircle(
        Offset(0, b0 + s * 1.45), s * 0.09, Paint()..color = gold);
    canvas.restore();
  }

  /// Triangle flags strung across the top.
  void _bunting(Canvas canvas, Size size) {
    const sag = 14.0;
    const y0 = 4.0;
    double yAt(double x) {
      final u = x / size.width;
      return y0 + sag * 4 * u * (1 - u);
    }

    final rope = Path()..moveTo(0, yAt(0));
    for (var x = 0.0; x <= size.width; x += 8) {
      rope.lineTo(x, yAt(x));
    }
    canvas.drawPath(
      rope,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    final colors = [
      palette.accent,
      Colors.white.withValues(alpha: 0.9),
      palette.light,
      const Color(0xFFE74C3C).withValues(alpha: 0.85),
    ];
    const step = 26.0;
    var i = 0;
    for (var x = step / 2; x < size.width - 6; x += step, i++) {
      final y = yAt(x);
      final flutter = 2.0 * _wave(2, i * 0.13);
      final flag = Path()
        ..moveTo(x - 8, y)
        ..lineTo(x + 8, y)
        ..lineTo(x + flutter, y + 16)
        ..close();
      canvas.drawPath(flag, Paint()..color = colors[i % colors.length]);
    }
  }

  void _balloons(Canvas canvas, Size size) {
    const colors = [
      Color(0xFFF4D27A),
      Color(0xFFE74C3C),
      Color(0xFF5DADE2),
      Color(0xFF58D68D),
      Color(0xFFAF7AC5),
      Color(0xFFF5B041),
    ];
    final r = math.Random(5);
    for (var i = 0; i < 7; i++) {
      // Mostly in the left third, where no words are.
      final baseX = i < 5
          ? size.width * (0.04 + 0.27 * r.nextDouble())
          : size.width * (0.4 + 0.55 * r.nextDouble());
      final rad = (i < 5 ? 9.0 : 6.0) + r.nextDouble() * 4;
      final phase = r.nextDouble();
      final travel = size.height + rad * 5;
      final y = size.height + rad * 2 - ((t + phase) % 1.0) * travel;
      final x = baseX + 5 * _wave(2, phase);
      final c = colors[i % colors.length]
          .withValues(alpha: i < 5 ? 0.92 : 0.45);
      final string = Path()
        ..moveTo(x, y + rad * 1.2)
        ..quadraticBezierTo(x - 4, y + rad * 1.9, x + 1, y + rad * 2.8);
      canvas.drawPath(
        string,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9,
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, y), width: rad * 2, height: rad * 2.4),
        Paint()..color = c,
      );
      canvas.drawOval(
        Rect.fromCenter(
            center: Offset(x - rad * 0.35, y - rad * 0.45),
            width: rad * 0.5,
            height: rad * 0.7),
        Paint()..color = Colors.white.withValues(alpha: i < 5 ? 0.4 : 0.2),
      );
    }
  }

  void _confetti(Canvas canvas, Size size) {
    final colors = [
      palette.accent,
      Colors.white,
      palette.light,
      const Color(0xFFE74C3C),
      const Color(0xFF58D68D),
    ];
    final r = math.Random(3);
    final paint = Paint();
    for (var i = 0; i < 34; i++) {
      final x0 = r.nextDouble() * size.width;
      final phase = r.nextDouble();
      final fall = (t + phase) % 1.0;
      final y = -10 + fall * (size.height + 20);
      final x = x0 + 8 * _wave(2, phase);
      final words = x > size.width * 0.36;
      paint.color = colors[i % colors.length]
          .withValues(alpha: words ? 0.35 : 0.9);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(_tau * (t * (1 + i % 3) + phase));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: 4, height: 8),
            const Radius.circular(1)),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(OccasionDecorPainter old) =>
      old.t != t || old.decor != decor || old.palette != palette;
}

/// For the admin screen's preview of an unsaved occasion.
HubOccasion previewOccasion({
  required String id,
  required String decor,
  required String palette,
  required String title,
  String? message,
  int? imageVersion,
}) =>
    HubOccasion(
      id: id,
      decor: decor,
      palette: palette,
      title: title.trim().isEmpty ? 'عنوان المناسبة' : title.trim(),
      message: (message == null || message.trim().isEmpty) ? null : message.trim(),
      imageVersion: imageVersion,
    );
