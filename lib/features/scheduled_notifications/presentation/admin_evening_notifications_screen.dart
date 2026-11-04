import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/taqwa_colors.dart';
import '../../../core/utils/meeting_days.dart';
import '../../attendance_stats/presentation/attendance_ui.dart';
import '../data/evening_notifications_api.dart';

/// ═════════════════════════════════════════════════════════════════════════
/// «الإشعارات المسائية» — for the admin.
///
/// The server sends them by itself, on Damascus time:
///   9 pm on a required day   «لم تسجّل» to each أستاذ (and to whoever took
///                            his حلقة), naming the students left
///   9 pm and 11 pm           «اتصل واطمئن عليه» after two absences in a row
///   11 pm on a meeting day   the course director's summary
///
/// Here the admin sees, for any day, exactly what would go out and to whom
/// (nothing is sent by looking), reads what did go out, and can send himself
/// a test to check his phone receives them.
/// ═════════════════════════════════════════════════════════════════════════
class AdminEveningNotificationsScreen extends StatefulWidget {
  const AdminEveningNotificationsScreen({super.key});

  @override
  State<AdminEveningNotificationsScreen> createState() => _AdminEveningNotificationsScreenState();
}

class _AdminEveningNotificationsScreenState extends State<AdminEveningNotificationsScreen> {
  final _api = EveningNotificationsApi(ApiClient.instance);

  String _date = isoDay(DateTime.now());
  bool _loading = true;
  bool _unavailable = false;
  String? _error;
  EveningPreview? _preview;
  List<EveningItem> _log = const [];
  bool _testing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      // A pull-to-refresh after the server is updated must find it.
      _unavailable = false;
    });
    try {
      final results = await Future.wait([_api.preview(date: _date), _api.log(_date)]);
      if (!mounted) return;
      setState(() {
        _preview = results[0] as EveningPreview;
        _log = results[1] as List<EveningItem>;
        _loading = false;
      });
    } on EveningNotificationsUnavailable {
      if (!mounted) return;
      setState(() {
        _unavailable = true;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _pickDate() async {
    final parts = _date.split('-').map(int.parse).toList();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(parts[0], parts[1], parts[2]),
      firstDate: DateTime(2026, 1, 1),
      lastDate: DateTime.now(),
      helpText: 'اختر اليوم',
      cancelText: 'إلغاء',
      confirmText: 'تأكيد',
    );
    if (picked == null) return;
    setState(() => _date = isoDay(picked));
    await _load();
  }

  Future<void> _sendTest() async {
    setState(() => _testing = true);
    try {
      final r = await _api.sendTest();
      _toast(r.sent ? 'أُرسلت التجربة إلى هاتفك: «${r.title}»' : 'لم تصل التجربة: تحقّق من إذن الإشعارات على هاتفك', bad: !r.sent);
    } catch (e) {
      _toast(e.toString(), bad: true);
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  void _toast(String text, {bool bad = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text, style: const TextStyle(fontFamily: 'Cairo'), textDirection: TextDirection.rtl),
        backgroundColor: bad ? const Color(0xFFB9770E) : TaqwaColors.islamicGreen,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: TaqwaColors.background,
        appBar: AppBar(
          title: const Text('الإشعارات المسائية', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
          backgroundColor: TaqwaColors.domeBlue,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        body: RefreshIndicator(onRefresh: _load, child: _body()),
      ),
    );
  }

  Widget _body() {
    if (_loading && _preview == null) {
      return const Center(child: CircularProgressIndicator(color: TaqwaColors.domeBlue));
    }
    if (_unavailable) {
      return ListView(
        padding: const EdgeInsets.all(28),
        children: const [
          SizedBox(height: 80),
          Icon(Icons.cloud_off_rounded, size: 60, color: Colors.grey),
          SizedBox(height: 14),
          Text(
            'الإشعارات المسائية تظهر بعد تحديث الخادم',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'Cairo', fontSize: 15.5, fontWeight: FontWeight.bold, height: 1.7),
          ),
        ],
      );
    }
    if (_error != null && _preview == null) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 60),
          Text(_error!, textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, height: 1.7)),
          const SizedBox(height: 16),
          Center(
            child: FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('إعادة المحاولة', style: TextStyle(fontFamily: 'Cairo')),
              style: FilledButton.styleFrom(backgroundColor: TaqwaColors.domeBlue),
            ),
          ),
        ],
      );
    }

    final p = _preview!;
    final today = _date == isoDay(DateTime.now());
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        const SoftCard(
          padding: EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Line(icon: Icons.alarm_rounded, text: '9:00 مساءً في يوم الدوام الإلزامي: تذكير الأستاذ (ومن استلم حلقته) بالطلاب غير المسجّلين بأسمائهم.'),
              SizedBox(height: 6),
              _Line(icon: Icons.phone_in_talk_rounded, text: '9:00 و11:00 مساءً: «اتصل واطمئن عليه» عند غياب طالب جلستين متتاليتين بلا عذر، مرة واحدة لكل انقطاع.'),
              SizedBox(height: 6),
              _Line(icon: Icons.summarize_rounded, text: '11:00 مساءً في أيام الدوام: ملخص الجلسة لمدير الدورة.'),
              SizedBox(height: 6),
              _Line(icon: Icons.info_outline_rounded, text: 'لا يصل الإشعار إلا لمن سجّل الدخول من التطبيق على هاتفه.'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _loading ? null : _pickDate,
                icon: const Icon(Icons.event_rounded, size: 18),
                label: Text(
                  today ? '${dayLabel(_date)} · اليوم' : dayLabel(_date),
                  style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: TaqwaColors.domeBlue,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                onPressed: _testing ? null : _sendTest,
                icon: _testing
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.send_to_mobile_rounded, size: 18),
                label: const Text('أرسل لي تجربة', style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                style: FilledButton.styleFrom(
                  backgroundColor: TaqwaColors.domeBlue,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _Section(title: 'تذكير الساعة 9 مساءً', icon: Icons.alarm_rounded, section: p.reminders),
        _Section(
          title: 'اتصل واطمئن عليه',
          note: 'كما هي الآن، أياً كان اليوم المختار',
          icon: Icons.phone_in_talk_rounded,
          section: p.absenceAlerts,
        ),
        _Section(title: 'ملخص مدير الدورة 11 مساءً', icon: Icons.summarize_rounded, section: p.directorSummary),
        const SizedBox(height: 6),
        _LogSection(items: _log),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: TaqwaColors.domeBlue),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, height: 1.6, color: Colors.grey.shade800)),
        ),
      ],
    );
  }
}

