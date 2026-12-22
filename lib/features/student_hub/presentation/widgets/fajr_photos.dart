import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../core/widgets/system_nav_guard.dart';
import '../../data/hub_api.dart';
import '../../data/hub_models.dart';
import '../../domain/damascus_clock.dart';
import 'hub_ui.dart';

// ═══════════════════════════════════════════════════════════════════════════
// «من أجواء الفجر» — the admin's pictures on the students' Fajr tab.
//
// Timing, one clock for everything:
//   • a picture rests for [_dwell]; the gold pill under it fills over that
//     same time, so the student sees when the next one comes;
//   • the turn to the next picture takes [_turn] on an ease-in-out curve;
//   • a touch stops the clock; it starts again [_resumeAfter] after the
//     last touch, from the beginning of the picture then showing;
//   • nothing moves while the tab is hidden, the app is in the background,
//     the full-screen viewer is open, or the phone asks for less motion.
// ═══════════════════════════════════════════════════════════════════════════

const Duration _dwell = Duration(milliseconds: 5200);
const Duration _turn = Duration(milliseconds: 750);
const Duration _resumeAfter = Duration(seconds: 7);
const Curve _turnCurve = Curves.easeInOutCubic;

/// Width of a card as a share of the row (the neighbours peek in).
const double _viewport = 0.86;

/// A picture is cropped to 16:10 in the carousel, whole in the viewer.
const double _aspect = 16 / 10;

/// '22 كانون الأول' (or with the year when it is not this year).
String _photoDate(DateTime utc) {
  final d = utc.add(Duration(minutes: DamascusClock.offsetMinutes));
  final now = DamascusClock.now();
  final label = gregorianLabel(d);
  return d.year == now.year ? label.replaceFirst(RegExp(r'\s\d{4}$'), '') : label;
}

class FajrPhotoCarousel extends StatefulWidget {
  const FajrPhotoCarousel({super.key, this.padding = const EdgeInsets.only(bottom: 16)});

  final EdgeInsetsGeometry padding;

  @override
  State<FajrPhotoCarousel> createState() => _FajrPhotoCarouselState();
}

