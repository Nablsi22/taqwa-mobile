import 'dart:math' as math;

import 'package:flutter/material.dart';

/// «بيت الطالب» palette: the mosque's blue, a warm sand page, gold for what
/// is earned, emerald for what is done.
class HubColors {
  HubColors._();

  static const Color ink = Color(0xFF0B2236);
  static const Color dome = Color(0xFF1B4F72);
  static const Color domeDeep = Color(0xFF123A57);
  static const Color sky = Color(0xFF2E86C1);
  static const Color gold = Color(0xFFC9A227);
  static const Color goldDeep = Color(0xFF9C7A12);
  static const Color goldSoft = Color(0xFFF7EDCB);
  static const Color emerald = Color(0xFF12805C);
  static const Color emeraldSoft = Color(0xFFE2F3EB);
  static const Color rose = Color(0xFFC0392B);
  static const Color roseSoft = Color(0xFFFBE9E7);
  static const Color violet = Color(0xFF5B3E96);
  static const Color sand = Color(0xFFF7F4EE);
  static const Color line = Color(0xFFECE6DA);
  static const Color muted = Color(0xFF6B7785);

  static List<BoxShadow> shadow([Color c = const Color(0xFF0B2236)]) => [
        BoxShadow(
          color: c.withValues(alpha: 0.07),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ];
}

const TextStyle hubTitle = TextStyle(
  fontFamily: 'Cairo',
  fontSize: 16,
  fontWeight: FontWeight.bold,
  color: HubColors.ink,
);

const TextStyle hubBody = TextStyle(
  fontFamily: 'Cairo',
  fontSize: 13,
  height: 1.5,
  color: HubColors.ink,
);

const TextStyle hubMuted = TextStyle(
  fontFamily: 'Cairo',
  fontSize: 12,
  color: HubColors.muted,
);

/// A white card with a hairline border and a soft shadow; tappable when
/// [onTap] is set.
class HubCard extends StatelessWidget {
  const HubCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.margin = const EdgeInsets.fromLTRB(16, 0, 16, 14),
    this.color = Colors.white,
    this.gradient,
    this.borderColor = HubColors.line,
    this.radius = 20,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final Color color;
  final Gradient? gradient;
  final Color borderColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    return Padding(
      padding: margin,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            color: gradient == null ? color : null,
            gradient: gradient,
            borderRadius: shape,
            border: Border.all(color: borderColor),
            boxShadow: HubColors.shadow(),
          ),
          child: InkWell(
            borderRadius: shape,
            onTap: onTap,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// Section heading: a tinted icon, a title and an optional action.
class HubSectionTitle extends StatelessWidget {
  const HubSectionTitle(
    this.title, {
    super.key,
    required this.icon,
    this.color = HubColors.dome,
    this.action,
    this.onAction,
    this.badge,
  });

  final String title;
  final IconData icon;
  final Color color;
  final String? action;
  final VoidCallback? onAction;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    return Padding(
      // Lines up with the cards' 16-point edge.
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 6),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 17, color: color),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              title,
              style: hubTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (badge != null) ...[const SizedBox(width: 6), badge!],
          const Spacer(),
          if (action != null)
            TextButton(
              onPressed: onAction,
              child: Text(
                action!,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Slides and fades its child in once, when first built. A higher [index]
/// arrives a little later, so a page builds up row by row.
class Reveal extends StatelessWidget {
  const Reveal({super.key, required this.child, this.index = 0});

  final Widget child;
  final int index;

  @override
  Widget build(BuildContext context) {
    final i = index.clamp(0, 10).toInt();
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + 70 * i),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, 22 * (1 - v)),
          child: child,
        ),
      ),
    );
  }
}

/// A whole number that counts up to its value (and on to the next one).
class AnimatedCount extends StatelessWidget {
  const AnimatedCount({
    super.key,
    required this.value,
    this.style,
    this.duration = const Duration(milliseconds: 900),
  });

  final int value;
  final TextStyle? style;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => Text(
        '${v.round()}',
        style: style,
        textDirection: TextDirection.ltr,
      ),
    );
  }
}

/// A small dot that softly pulses (someone is online, something is new).
class PulseDot extends StatefulWidget {
  const PulseDot({super.key, this.color = HubColors.emerald, this.size = 9});

