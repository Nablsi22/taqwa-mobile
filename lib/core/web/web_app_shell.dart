import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../features/auth/presentation/providers/auth_provider.dart';
import '../services/notification_service.dart';
import '../theme/taqwa_colors.dart';
import 'web_bridge.dart';

/// Web only: one quiet line above the app, shown only when it helps.
///
///  • iPhone/iPad in Safari, not installed → how to add the app to the home
///    screen (iOS delivers web notifications only to installed web apps).
///  • Signed in, notifications possible but never asked → «تفعيل الإشعارات».
///    The browser question is asked from that tap, because Safari refuses
///    a permission request that is not the direct result of a user action.
///
/// Each line can be put off («لاحقاً»), and then stays away for some days.
/// On Android/iOS apps this widget is exactly its [child].
class WebAppShell extends StatefulWidget {
  const WebAppShell({super.key, required this.child});

  final Widget child;

  @override
  State<WebAppShell> createState() => _WebAppShellState();
}

enum _Hint { none, install, enableNotifications }

class _WebAppShellState extends State<WebAppShell> {
  static const _installSnoozeKey = 'hint_install_snoozed_until';
  static const _pushSnoozeKey = 'hint_push_snoozed_until';
  static const _installSnooze = Duration(days: 14);
  static const _pushSnooze = Duration(days: 3);

  bool _busy = false;

  bool _snoozed(String key) {
    final until = int.tryParse(WebBridge.readLocal(key) ?? '');
    return until != null && DateTime.now().millisecondsSinceEpoch < until;
  }

  void _snooze(String key, Duration duration) {
    WebBridge.writeLocal(
      key,
      DateTime.now().add(duration).millisecondsSinceEpoch.toString(),
    );
    setState(() {});
  }

  _Hint _hintFor(bool signedIn) {
    if (WebBridge.isAppleMobile && !WebBridge.isStandalone) {
      return _snoozed(_installSnoozeKey) ? _Hint.none : _Hint.install;
    }
    if (signedIn &&
        NotificationService.instance.canAskOnWeb &&
        !_snoozed(_pushSnoozeKey)) {
      return _Hint.enableNotifications;
    }
    return _Hint.none;
  }

  Future<void> _enableNotifications() async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final enabled = await NotificationService.instance.requestWebPermission();
    if (!mounted) return;
    setState(() => _busy = false);
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          enabled
              ? 'تم تفعيل الإشعارات على هذا الجهاز'
              : 'لم تُفعَّل الإشعارات. يمكنك السماح بها لاحقاً من إعدادات المتصفح.',
          textDirection: TextDirection.rtl,
          style: const TextStyle(fontFamily: 'Cairo', fontSize: 13.5),
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: TaqwaColors.domeBlue,
      ),
    );
    if (!enabled) _snooze(_pushSnoozeKey, _pushSnooze);
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) return widget.child;

    final signedIn = context.select<AuthProvider, bool>((a) => a.isAuthenticated);
    final hint = _hintFor(signedIn);
    if (hint == _Hint.none) return widget.child;

    final banner = switch (hint) {
      _Hint.install => _HintBar(
          icon: Icons.ios_share_rounded,
          text: 'لتصلك إشعارات الحلقة على الآيفون: اضغط زر المشاركة ثم '
              '«إضافة إلى الشاشة الرئيسية»، وافتح التطبيق من أيقونته.',
          primaryLabel: 'حسناً',
          onPrimary: () => _snooze(_installSnoozeKey, _installSnooze),
        ),
      _Hint.enableNotifications => _HintBar(
          icon: Icons.notifications_active_outlined,
          text: 'فعِّل الإشعارات لتصلك تذكيرات الحلقة وإعلاناتها.',
          primaryLabel: _busy ? 'جارٍ التفعيل…' : 'تفعيل',
          onPrimary: _busy ? null : _enableNotifications,
          secondaryLabel: 'لاحقاً',
          onSecondary: () => _snooze(_pushSnoozeKey, _pushSnooze),
        ),
      _Hint.none => const SizedBox.shrink(),
    };

    return Column(
      children: [
        banner,
        Expanded(
          // The bar already sits under the status bar; the app below must
          // not add that space a second time.
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: widget.child,
          ),
        ),
      ],
    );
  }
}

class _HintBar extends StatelessWidget {
  const _HintBar({
    required this.icon,
    required this.text,
    required this.primaryLabel,
    required this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
  });

  final IconData icon;
  final String text;
  final String primaryLabel;
  final VoidCallback? onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    const textStyle = TextStyle(
      fontFamily: 'Cairo',
      fontSize: 13,
      height: 1.5,
      color: TaqwaColors.domeBlue,
    );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: TaqwaColors.lightGold,
        child: SafeArea(
          bottom: false,
          child: Container(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: TaqwaColors.minaretGold.withValues(alpha: 0.45),
                ),
              ),
            ),
            padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 8, 8),
            child: Row(
              children: [
                Icon(icon, size: 20, color: TaqwaColors.domeBlue),
                const SizedBox(width: 10),
                Expanded(child: Text(text, style: textStyle)),
                if (secondaryLabel != null)
                  TextButton(
                    onPressed: onSecondary,
                    style: TextButton.styleFrom(
                      foregroundColor: TaqwaColors.gray,
                      textStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 13),
                    ),
                    child: Text(secondaryLabel!),
                  ),
                FilledButton(
                  onPressed: onPrimary,
                  style: FilledButton.styleFrom(
                    backgroundColor: TaqwaColors.domeBlue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    visualDensity: VisualDensity.compact,
                    textStyle: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: Text(primaryLabel),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
