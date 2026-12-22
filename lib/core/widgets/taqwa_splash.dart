import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'system_nav_guard.dart';

// ═══════════════════════════════════════════════════════════════════════════
// The opening screen: the mosque inside a mihrab arch drawn in gold, the
// mosque's name in gold calligraphy, and its motto.
//
// web/index.html draws the same screen in HTML while the web app downloads,
// point for point (same sizes, colours, spacing and timings), so the moment
// the app takes over is invisible. Change one, change the other.
// ═══════════════════════════════════════════════════════════════════════════

class _C {
  _C._();

  static const bgTop = Color(0xFF061021);
  static const bgMid = Color(0xFF0A1A31);
  static const bgBottom = Color(0xFF0F2C4E);
  static const gold = Color(0xFFE3BE5A);
  static const goldDeep = Color(0xFFB8892B);
  static const goldLight = Color(0xFFFFF1C2);
  static const motto = Color(0xFFEBCB78);
}

/// Sizes shared with web/index.html.
class _M {
  _M._();

  static const archW = 220.0;
  static const archH = 276.0;
  static const mosqueW = 172.0;
  static const mosqueBottom = 6.0;
  static const titleW = 240.0;
  static const titleH = 97.0;
  static const ruleW = 180.0;
  static const barW = 132.0;
}

class TaqwaSplash extends StatefulWidget {
  const TaqwaSplash({super.key, this.animateIn = !kIsWeb});

  /// Play the opening animation. On the web the HTML splash has already
  /// played it, so the app starts on its last frame.
  final bool animateIn;

  @override
  State<TaqwaSplash> createState() => _TaqwaSplashState();
}

