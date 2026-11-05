import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/taqwa_colors.dart';

/// The phone's «رجوع» button on an account's home screen.
///
/// Each account (admin, teacher, parent, course director) has one home
/// screen at the bottom of the app. Pressing «رجوع» there used to close the
/// app (Android 11 and older) or drop it out of sight. Now:
///
///   1. [onBack] is asked first — the director's tabs use it to return to
///      «الرئيسية» before anything else;
///   2. otherwise the press stays in the app and says, in one line, how to
///      leave; only a second press within [_window] leaves — and it leaves
///      the way the phone's home key does: nothing is closed, nobody is
///      signed out, and the app reopens exactly where it was.
///
/// Screens opened on top of a home screen are untouched: «رجوع» there goes
/// back one screen, as always, and so always ends on the home screen.
///
/// iOS has no back button; there the guard only keeps the home screen from
/// being swiped away, which a root screen never is anyway.
///
/// Web: the browser's back gesture on a home screen simply stays there —
/// there is no "app in the background" to leave to, so no hint is shown.
///
/// Ref: https://api.flutter.dev/flutter/widgets/PopScope-class.html
class AppBackGuard extends StatefulWidget {
  const AppBackGuard({super.key, required this.child, this.onBack});

  final Widget child;

  /// Return true when the press was used up (e.g. a tab went back to home).
  final bool Function()? onBack;

  @override
  State<AppBackGuard> createState() => _AppBackGuardState();
}

class _AppBackGuardState extends State<AppBackGuard> {
  /// Talks to MainActivity.kt.
  static const _channel = MethodChannel('com.taqwa.taqwa_mobile/app');

  /// How long the second press may wait after the first.
  static const _window = Duration(seconds: 2);

  DateTime? _firstPress;

  void _onPop(bool didPop, Object? _) {
    if (didPop) return;
    if (widget.onBack?.call() ?? false) {
      _firstPress = null;
      return;
    }
    if (kIsWeb) return;

    final messenger = ScaffoldMessenger.maybeOf(context);
    final now = DateTime.now();
    final first = _firstPress;
    if (first != null && now.difference(first) < _window) {
      _firstPress = null;
      messenger?.hideCurrentSnackBar();
      _leaveToBackground(Theme.of(context).platform);
      return;
    }

    _firstPress = now;
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'أنت في الصفحة الرئيسية — اضغط «رجوع» مرة أخرى للخروج',
            textDirection: TextDirection.rtl,
            style: TextStyle(fontFamily: 'Cairo', fontSize: 13.5),
          ),
          duration: _window,
          behavior: SnackBarBehavior.floating,
          backgroundColor: TaqwaColors.domeBlue,
        ),
      );
  }

  /// Like the home key: the app keeps running and keeps its screen.
  static Future<void> _leaveToBackground(TargetPlatform platform) async {
    if (kIsWeb || platform != TargetPlatform.android) return;
    try {
      final moved = await _channel.invokeMethod<bool>('moveToBackground');
      if (moved ?? false) return;
    } on PlatformException {
      // Fall through to the system's own way out.
    } on MissingPluginException {
      // An APK built before MainActivity learned the method.
    }
    await SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: _onPop,
      child: widget.child,
    );
  }
}
