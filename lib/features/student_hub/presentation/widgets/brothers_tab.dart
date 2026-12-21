import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/hub_api.dart';
import '../../data/hub_models.dart';
import 'hub_ui.dart';

/// «قبل 5 دقائق».
String agoAr(DateTime? at) {
  if (at == null) return '';
  final d = DateTime.now().difference(at);
  if (d.inMinutes < 1) return 'الآن';
  if (d.inMinutes < 60) {
    final n = d.inMinutes;
    if (n == 1) return 'قبل دقيقة';
    if (n == 2) return 'قبل دقيقتين';
    return n <= 10 ? 'قبل $n دقائق' : 'قبل $n دقيقة';
  }
  if (d.inHours < 24) {
    final n = d.inHours;
    if (n == 1) return 'قبل ساعة';
    if (n == 2) return 'قبل ساعتين';
    return n <= 10 ? 'قبل $n ساعات' : 'قبل $n ساعة';
  }
  final n = d.inDays;
  if (n == 1) return 'أمس';
  if (n == 2) return 'قبل يومين';
  return n <= 10 ? 'قبل $n أيام' : 'قبل $n يوماً';
}

/// «إخوتي في المسجد» — who is in the app now, the حلقة, greetings received,
/// and today's «فرسان الفجر». Students greet each other only with fixed,
/// good phrases; nothing here touches points.
class BrothersTab extends StatefulWidget {
  const BrothersTab({
    super.key,
    required this.active,
    required this.fajrToday,
    this.onUnreadChanged,
    this.footer,
  });

  /// The tab is on screen: refresh every half minute and mark greetings read.
  final bool active;
  final HubFajrToday? fajrToday;
  final ValueChanged<int>? onUnreadChanged;
  final Widget? footer;

  @override
  State<BrothersTab> createState() => _BrothersTabState();
}