class _TaqwaSplashState extends State<TaqwaSplash>
    with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );
  late final AnimationController _shine = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  Timer? _slowTimer;
  bool _slow = false;
  bool _started = false;

  // Each piece's share of the 1.8 s opening (ms / 1800).
  late final _outer = _part(0, 900, const Cubic(0.65, 0, 0.35, 1));
  late final _inner = _part(120, 1020, const Cubic(0.65, 0, 0.35, 1));
  late final _niche = _part(350, 1150);
  late final _finial = _part(750, 1150);
  late final _base = _part(600, 1100);
  late final _mosque = _part(300, 1100, const Cubic(0.2, 0.7, 0.2, 1));
  late final _title = _part(700, 1400);
  late final _rule = _part(1000, 1600);
  late final _motto = _part(1050, 1650);
  late final _bar = _part(1300, 1800);

  Animation<double> _part(int from, int to, [Curve curve = Curves.easeOut]) =>
      CurvedAnimation(
        parent: _intro,
        curve: Interval(from / 1800, to / 1800, curve: curve),
      );

  @override
  void initState() {
    super.initState();
    SystemNavGuard.useDark(_C.bgBottom);
    _slowTimer = Timer(const Duration(seconds: 6), () {
      if (mounted) setState(() => _slow = true);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final still = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (still || !widget.animateIn) {
      _intro.value = 1;
    } else {
      _intro.forward();
    }
    if (!still) {
      // The shine waits for the title, as in the HTML.
      Future.delayed(Duration(milliseconds: widget.animateIn ? 1400 : 0), () {
        if (mounted) _shine.repeat();
      });
      _sweep.repeat();
    }
  }

  @override
  void dispose() {
    SystemNavGuard.release();
    _slowTimer?.cancel();
    _intro.dispose();
    _shine.dispose();
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _C.bgTop,
        body: Semantics(
          label: 'جارٍ تحميل تطبيق جامع التقوى',
          child: Stack(
            fit: StackFit.expand,
            children: [
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [_C.bgTop, _C.bgMid, _C.bgBottom],
                    stops: [0, 0.45, 1],
                  ),
                ),
              ),
              const _Pattern(),
              const _Glow(),
              SafeArea(child: _column()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _column() {
    return Column(
      children: [
        const Spacer(flex: 5),
        SizedBox(
          width: _M.archW,
          height: _M.archH,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _intro,
                  builder: (context, _) => CustomPaint(
                    painter: _ArchPainter(
                      outer: _outer.value,
                      inner: _inner.value,
                      niche: _niche.value,
                      finial: _finial.value,
                      base: _base.value,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: (_M.archW - _M.mosqueW) / 2,
                bottom: _M.mosqueBottom,
                width: _M.mosqueW,
                child: AnimatedBuilder(
                  animation: _mosque,
                  builder: (context, child) => Opacity(
                    opacity: _mosque.value,
                    child: Transform.translate(
                      offset: Offset(0, 10 * (1 - _mosque.value)),
                      child: child,
                    ),
                  ),
                  child: Image.asset(
                    'assets/images/splash_mosque.png',
                    width: _M.mosqueW,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.medium,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 26),
        AnimatedBuilder(
          animation: Listenable.merge([_title, _shine]),
          builder: (context, child) => Opacity(
            opacity: _title.value,
            child: Transform.scale(
              scale: 0.96 + 0.04 * _title.value,
              child: ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (r) => _titleShader(r, _shine.value),
                child: child,
              ),
            ),
          ),
          child: Image.asset(
            'assets/images/splash_title.png',
            width: _M.titleW,
            height: _M.titleH,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
          ),
        ),
        const SizedBox(height: 14),
        FadeTransition(
          opacity: _rule,
          child: const SizedBox(
            width: _M.ruleW,
            height: 10,
            child: CustomPaint(painter: _RulePainter()),
          ),
        ),
        const SizedBox(height: 10),
        FadeTransition(
          opacity: _motto,
          child: const Text(
            'إلهي أنت مقصودي ورضاك مطلوبي',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'ArefRuqaa',
              fontWeight: FontWeight.bold,
              fontSize: 22,
              height: 1.6,
              color: _C.motto,
            ),
          ),
        ),
        const Spacer(flex: 6),
        FadeTransition(
          opacity: _bar,
          child: SizedBox(
            width: _M.barW,
            height: 2.5,
            child: AnimatedBuilder(
              animation: _sweep,
              builder: (context, _) => CustomPaint(
                painter: _BarPainter(_sweep.isAnimating ? _sweep.value : null),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 20,
          child: AnimatedOpacity(
            opacity: _slow ? 1 : 0,
            duration: const Duration(milliseconds: 600),
            child: Text(
              'يُجهَّز التطبيق لأول مرة، لحظات…',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 12,
                height: 20 / 12,
                color: Colors.white.withValues(alpha: 0.5),
              ),
            ),
          ),
        ),
        const SizedBox(height: 34),
      ],
    );
  }

  /// Gold, with a light band crossing during the first 45% of each cycle
  /// (the HTML moves a 300%-wide gradient from its right edge to its left).
  Shader _titleShader(Rect r, double t) {
    final moving = (t / 0.45).clamp(0.0, 1.0).toDouble();
    final eased = Curves.easeInOut.transform(moving);
    final shift = 2 * r.width * (1 - eased); // 100% → 0%
    final wide = Rect.fromLTWH(r.left - shift, r.top, r.width * 3, r.height);
    return const LinearGradient(
      begin: Alignment(-1, -0.18),
      end: Alignment(1, 0.18),
      colors: [_C.goldDeep, _C.gold, _C.goldLight, _C.gold, _C.goldDeep],
      stops: [0, 0.30, 0.46, 0.62, 1],
    ).createShader(wide);
  }
}

/// The mihrab: an outer and an inner pointed arch drawn on, the niche
/// filled in, a diamond finial and the gold base line.
class _ArchPainter extends CustomPainter {
  _ArchPainter({
    required this.outer,
    required this.inner,
    required this.niche,
    required this.finial,
    required this.base,
  });

  final double outer;
  final double inner;
  final double niche;
  final double finial;
  final double base;

  // The same curves as the SVG in web/index.html (a 220 × 276 box).
  static Path _arch(double l, double r, double spring, double c1, double cx1,
      double cy, double top) {
    return Path()
      ..moveTo(l, 276)
      ..lineTo(l, spring)
      ..cubicTo(l, c1, cx1, cy, 110, top)
      ..cubicTo(220 - cx1, cy, r, c1, r, spring)
      ..lineTo(r, 276);
  }

  static final Path _outerPath = _arch(1, 219, 126.3, 60.3, 60.4, 35.2, 15.2);
  static final Path _innerPath = _arch(10, 210, 129.0, 63.0, 64.0, 46.5, 26.5);

  static void _drawOn(Canvas canvas, Path path, double t, Paint paint) {
    if (t <= 0) return;
    for (final m in path.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * t), paint);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (niche > 0) {
      final fill = Path.from(_innerPath)..close();
      canvas.drawPath(
        fill,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, 26.5),
            const Offset(0, 276),
            [
              const Color(0xFF0B1D38).withValues(alpha: 0.7 * niche),
              const Color(0xFF1D4573).withValues(alpha: 0.55 * niche),
            ],
          ),
      );
    }
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    _drawOn(canvas, _outerPath, outer, stroke
      ..color = _C.gold
      ..strokeWidth = 1.6);
    _drawOn(canvas, _innerPath, inner, stroke
      ..color = _C.gold.withValues(alpha: 0.38)
      ..strokeWidth = 1);
    if (finial > 0) {
      final d = Path()
        ..moveTo(110, 0)
        ..lineTo(114, 6)
        ..lineTo(110, 12)
        ..lineTo(106, 6)
        ..close();
      canvas.drawPath(d, Paint()..color = _C.gold.withValues(alpha: finial));
    }
    if (base > 0) {
      canvas.drawLine(
        const Offset(-14, 276),
        const Offset(234, 276),
        Paint()
          ..color = _C.gold.withValues(alpha: base)
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_ArchPainter o) =>
      o.outer != outer ||
      o.inner != inner ||
      o.niche != niche ||
      o.finial != finial ||
      o.base != base;
}

/// ── • ◆ • ── under the name.
class _RulePainter extends CustomPainter {
  const _RulePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final strong = _C.gold.withValues(alpha: 0.9);
    final clear = _C.gold.withValues(alpha: 0);
    canvas.drawRect(
      const Rect.fromLTWH(6, 4.5, 68, 1),
      Paint()
        ..shader = ui.Gradient.linear(
            const Offset(74, 0), const Offset(6, 0), [strong, clear]),
    );
    canvas.drawRect(
      const Rect.fromLTWH(106, 4.5, 68, 1),
      Paint()
        ..shader = ui.Gradient.linear(
            const Offset(106, 0), const Offset(174, 0), [strong, clear]),
    );
    final dot = Paint()..color = _C.gold;
    canvas.drawCircle(const Offset(80, 5), 1.4, dot);
    canvas.drawCircle(const Offset(100, 5), 1.4, dot);
    canvas.drawPath(
      Path()
        ..moveTo(90, 1)
        ..lineTo(94, 5)
        ..lineTo(90, 9)
        ..lineTo(86, 5)
        ..close(),
      dot,
    );
  }

  @override
  bool shouldRepaint(_RulePainter old) => false;
}

/// A thin track with a light running right to left; [t] null = still.
class _BarPainter extends CustomPainter {
  _BarPainter(this.t);

  final double? t;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(3));
    canvas.save();
    canvas.clipRRect(r);
    canvas.drawRect(Offset.zero & size, Paint()..color = _C.gold.withValues(alpha: 0.14));
    final w = size.width * 0.4;
    final p = t == null ? 0.5 : Curves.easeInOut.transform(t!);
    final left = size.width - p * (size.width + w); // 100% → −40%
    canvas.drawRect(
      Rect.fromLTWH(left, 0, w, size.height),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(left, 0),
          Offset(left + w, 0),
          [_C.gold.withValues(alpha: 0), _C.gold, _C.gold.withValues(alpha: 0)],
          [0, 0.5, 1],
        ),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BarPainter o) => o.t != t;
}

/// The faint eight-pointed-star lattice, fading out from the middle.
class _Pattern extends StatelessWidget {
  const _Pattern();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (r) => const RadialGradient(
          center: Alignment(0, -0.2),
          radius: 0.8,
          colors: [Colors.black, Colors.transparent],
          stops: [0, 0.75],
        ).createShader(r),
        child: const Opacity(
          opacity: 0.055,
          child: CustomPaint(painter: _LatticePainter(), size: Size.infinite),
        ),
      ),
    );
  }
}