class _FajrPhotoCarouselState extends State<FajrPhotoCarousel>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _api = HubApi();

  List<HubPhoto> _photos = const [];
  DateTime? _loadedAt;
  PageController? _pager;

  /// Fills 0 → 1 while a picture rests; at 1 the next one comes.
  late final AnimationController _clock =
      AnimationController(vsync: this, duration: _dwell)..addStatusListener(_onClock);

  int _page = 0;
  bool _visible = true;
  bool _foreground = true;
  bool _still = false;
  bool _touching = false;
  bool _viewerOpen = false;
  bool _turning = false;
  Timer? _resume;

  int get _n => _photos.length;
  int get _index => _n == 0 ? 0 : _page % _n;

  bool get _shouldRun =>
      _n > 1 &&
      _visible &&
      _foreground &&
      !_still &&
      !_touching &&
      !_viewerOpen &&
      !_turning &&
      _resume == null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final visible = TickerMode.of(context);
    if (visible && !_visible) {
      // Back on the tab: refresh what is a few minutes old.
      final at = _loadedAt;
      if (at == null || DateTime.now().difference(at) > const Duration(minutes: 5)) {
        _load();
      }
    }
    _visible = visible;
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _resume?.cancel();
    _clock.dispose();
    _pager?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await _api.photos();
      if (!mounted) return;
      final same = list.length == _photos.length &&
          List.generate(list.length, (i) => list[i].version == _photos[i].version)
              .every((x) => x);
      _loadedAt = DateTime.now();
      if (same) return;
      final old = _pager;
      setState(() {
        _photos = list;
        // Far from 0, so the loop runs both ways; a multiple of n, so it
        // starts on the newest picture.
        _page = list.length > 1 ? list.length * 1000 : 0;
        _pager = PageController(viewportFraction: _viewport, initialPage: _page);
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
      _clock.value = 0;
      _prefetch(0);
      _prefetch(1);
      _sync();
    } catch (_) {
      // No pictures today: the section simply does not show.
    }
  }

  void _prefetch(int i) {
    if (_n == 0) return;
    final p = _photos[i % _n];
    _api.photoBytes(p.id, p.version).catchError((_) => Uint8List(0));
  }

  // ── The clock ──

  void _sync() {
    if (!mounted) return;
    if (_shouldRun) {
      if (_clock.value >= 1) {
        _advance();
      } else if (!_clock.isAnimating) {
        _clock.forward();
      }
    } else if (_clock.isAnimating) {
      _clock.stop();
    }
  }

  void _onClock(AnimationStatus s) {
    if (s == AnimationStatus.completed && _shouldRun) _advance();
  }

  Future<void> _advance() async {
    final pager = _pager;
    if (pager == null || !pager.hasClients) return;
    _turning = true;
    try {
      await pager.animateToPage(_page + 1, duration: _turn, curve: _turnCurve);
    } finally {
      _turning = false;
    }
    _sync();
  }

  void _onPageChanged(int p) {
    setState(() => _page = p);
    _clock.value = 0;
    _prefetch(p + 1);
    _prefetch(p - 1);
  }

  void _hold() {
    _touching = true;
    _resume?.cancel();
    _resume = null;
    _sync();
  }

  void _release() {
    _touching = false;
    _resume?.cancel();
    _resume = Timer(_resumeAfter, () {
      _resume = null;
      _clock.value = 0;
      _sync();
    });
  }

  // ── Full screen ──

  Future<void> _open(int index) async {
    _viewerOpen = true;
    _sync();
    final last = await Navigator.of(context).push<int>(
      PageRouteBuilder<int>(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 320),
        reverseTransitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (_, _, _) => FajrPhotoViewer(photos: _photos, initial: index),
        transitionsBuilder: (_, a, _, child) {
          final c = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
          return FadeTransition(
            opacity: c,
            child: ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(c), child: child),
          );
        },
      ),
    );
    if (!mounted) return;
    _viewerOpen = false;
    // Come back on the picture last seen.
    final pager = _pager;
    if (last != null && last != _index && pager != null && pager.hasClients) {
      final target = _page - _index + last;
      pager.jumpToPage(target);
      _page = target;
    }
    _clock.value = 0;
    _sync();
  }

  // ── Layout ──

  @override
  Widget build(BuildContext context) {
    final pager = _pager;
    if (_n == 0 || pager == null) return const SizedBox.shrink();
    return Padding(
      padding: widget.padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const HubSectionTitle(
            'من أجواء الفجر',
            icon: Icons.photo_library_rounded,
            color: Color(0xFF1C2D5E),
          ),
          LayoutBuilder(
            builder: (context, box) {
              final cardW = box.maxWidth * _viewport;
              final height = cardW / _aspect;
              return SizedBox(
                height: height + 18, // room for the card's shadow
                child: Listener(
                  onPointerDown: (_) => _hold(),
                  onPointerUp: (_) => _release(),
                  onPointerCancel: (_) => _release(),
                  child: PageView.builder(
                    controller: pager,
                    itemCount: _n > 1 ? null : 1,
                    onPageChanged: _onPageChanged,
                    padEnds: true,
                    itemBuilder: (context, i) => _card(i, cardW, height),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 4),
          if (_n > 1) _indicator(),
        ],
      ),
    );
  }

  Widget _card(int page, double width, double height) {
    final photo = _photos[page % _n];
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return AnimatedBuilder(
      animation: _pager!,
      builder: (context, child) {
        final pager = _pager!;
        double pos = _page.toDouble();
        if (pager.hasClients && pager.position.hasContentDimensions) {
          pos = pager.page ?? pos;
        }
        final delta = (pos - page).clamp(-1.0, 1.0).toDouble();
        final away = delta.abs();
        return Opacity(
          opacity: 1 - 0.28 * away,
          child: Transform.scale(
            scale: 1 - 0.07 * away,
            child: _PhotoCard(
              photo: photo,
              index: page % _n,
              count: _n,
              width: width,
              height: height,
              // The picture lags behind its card: a little depth.
              parallax: (rtl ? -delta : delta) * width * 0.12,
              onTap: () => _open(page % _n),
            ),
          ),
        );
      },
    );
  }

  /// Dots for up to ten pictures, the current one a pill that fills with the
  /// clock; past ten, a single bar with «3 / 14».
  Widget _indicator() {
    return AnimatedBuilder(
      animation: _clock,
      builder: (context, _) {
        if (_n > 10) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 120,
                child: SoftProgress(
                  value: (_index + _clock.value) / _n,
                  color: FajrPhotoColors.gold,
                  background: HubColors.line,
                  height: 4,
                ),
              ),
              const SizedBox(width: 10),
              Text('${_index + 1} / $_n', style: hubMuted),
            ],
          );
        }
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < _n; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutCubic,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _index ? 26 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: i == _index
                      ? FajrPhotoColors.gold.withValues(alpha: 0.25)
                      : FajrPhotoColors.indigo.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: i == _index
                    ? Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FractionallySizedBox(
                          widthFactor: _clock.value.clamp(0.0, 1.0).toDouble(),
                          child: Container(
                            decoration: BoxDecoration(
                              color: FajrPhotoColors.gold,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      )
                    : null,
              ),
          ],
        );
      },
    );
  }
}

