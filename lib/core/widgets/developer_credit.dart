import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../features/auth/domain/enums/user_role.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../theme/taqwa_colors.dart';

/// «تصميم وتطوير» — the maker's quiet signature at the very end of a page.
///
/// Who sees it, and where:
///   • the sign-in screen and a parent's pages — at the end of every page
///     that carries it;
///   • a teacher and the course director — in one place only, the end of
///     their home screen ([pinned]). Their working screens are opened every
///     session, so the signature is not repeated there;
///   • the admin — wherever a shared page carries it.
///
/// It sits below everything else, so it is seen only by someone who scrolls
/// to the end, and it never interrupts a task. It uses no box and no badge:
/// the maker's mark between two hairlines, the name in Naskh, the role in a
/// warm metallic tone, and the two addresses in small type. Tapping an
/// address opens it (the browser or the mail app); a long press copies it.
///
/// [onDark] is for the sign-in screen's night-blue background; everywhere
/// else it sits on the app's light page.
class DeveloperCredit extends StatelessWidget {
  const DeveloperCredit({
    super.key,
    this.onDark = false,
    this.pinned = false,
    this.padding = const EdgeInsets.fromLTRB(24, 28, 24, 20),
  });

  final bool onDark;

  /// Shown to every account: the sign-in screen and the home screens of the
  /// teacher and the course director. Unpinned, it is left out for those
  /// two.
  final bool pinned;
  final EdgeInsetsGeometry padding;

  static const String name = 'م. أنس النابلسي';
  static const String role = 'مهندس ذكاء اصطناعي';
  static const String website = 'anasalnablsi.netlify.app';
  static const String email = 'anas.nablsi22@gmail.com';

  /// The two letters of the maker's mark.
  static const String monogram = 'AN';

  static const Color _ivory = Color(0xFFF4EEE3);
  static const Color _champagne = Color(0xFFCDB988);
  static const Color _bronze = Color(0xFFA6803A);
  static const Color _slate = Color(0xFF3C4858);

  /// Accounts that see the signature only where it is [pinned].
  static const Set<UserRole> _homeOnly = {UserRole.instructor, UserRole.supervisor};

  /// Read once, without listening: signing out must not flash the signature
  /// onto a screen on the way back to the sign-in page.
  static bool _homeOnlyViewer(BuildContext context) {
    try {
      return _homeOnly.contains(Provider.of<AuthProvider>(context, listen: false).user?.role);
    } on ProviderNotFoundException {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!pinned && _homeOnlyViewer(context)) return const SizedBox.shrink();

    final gold = onDark ? _champagne.withValues(alpha: 0.80) : _bronze.withValues(alpha: 0.80);
    final quiet = onDark ? _ivory.withValues(alpha: 0.45) : _slate.withValues(alpha: 0.52);
    final ink = onDark ? _ivory.withValues(alpha: 0.88) : TaqwaColors.domeBlue.withValues(alpha: 0.86);
    final link = onDark ? _ivory.withValues(alpha: 0.55) : _slate.withValues(alpha: 0.62);

    return Semantics(
      container: true,
      label: 'تصميم وتطوير $name، $role',
      child: Padding(
        padding: padding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _MakerMark(ring: gold, letters: ink),
            const SizedBox(height: 8),
            Text(
              'تصميم وتطوير',
              textDirection: TextDirection.rtl,
              style: TextStyle(fontFamily: 'Cairo', fontSize: 10.5, fontWeight: FontWeight.w300, color: quiet, height: 1.4),
            ),
            Text(
              name,
              textDirection: TextDirection.rtl,
              style: TextStyle(fontFamily: 'Amiri', fontSize: 15, fontWeight: FontWeight.w700, color: ink, height: 1.5),
            ),
            Text(
              role,
              textDirection: TextDirection.rtl,
              style: TextStyle(fontFamily: 'Cairo', fontSize: 11, color: gold, height: 1.4),
            ),
            const SizedBox(height: 6),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _Address(
                    text: website,
                    color: link,
                    open: Uri.parse('https://$website'),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Container(
                      width: 2.5,
                      height: 2.5,
                      decoration: BoxDecoration(color: gold, shape: BoxShape.circle),
                    ),
                  ),
                  _Address(
                    text: email,
                    color: link,
                    // Encoded by hand: queryParameters would turn the
                    // space into «+», which mail apps show literally.
                    open: Uri(
                      scheme: 'mailto',
                      path: email,
                      query: 'subject=${Uri.encodeComponent('تطبيق التقوى')}',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hairline · the maker's monogram in a fine double ring · hairline.
class _MakerMark extends StatelessWidget {
  const _MakerMark({required this.ring, required this.letters});

  final Color ring;
  final Color letters;

  @override
  Widget build(BuildContext context) {
    Widget hairline() => Container(width: 28, height: 0.7, color: ring);
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          hairline(),
          const SizedBox(width: 7),
          Container(
            width: 27,
            height: 27,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: ring, width: 0.8),
            ),
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: ring.withValues(alpha: 0.45), width: 0.5),
              ),
              child: Text(
                DeveloperCredit.monogram,
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 8.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  height: 1,
                  color: letters,
                ),
              ),
            ),
          ),
          const SizedBox(width: 7),
          hairline(),
        ],
      ),
    );
  }
}

/// One address: tap opens it, long press copies it.
class _Address extends StatelessWidget {
  const _Address({required this.text, required this.color, required this.open});

  final String text;
  final Color color;
  final Uri open;

  Future<void> _launch(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    var ok = false;
    try {
      ok = await launchUrl(open, mode: LaunchMode.externalApplication);
    } catch (_) {
      ok = false;
    }
    if (!ok) await _copy(messenger);
  }

  Future<void> _copy(ScaffoldMessengerState? messenger) async {
    await Clipboard.setData(ClipboardData(text: text));
    messenger?.showSnackBar(
      SnackBar(
        content: Text('نُسخ: $text', style: const TextStyle(fontFamily: 'Cairo'), textDirection: TextDirection.rtl),
        duration: const Duration(seconds: 2),
        backgroundColor: TaqwaColors.domeBlue,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: () => _launch(context),
      onLongPress: () => _copy(ScaffoldMessenger.maybeOf(context)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Text(
          text,
          style: TextStyle(fontFamily: 'Cairo', fontSize: 10, color: color, letterSpacing: 0.2, height: 1.2),
        ),
      ),
    );
  }
}