  final Color color;
  final double size;

  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return SizedBox(
      width: s * 2.2,
      height: s * 2.2,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          return Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: s * (1 + 1.2 * t),
                height: s * (1 + 1.2 * t),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color.withValues(alpha: 0.35 * (1 - t)),
                ),
              ),
              Container(
                width: s,
                height: s,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color,
                  border: Border.all(color: Colors.white, width: 1.4),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// A round avatar with a person's first letter, coloured by their name.
class InitialAvatar extends StatelessWidget {
  const InitialAvatar({
    super.key,
    required this.name,
    this.size = 40,
    this.online = false,
  });

  final String name;
  final double size;
  final bool online;

  static const _palette = [
    Color(0xFF1B4F72),
    Color(0xFF12805C),
    Color(0xFF5B3E96),
    Color(0xFFB9770E),
    Color(0xFF2E86C1),
    Color(0xFFA93226),
    Color(0xFF117A65),
  ];

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    final letter = trimmed.isEmpty ? '؟' : trimmed.characters.first;
    final color =
        _palette[trimmed.codeUnits.fold<int>(0, (a, b) => a + b) % _palette.length];
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [color, Color.lerp(color, Colors.black, 0.25)!],
              ),
            ),
            child: Text(
              letter,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: size * 0.42,
                fontWeight: FontWeight.bold,
                color: Colors.white,
                height: 1.1,
              ),
            ),
          ),
          if (online)
            PositionedDirectional(
              bottom: -1,
              start: -1,
              child: Container(
                width: size * 0.3,
                height: size * 0.3,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: HubColors.emerald,
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A thin, rounded progress bar that fills smoothly.
class SoftProgress extends StatelessWidget {
  const SoftProgress({
    super.key,
    required this.value,
    this.color = HubColors.emerald,
    this.background = const Color(0xFFEFEAE0),
    this.height = 8,
  });

  final double value;
  final Color color;
  final Color background;
  final double height;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.clamp(0.0, 1.0).toDouble()),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => ClipRRect(
        borderRadius: BorderRadius.circular(height),
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: Stack(
            children: [
              Positioned.fill(child: ColoredBox(color: background)),
              FractionallySizedBox(
                alignment: AlignmentDirectional.centerStart,
                widthFactor: v,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [color.withValues(alpha: 0.75), color],
                    ),
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A mosque skyline — dome, minarets and small domes — for the bottom of a
/// sky. Painted in [color], usually a translucent dark.
class MosqueSkylinePainter extends CustomPainter {
  const MosqueSkylinePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final p = Paint()..color = color;
    final base = h;
    final path = Path();

    // Ground line.
    path.addRect(Rect.fromLTWH(0, base - h * 0.16, w, h * 0.16));

    // Main hall with its dome.
    final hallL = w * 0.36;
    final hallR = w * 0.64;
    final hallTop = base - h * 0.42;
    path.addRect(Rect.fromLTRB(hallL, hallTop, hallR, base));
    final domeR = (hallR - hallL) * 0.36;
    final cx = w * 0.5;
    path.addOval(Rect.fromCircle(center: Offset(cx, hallTop), radius: domeR));
    // Dome spire.
    path.addRect(Rect.fromLTWH(cx - 1.2, hallTop - domeR - h * 0.12, 2.4, h * 0.12));
    path.addOval(Rect.fromCircle(
      center: Offset(cx, hallTop - domeR - h * 0.13),
      radius: 2.6,
    ));

    // Side wings with small domes.
    for (final s in [-1.0, 1.0]) {
      final wingC = cx + s * w * 0.2;
      final wingTop = base - h * 0.3;
      path.addRect(Rect.fromLTRB(wingC - w * 0.07, wingTop, wingC + w * 0.07, base));
      path.addOval(Rect.fromCircle(center: Offset(wingC, wingTop), radius: w * 0.045));
    }

    // Two minarets.
    for (final s in [-1.0, 1.0]) {
      final mx = cx + s * w * 0.33;
      final mw = math.max(5.0, w * 0.022);
      final top = base - h * 0.86;
      path.addRect(Rect.fromLTWH(mx - mw / 2, top, mw, base - top));
      // Balcony.
      path.addRect(Rect.fromLTWH(mx - mw, top + h * 0.18, mw * 2, h * 0.035));
      // Pointed cap.
      path.moveTo(mx - mw * 0.8, top);
      path.lineTo(mx, top - h * 0.1);
      path.lineTo(mx + mw * 0.8, top);
      path.close();
    }

    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(MosqueSkylinePainter old) => old.color != color;
}