class FajrPhotoColors {
  FajrPhotoColors._();

  static const Color indigo = Color(0xFF1C2D5E);
  static const Color night = Color(0xFF0A1630);
  static const Color gold = Color(0xFFE3B341);
}

/// One card: the picture (with parallax), a soft shade at the foot with the
/// caption and the date, and «3 / 8» in its corner.
class _PhotoCard extends StatelessWidget {
  const _PhotoCard({
    required this.photo,
    required this.index,
    required this.count,
    required this.width,
    required this.height,
    required this.parallax,
    required this.onTap,
  });

  final HubPhoto photo;
  final int index;
  final int count;
  final double width;
  final double height;
  final double parallax;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(22));
    return Center(
      child: Container(
        width: width - 10,
        height: height,
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          borderRadius: radius,
          color: FajrPhotoColors.night,
          boxShadow: [
            BoxShadow(
              color: FajrPhotoColors.night.withValues(alpha: 0.22),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Transform.translate(
                    offset: Offset(parallax, 0),
                    child: Transform.scale(
                      scale: 1.14,
                      child: PhotoImage(photo: photo, fit: BoxFit.cover, decodeWidth: width * 1.14),
                    ),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x00000000), Color(0x00000000), Color(0x9E000000)],
                        stops: [0, 0.45, 1],
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    start: 16,
                    end: 16,
                    bottom: 12,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (photo.caption != null)
                          Text(
                            photo.caption!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 14.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                              height: 1.4,
                              shadows: [Shadow(color: Color(0x66000000), blurRadius: 6)],
                            ),
                          ),
                        Row(
                          children: [
                            Icon(Icons.wb_twilight_rounded,
                                size: 14, color: Colors.white.withValues(alpha: 0.85)),
                            const SizedBox(width: 5),
                            Text(
                              _photoDate(photo.createdAt),
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11.5,
                                color: Colors.white.withValues(alpha: 0.85),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (count > 1)
                    PositionedDirectional(
                      top: 10,
                      end: 10,
                      child: _Glass(
                        child: Text(
                          '${index + 1} / $count',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Glass extends StatelessWidget {
  const _Glass({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.32),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Directionality(textDirection: TextDirection.ltr, child: child),
    );
  }
}

/// A picture from the server: a calm placeholder, then a soft fade in.
class PhotoImage extends StatefulWidget {
  const PhotoImage({
    super.key,
    required this.photo,
    this.fit = BoxFit.cover,
    this.decodeWidth,
  });

  final HubPhoto photo;
  final BoxFit fit;

  /// Logical width it is drawn at, to decode no larger than needed.
  final double? decodeWidth;

  @override
  State<PhotoImage> createState() => _PhotoImageState();
}

class _PhotoImageState extends State<PhotoImage> {
  late Future<Uint8List> _bytes = _fetch();

  Future<Uint8List> _fetch() =>
      HubApi().photoBytes(widget.photo.id, widget.photo.version);

  @override
  void didUpdateWidget(PhotoImage old) {
    super.didUpdateWidget(old);
    if (old.photo.id != widget.photo.id || old.photo.version != widget.photo.version) {
      _bytes = _fetch();
    }
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.maybeOf(context)?.devicePixelRatio ?? 2;
    final w = widget.decodeWidth;
    return FutureBuilder<Uint8List>(
      future: _bytes,
      builder: (context, snap) {
        final b = snap.data;
        final Widget child;
        if (b != null && b.isNotEmpty) {
          child = Image.memory(
            b,
            key: ValueKey(widget.photo.version),
            fit: widget.fit,
            width: double.infinity,
            height: double.infinity,
            gaplessPlayback: true,
            cacheWidth: w == null ? null : math.min(2400, (w * dpr).round()),
            errorBuilder: (_, _, _) => const _Placeholder(failed: true),
          );
        } else {
          child = _Placeholder(key: const ValueKey('wait'), failed: snap.hasError);
        }
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 420),
          switchInCurve: Curves.easeOut,
          child: child,
        );
      },
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({super.key, this.failed = false});

  final bool failed;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF0A1630), Color(0xFF1C2D5E), Color(0xFF3B3570)],
        ),
      ),
      child: Center(
        child: Icon(
          failed ? Icons.image_not_supported_outlined : Icons.wb_twilight_rounded,
          color: Colors.white.withValues(alpha: 0.28),
          size: 40,
        ),
      ),
    );
  }
}

/// Full screen: every picture whole, pinch to zoom, swipe between them, tap
/// to show or hide the caption. Pops with the index last seen.
class FajrPhotoViewer extends StatefulWidget {
  const FajrPhotoViewer({super.key, required this.photos, required this.initial});

  final List<HubPhoto> photos;
  final int initial;

  @override
  State<FajrPhotoViewer> createState() => _FajrPhotoViewerState();
}

class _FajrPhotoViewerState extends State<FajrPhotoViewer> {
  late final PageController _pager = PageController(initialPage: widget.initial);
  late int _index = widget.initial;
  bool _chrome = true;

  /// One zoom at a time: a zoomed picture holds the swipe.
  final Map<int, TransformationController> _zoom = {};
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    SystemNavGuard.useDark(Colors.black);
  }

  @override
  void dispose() {
    SystemNavGuard.release();
    _pager.dispose();
    for (final z in _zoom.values) {
      z.dispose();
    }
    super.dispose();
  }

  TransformationController _zoomOf(int i) => _zoom.putIfAbsent(i, () {
        final c = TransformationController();
        c.addListener(() {
          final zoomed = c.value.getMaxScaleOnAxis() > 1.01;
          if (zoomed != _zoomed && mounted) setState(() => _zoomed = zoomed);
        });
        return c;
      });

  @override
  Widget build(BuildContext context) {
    final photos = widget.photos;
    final p = photos[_index];
    return PopScope<int>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_index);
      },
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            fit: StackFit.expand,
            children: [
              PageView.builder(
                controller: _pager,
                physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
                itemCount: photos.length,
                onPageChanged: (i) {
                  _zoom[_index]?.value = Matrix4.identity();
                  setState(() => _index = i);
                },
                itemBuilder: (context, i) => GestureDetector(
                  onTap: () => setState(() => _chrome = !_chrome),
                  child: InteractiveViewer(
                    transformationController: _zoomOf(i),
                    minScale: 1,
                    maxScale: 4,
                    child: Center(
                      child: PhotoImage(photo: photos[i], fit: BoxFit.contain),
                    ),
                  ),
                ),
              ),
              AnimatedOpacity(
                opacity: _chrome ? 1 : 0,
                duration: const Duration(milliseconds: 220),
                child: IgnorePointer(
                  ignoring: !_chrome,
                  child: Column(
                    children: [
                      Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x99000000), Color(0x00000000)],
                          ),
                        ),
                        child: SafeArea(
                          bottom: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(8, 4, 16, 18),
                            child: Row(
                              children: [
                                IconButton(
                                  tooltip: 'إغلاق',
                                  onPressed: () => Navigator.of(context).pop(_index),
                                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                                ),
                                const Spacer(),
                                if (photos.length > 1)
                                  _Glass(
                                    child: Text(
                                      '${_index + 1} / ${photos.length}',
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      Container(
                        width: double.infinity,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x00000000), Color(0xB3000000)],
                          ),
                        ),
                        child: SafeArea(
                          top: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 36, 20, 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (p.caption != null)
                                  Text(
                                    p.caption!,
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                      height: 1.5,
                                    ),
                                  ),
                                Text(
                                  _photoDate(p.createdAt),
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12,
                                    color: Colors.white.withValues(alpha: 0.75),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