class _BrothersTabState extends State<BrothersTab> {
  final _api = HubApi();
  HubPeople? _people;
  SalamInbox? _inbox;
  String? _error;
  bool _loading = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.active) _startTimer();
  }

  @override
  void didUpdateWidget(covariant BrothersTab old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) {
      _startTimer();
      _load();
    } else if (!widget.active && old.active) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _load());
  }

  Future<void> _load() async {
    await Future.wait([_loadPeople(), _loadInbox()]);
    if (mounted && _loading) setState(() => _loading = false);
  }

  Future<void> _loadPeople() async {
    try {
      final people = await _api.people();
      if (!mounted) return;
      setState(() {
        _people = people;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    }
  }

  Future<void> _loadInbox() async {
    try {
      final inbox = await _api.inbox();
      if (!mounted) return;
      setState(() => _inbox = inbox);
      if (widget.active && inbox.unread > 0) {
        await _api.markSalamRead();
        widget.onUnreadChanged?.call(0);
      } else {
        widget.onUnreadChanged?.call(inbox.unread);
      }
    } catch (_) {
      // The people list carries the error message; greetings simply wait.
    }
  }

  void _toast(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          text,
          textDirection: TextDirection.rtl,
          style: const TextStyle(fontFamily: 'Cairo'),
        ),
      ));
  }

  Future<void> _send(HubPerson to, String code) async {
    HapticFeedback.lightImpact();
    try {
      final msg = await _api.sendSalam(to.studentId, code);
      if (mounted) _toast(msg);
    } catch (e) {
      if (mounted) _toast(e.toString());
    }
  }

  Future<void> _chooseAndSend(HubPerson to) async {
    final code = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    InitialAvatar(name: to.fullName, size: 36, online: to.online),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'رسالة إلى ${to.fullName}',
                        style: hubTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                for (final e in salamMessages.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Material(
                      color: HubColors.sand,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => Navigator.pop(ctx, e.key),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Row(
                            children: [
                              const Icon(Icons.favorite_rounded,
                                  size: 16, color: HubColors.gold),
                              const SizedBox(width: 10),
                              Expanded(child: Text(e.value, style: hubBody)),
                              const Icon(Icons.send_rounded,
                                  size: 18, color: HubColors.dome),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                const Text(
                  'الرسائل عبارات طيبة محددة فقط، حفاظاً على أدب التواصل بين الطلاب.',
                  style: hubMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (code != null && mounted) await _send(to, code);
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: HubColors.dome,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(
          top: MediaQuery.of(context).padding.top + 12,
          bottom: 24,
        ),
        children: [
          Reveal(child: _hero()),
          if (_error != null && _people == null)
            HubCard(
              child: Row(
                children: [
                  const Icon(Icons.cloud_off_rounded, color: HubColors.rose),
                  const SizedBox(width: 10),
                  Expanded(child: Text(_error!, style: hubBody)),
                  TextButton(
                    onPressed: _load,
                    child: const Text('إعادة', style: TextStyle(fontFamily: 'Cairo')),
                  ),
                ],
              ),
            ),
          Reveal(index: 1, child: _classmatesSection()),
          Reveal(index: 2, child: _inboxSection()),
          Reveal(index: 3, child: _onlineSection()),
          Reveal(index: 4, child: _fajrSection()),
          if (widget.footer != null) widget.footer!,
        ],
      ),
    );
  }

  Widget _hero() {
    final online = _people?.online ?? const <HubPerson>[];
    return HubCard(
      gradient: const LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [HubColors.dome, Color(0xFF2C6E99), Color(0xFF3E8E7E)],
      ),
      borderColor: Colors.transparent,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'إخوتي في المسجد',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 21,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const PulseDot(color: Color(0xFF4ADE80)),
              const SizedBox(width: 4),
              Text(
                _loading
                    ? 'جارٍ التحميل…'
                    : online.isEmpty
                        ? 'لا أحد غيرك في التطبيق الآن'
                        : '${online.length} في التطبيق الآن',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13.5,
                  color: Colors.white.withValues(alpha: 0.9),
                ),
              ),
            ],
          ),
          if (online.isNotEmpty) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 40,
              child: Stack(
                children: [
                  for (var i = 0; i < online.length && i < 7; i++)
                    PositionedDirectional(
                      start: i * 28.0,
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: InitialAvatar(name: online[i].fullName, size: 36),
                      ),
                    ),
                  if (online.length > 7)
                    PositionedDirectional(
                      start: 7 * 28.0 + 4,
                      top: 10,
                      child: Text(
                        '+${online.length - 7}',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            'ألقِ السلام على إخوتك، وادعُهم إلى الفجر وإلى مسابقة اليوم.',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12.5,
              color: Colors.white.withValues(alpha: 0.85),
            ),
          ),
        ],
      ),
    );
  }

  Widget _inboxSection() {
    final items = _inbox?.items ?? const <SalamItem>[];
    final unread = items.where((i) => !i.read).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HubSectionTitle(
          'رسائل وصلتك',
          icon: Icons.mark_email_unread_rounded,
          color: HubColors.violet,
          badge: unread > 0
              ? Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                  decoration: BoxDecoration(
                    color: HubColors.rose,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$unread',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                )
              : null,
          action: items.length > 4 ? 'الكل' : null,
          onAction: () => _showAllInbox(items),
        ),
        if (items.isEmpty)
          const HubCard(
            child: Text(
              'لم تصلك رسائل بعد — ابدأ أنت بإلقاء السلام على إخوتك.',
              style: hubMuted,
            ),
          )
        else
          HubCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (final m in items.take(4)) _salamRow(m),
              ],
            ),
          ),
      ],
    );
  }

  Widget _salamRow(SalamItem m) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InitialAvatar(name: m.from.fullName, size: 40, online: m.from.online),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        m.from.fullName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: hubBody.copyWith(
                          fontWeight: m.read ? FontWeight.w600 : FontWeight.bold,
                        ),
                      ),
                    ),
                    Text(agoAr(m.at), style: hubMuted.copyWith(fontSize: 11)),
                  ],
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: m.read ? HubColors.sand : HubColors.goldSoft,
                    borderRadius: const BorderRadiusDirectional.only(
                      topEnd: Radius.circular(14),
                      bottomStart: Radius.circular(14),
                      bottomEnd: Radius.circular(14),
                    ),
                  ),
                  child: Text(m.text, style: hubBody),
                ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    onPressed: () => m.code == 'SALAM'
                        ? _send(m.from, salamReplyCode)
                        : _chooseAndSend(m.from),
                    icon: const Icon(Icons.reply_rounded, size: 18),
                    label: Text(
                      m.code == 'SALAM' ? 'ردّ السلام' : 'ردّ',
                      style: const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showAllInbox(List<SalamItem> items) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.75,
          maxChildSize: 0.95,
          builder: (ctx, controller) => ListView(
            controller: controller,
            padding: const EdgeInsets.only(top: 12, bottom: 20),
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 6),
                child: Text('رسائل آخر ثلاثين يوماً', style: hubTitle),
              ),
              for (final m in items) _salamRow(m),
            ],
          ),
        ),
      ),
    );
  }

  Widget _personRow(HubPerson p, {String? subtitle}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          InitialAvatar(name: p.fullName, size: 40, online: p.online),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.fullName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: hubBody.copyWith(fontWeight: FontWeight.bold),
                ),
                if (subtitle != null)
                  Text(subtitle, style: hubMuted.copyWith(fontSize: 11.5)),
              ],
            ),
          ),
          OutlinedButton.icon(
            onPressed: () => _chooseAndSend(p),
            style: OutlinedButton.styleFrom(
              foregroundColor: HubColors.goldDeep,
              side: BorderSide(color: HubColors.gold.withValues(alpha: 0.6)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              minimumSize: const Size(0, 36),
              visualDensity: VisualDensity.compact,
            ),
            icon: const Icon(Icons.emoji_people_rounded, size: 16),
            label: const Text(
              'سلّم',
              style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _onlineSection() {
    final online = _people?.online ?? const <HubPerson>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const HubSectionTitle(
          'في التطبيق الآن',
          icon: Icons.bolt_rounded,
          color: HubColors.emerald,
        ),
        if (online.isEmpty)
          HubCard(
            child: Text(
              _loading
                  ? 'جارٍ التحميل…'
                  : 'لا أحد غيرك الآن — ادعُ إخوتك في الحلقة لفتح التطبيق.',
              style: hubMuted,
            ),
          )
        else
          HubCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (final p in online.take(40))
                  _personRow(
                    p,
                    subtitle: p.sameHalaqa
                        ? 'من حلقتك'
                        : p.halaqa != null
                            ? 'حلقة ${p.halaqa}'
                            : null,
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _classmatesSection() {
    final people = _people;
    final mates = people?.classmates ?? const <HubPerson>[];
    final onlineCount = mates.where((m) => m.online).length;
    Widget body;
    if (people == null) {
      body = HubCard(
        child: Text(
          _loading ? 'جارٍ التحميل…' : (_error ?? 'تعذّر تحميل إخوتك في الحلقة'),
          style: hubMuted,
        ),
      );
    } else if (mates.isEmpty) {
      body = const HubCard(
        child: Text(
          'لا يوجد طلاب آخرون مسجّلون في حلقتك حالياً.',
          style: hubMuted,
        ),
      );
    } else {
      body = HubCard(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          children: [
            for (final p in mates)
              _personRow(p, subtitle: p.online ? 'في التطبيق الآن' : null),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HubSectionTitle(
          'إخوتي في الحلقة',
          icon: Icons.groups_rounded,
          badge: mates.isEmpty
              ? null
              : Text(
                  onlineCount > 0
                      ? '${mates.length} · $onlineCount في التطبيق'
                      : '${mates.length}',
                  style: hubMuted,
                ),
        ),
        body,
      ],
    );
  }

  Widget _fajrSection() {
    final f = widget.fajrToday;
    if (f == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HubSectionTitle(
          'فرسان الفجر اليوم',
          icon: Icons.nightlight_round,
          color: const Color(0xFF3B3570),
          badge: Text('${f.count}', style: hubMuted),
        ),
        HubCard(
          child: f.knights.isEmpty
              ? const Text('لم يُسجَّل أحد بعد في فجر اليوم.', style: hubMuted)
              : Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final k in f.knights)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEDEBF7),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.star_rounded, size: 14, color: Color(0xFFB8860B)),
                            const SizedBox(width: 3),
                            Text(
                              k.fullName,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF3B3570),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (f.count > f.knights.length)
                      Text('و${f.count - f.knights.length} غيرهم', style: hubMuted),
                  ],
                ),
        ),
      ],
    );
  }
}