class _LatticePainter extends CustomPainter {
  const _LatticePainter();

  static const double _tile = 72;

  static final Path _cell = () {
    final p = Path()
      ..moveTo(36, 6)
      ..lineTo(44.5, 27.5)
      ..lineTo(66, 36)
      ..lineTo(44.5, 44.5)
      ..lineTo(36, 66)
      ..lineTo(27.5, 44.5)
      ..lineTo(6, 36)
      ..lineTo(27.5, 27.5)
      ..close()
      ..moveTo(15, 15)
      ..lineTo(36, 23)
      ..lineTo(57, 15)
      ..lineTo(49, 36)
      ..lineTo(57, 57)
      ..lineTo(36, 49)
      ..lineTo(15, 57)
      ..lineTo(23, 36)
      ..close()
      ..addOval(Rect.fromCircle(center: const Offset(36, 36), radius: 6));
    return p;
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = _C.gold;
    // Tiles centred on the screen, as `background-position: center`.
    final x0 = (size.width / 2 - _tile / 2) % _tile - _tile;
    final y0 = (size.height / 2 - _tile / 2) % _tile - _tile;
    for (var y = y0; y < size.height; y += _tile) {
      for (var x = x0; x < size.width; x += _tile) {
        canvas.drawPath(_cell.shift(Offset(x, y)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_LatticePainter old) => false;
}

/// The warm light behind the arch.
class _Glow extends StatelessWidget {
  const _Glow();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, box) => Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: box.maxWidth / 2 - 280,
              top: box.maxHeight * 0.38 - 280,
              width: 560,
              height: 560,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    // CSS `circle` reaches the corners: 396 px of 560.
                    radius: 0.707,
                    colors: [
                      Color(0x26E3BE5A), // 0.15
                      Color(0x0DE3BE5A), // 0.05
                      Color(0x00E3BE5A),
                    ],
                    stops: [0, 0.35, 0.68],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