const _roleAr = {
  'INSTRUCTOR': 'أستاذ الحلقة',
  'SUBSTITUTE': 'استلم الحلقة',
  'SUPERVISOR': 'مدير الدورة',
  'ADMIN': 'أدمن',
};

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.icon, required this.section, this.note});

  final String title;
  final String? note;
  final IconData icon;
  final EveningSection section;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 19, color: TaqwaColors.domeBlue),
              const SizedBox(width: 8),
              Text(title, style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold, color: TaqwaColors.domeBlue)),
              const Spacer(),
              if (section.items.isNotEmpty) TintPill(label: '${section.items.length}', color: TaqwaColors.domeBlue, dense: true),
            ],
          ),
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(note!, style: TextStyle(fontFamily: 'Cairo', fontSize: 11.5, color: Colors.grey.shade600)),
            ),
          const SizedBox(height: 8),
          if (section.items.isEmpty)
            SoftCard(
              padding: const EdgeInsets.all(12),
              child: QuietNote(text: section.skipped ?? 'لا شيء يُرسل'),
            ),
          for (final item in section.items) _ItemCard(item: item),
        ],
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({required this.item, this.log = false});

  final EveningItem item;
  final bool log;

  @override
  Widget build(BuildContext context) {
    final failed = log && item.sent == false;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: failed || !item.hasDevice ? const Color(0xFFF5CBA7) : TaqwaColors.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.recipient,
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 13.5, fontWeight: FontWeight.bold, color: AttendanceColors.ink),
                ),
              ),
              if (_roleAr[item.role] != null) TintPill(label: _roleAr[item.role]!, color: TaqwaColors.domeBlue, dense: true),
              if (!log && !item.hasDevice) ...[
                const SizedBox(width: 6),
                const TintPill(label: 'لا هاتف مسجّل', color: Color(0xFFB9770E), dense: true),
              ],
              if (log) ...[
                const SizedBox(width: 6),
                TintPill(
                  label: item.sent == true ? 'وصل' : (item.error == 'invalid-token' ? 'هاتف غير صالح' : 'لم يصل'),
                  color: item.sent == true ? AttendanceColors.present : const Color(0xFFB9770E),
                  dense: true,
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(item.title, style: const TextStyle(fontFamily: 'Cairo', fontSize: 13, fontWeight: FontWeight.w600, color: AttendanceColors.ink)),
          const SizedBox(height: 2),
          Text(item.body, style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, height: 1.65, color: Colors.grey.shade800)),
        ],
      ),
    );
  }
}

class _LogSection extends StatelessWidget {
  const _LogSection({required this.items});

  final List<EveningItem> items;

  @override
  Widget build(BuildContext context) {
    // A grouped alert is one row per student; show each message once.
    final seen = <String>{};
    final unique = [
      for (final i in items)
        if (seen.add('${i.recipient}|${i.title}|${i.body}')) i,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.history_rounded, size: 19, color: TaqwaColors.domeBlue),
            SizedBox(width: 8),
            Text('ما أُرسل في هذا اليوم', style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold, color: TaqwaColors.domeBlue)),
          ],
        ),
        const SizedBox(height: 8),
        if (unique.isEmpty)
          const SoftCard(padding: EdgeInsets.all(12), child: QuietNote(text: 'لم يُرسل شيء بعد في هذا اليوم'))
        else
          for (final i in unique) _ItemCard(item: i, log: true),
      ],
    );
  }
}
