import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/hub_api.dart';
import '../../data/hub_models.dart';
import '../../domain/daily_quiz.dart';
import '../../domain/damascus_clock.dart';
import '../widgets/hub_ui.dart';

enum _Stage { intro, playing, result }

/// «مسابقة اليوم» — the same ten questions from جزء عمّ for every student
/// today. Only the first attempt counts on the board; after it, playing again
/// is practice.
class DailyQuizScreen extends StatefulWidget {
  const DailyQuizScreen({super.key, this.board});

  final HubQuizBoard? board;

  @override
  State<DailyQuizScreen> createState() => _DailyQuizScreenState();
}

class _DailyQuizScreenState extends State<DailyQuizScreen> {
  final _api = HubApi();
  late final String _day = DamascusClock.today();
  late final List<QuizQuestion> _questions = DailyQuiz.forDay(_day);

  HubQuizBoard? _board;
  _Stage _stage = _Stage.intro;
  int _index = 0;
  int _score = 0;
  int? _picked;
  bool _practice = false;
  bool _saving = false;
  String? _saveNote;
  final Stopwatch _watch = Stopwatch();
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _board = widget.board;
    _refreshBoard();
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _refreshBoard() async {
    try {
      final b = await _api.quiz();
      if (mounted && b != null) setState(() => _board = b);
    } catch (_) {}
  }

  void _start() {
    setState(() {
      _stage = _Stage.playing;
      _index = 0;
      _score = 0;
      _picked = null;
      _saveNote = null;
      _practice = _board?.mine != null;
    });
    _watch
      ..reset()
      ..start();
    _clock?.cancel();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _stage == _Stage.playing) setState(() {});
    });
  }

  void _pick(int i) {
    if (_picked != null) return;
    final right = i == _questions[_index].answer;
    setState(() {
      _picked = i;
      if (right) _score++;
    });
    if (right) {
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.vibrate();
    }
    Future.delayed(const Duration(milliseconds: 1300), _next);
  }

  void _next() {
    if (!mounted || _stage != _Stage.playing) return;
    if (_index + 1 >= _questions.length) {
      _finish();
    } else {
      setState(() {
        _index++;
        _picked = null;
      });
    }
  }

  Future<void> _finish() async {
    _watch.stop();
    _clock?.cancel();
    setState(() => _stage = _Stage.result);
    if (_practice) return;
    setState(() => _saving = true);
    try {
      final b = await _api.saveQuiz(
        score: _score,
        total: _questions.length,
        durationMs: _watch.elapsedMilliseconds,
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        if (b != null) _board = b;
        if (b?.recorded == false) {
          _saveNote = 'سُجّلت محاولتك الأولى اليوم، وهذه للتدريب.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveNote = 'لم تُحفظ النتيجة: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope<Object?>(
        canPop: _stage != _Stage.playing,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          final leave = await showDialog<bool>(
            context: context,
            builder: (ctx) => Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                title: const Text('الخروج من المسابقة؟',
                    style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold)),
                content: const Text('لن تُحسب هذه المحاولة.',
                    style: TextStyle(fontFamily: 'Cairo')),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('متابعة', style: TextStyle(fontFamily: 'Cairo')),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('خروج', style: TextStyle(fontFamily: 'Cairo')),
                  ),
                ],
              ),
            ),
          );
          if (leave == true && mounted) {
            _clock?.cancel();
            setState(() => _stage = _Stage.intro);
          }
        },
        child: Scaffold(
          backgroundColor: HubColors.sand,
          appBar: AppBar(
            title: const Text(
              'مسابقة اليوم',
              style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
            ),
            backgroundColor: HubColors.dome,
            foregroundColor: Colors.white,
            elevation: 0,
          ),
          body: AnimatedSwitcher(
            duration: const Duration(milliseconds: 350),
            child: switch (_stage) {
              _Stage.intro => _intro(),
              _Stage.playing => _playing(),
              _Stage.result => _result(),
            },
          ),
        ),
      ),
    );
  }

  // ── Intro ──

  Widget _intro() {
    final mine = _board?.mine;
    return ListView(
      key: const ValueKey('intro'),
      padding: const EdgeInsets.only(top: 14, bottom: 30),
      children: [
        Reveal(
          child: HubCard(
            gradient: const LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [HubColors.dome, Color(0xFF2C6E99)],
            ),
            borderColor: Colors.transparent,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.quiz_rounded, color: Color(0xFFF7DE8A), size: 36),
                const SizedBox(height: 8),
                const Text(
                  'عشرة أسئلة من جزء عمّ',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                Text(
                  'الأسئلة نفسها لكل طلاب المسجد اليوم · ${gregorianLabel(DamascusClock.now())}',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12.5,
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
                const SizedBox(height: 12),
                if (mine != null)
                  Text(
                    'نتيجتك اليوم ${mine.score}/${mine.total} — المركز ${mine.rank} من ${_board!.participants}. '
                    'تُحسب المحاولة الأولى فقط، ويمكنك التدرّب مرة أخرى.',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13,
                      height: 1.6,
                      color: Colors.white,
                    ),
                  )
                else
                  const Text(
                    'تُحسب المحاولة الأولى فقط، فاقرأ كل سؤال بتأنٍّ.',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13,
                      color: Colors.white,
                    ),
                  ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    onPressed: _questions.isEmpty ? null : _start,
                    style: FilledButton.styleFrom(
                      backgroundColor: HubColors.gold,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      mine != null ? 'تدرّب مرة أخرى' : 'ابدأ المسابقة',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Reveal(index: 1, child: _boardCard()),
      ],
    );
  }

  Widget _boardCard() {
    final b = _board;
    if (b == null || b.top.isEmpty) {
      return const HubCard(
        child: Row(
          children: [
            Icon(Icons.emoji_events_outlined, color: HubColors.gold),
            SizedBox(width: 10),
            Expanded(
              child: Text('لم يشارك أحد بعد اليوم — كن الأول!', style: hubBody),
            ),
          ],
        ),
      );
    }
    final mine = b.mine;
    return HubCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.emoji_events_rounded, color: HubColors.gold),
              const SizedBox(width: 8),
              const Expanded(child: Text('لوحة اليوم', style: hubTitle)),
              Text('${b.participants} مشاركاً', style: hubMuted),
            ],
          ),
          const SizedBox(height: 6),
          for (final e in b.top) _boardRow(e, isMe: mine != null && e.rank == mine.rank),
          if (mine != null && !b.top.any((e) => e.rank == mine.rank)) ...[
            const Divider(),
            _boardRow(mine, isMe: true),
          ],
        ],
      ),
    );
  }

  Widget _boardRow(QuizEntry e, {required bool isMe}) {
    const medals = [Color(0xFFD4AC0D), Color(0xFF95A5A6), Color(0xFFCA6F1E)];
    final secs = (e.durationMs / 1000).round();
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: isMe ? HubColors.goldSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 30,
            child: e.rank <= 3
                ? Icon(Icons.emoji_events_rounded, color: medals[e.rank - 1], size: 20)
                : Text(
                    '${e.rank}',
                    textAlign: TextAlign.center,
                    style: hubMuted.copyWith(fontWeight: FontWeight.bold),
                  ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isMe ? '${e.fullName} (أنت)' : e.fullName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: hubBody.copyWith(
                fontWeight: isMe ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ),
          Text(
            '${e.score}/${e.total}',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: HubColors.dome,
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 52,
            child: Text(
              countdownLabel(Duration(seconds: secs)),
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.left,
              style: hubMuted.copyWith(fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }

  // ── Playing ──

  Widget _playing() {
    final q = _questions[_index];
    final picked = _picked;
    return ListView(
      key: ValueKey('q$_index'),
      padding: const EdgeInsets.only(top: 14, bottom: 30),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            children: [
              Text(
                'السؤال ${_index + 1} من ${_questions.length}',
                style: hubBody.copyWith(fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              const Icon(Icons.timer_outlined, size: 16, color: HubColors.muted),
              const SizedBox(width: 4),
              Text(
                countdownLabel(_watch.elapsed),
                textDirection: TextDirection.ltr,
                style: hubMuted.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 12),
              const Icon(Icons.check_circle_outline, size: 16, color: HubColors.emerald),
              const SizedBox(width: 4),
              Text('$_score', style: hubBody.copyWith(color: HubColors.emerald)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
          child: SoftProgress(
            value: (_index + (picked == null ? 0 : 1)) / _questions.length,
            color: HubColors.gold,
          ),
        ),
        Reveal(
          child: HubCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(q.prompt, style: hubTitle.copyWith(fontSize: 17)),
                if (q.quote != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFBF8F1),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: HubColors.gold.withValues(alpha: 0.35)),
                    ),
                    child: Text(
                      '﴿${q.quote}﴾',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'AmiriQuran',
                        fontSize: 23,
                        height: 2.0,
                        color: HubColors.ink,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        for (var i = 0; i < q.options.length; i++)
          Reveal(index: i + 1, child: _option(q, i)),
      ],
    );
  }

  Widget _option(QuizQuestion q, int i) {
    final picked = _picked;
    final isRight = i == q.answer;
    Color bg = Colors.white;
    Color border = HubColors.line;
    IconData? icon;
    Color iconColor = HubColors.muted;
    if (picked != null) {
      if (isRight) {
        bg = HubColors.emeraldSoft;
        border = HubColors.emerald;
        icon = Icons.check_circle_rounded;
        iconColor = HubColors.emerald;
      } else if (i == picked) {
        bg = HubColors.roseSoft;
        border = HubColors.rose;
        icon = Icons.cancel_rounded;
        iconColor = HubColors.rose;
      }
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: picked == null ? () => _pick(i) : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: border, width: 1.4),
              boxShadow: HubColors.shadow(),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    q.options[i],
                    textAlign: q.quranOptions ? TextAlign.center : TextAlign.start,
                    style: q.quranOptions
                        ? const TextStyle(
                            fontFamily: 'AmiriQuran',
                            fontSize: 20,
                            height: 1.9,
                            color: HubColors.ink,
                          )
                        : const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 15.5,
                            fontWeight: FontWeight.bold,
                            color: HubColors.ink,
                          ),
                  ),
                ),
                if (icon != null) ...[
                  const SizedBox(width: 8),
                  Icon(icon, color: iconColor),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Result ──

  Widget _result() {
    final total = _questions.length;
    final ratio = total == 0 ? 0.0 : _score / total;
    final message = ratio >= 0.9
        ? 'ما شاء الله! نتيجة ممتازة'
        : ratio >= 0.7
            ? 'أحسنت، بارك الله فيك'
            : ratio >= 0.5
                ? 'جيد، واصل المراجعة'
                : 'راجع جزء عمّ وحاول غداً إن شاء الله';
    return ListView(
      key: const ValueKey('result'),
      padding: const EdgeInsets.only(top: 18, bottom: 30),
      children: [
        Reveal(
          child: HubCard(
            padding: const EdgeInsets.all(22),
            child: Column(
              children: [
                SizedBox(
                  width: 130,
                  height: 130,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox.expand(
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: ratio),
                          duration: const Duration(milliseconds: 1100),
                          curve: Curves.easeOutCubic,
                          builder: (context, v, _) => CircularProgressIndicator(
                            value: v,
                            strokeWidth: 10,
                            strokeCap: StrokeCap.round,
                            backgroundColor: const Color(0xFFEFEAE0),
                            valueColor: AlwaysStoppedAnimation(
                              ratio >= 0.7 ? HubColors.emerald : HubColors.gold,
                            ),
                          ),
                        ),
                      ),
                      Text(
                        '$_score/$total',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 30,
                          fontWeight: FontWeight.bold,
                          color: HubColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(message, style: hubTitle.copyWith(fontSize: 18)),
                Text(
                  'الوقت: ${countdownLabel(_watch.elapsed)}',
                  style: hubMuted,
                ),
                if (_practice)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text('محاولة تدريب — لا تُحسب في اللوحة', style: hubMuted),
                  ),
                if (_saving)
                  const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                if (_saveNote != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_saveNote!, style: hubMuted, textAlign: TextAlign.center),
                  ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => setState(() => _stage = _Stage.intro),
                        child: const Text('لوحة اليوم', style: TextStyle(fontFamily: 'Cairo')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.of(context).maybePop(),
                        style: FilledButton.styleFrom(backgroundColor: HubColors.dome),
                        child: const Text('عودة', style: TextStyle(fontFamily: 'Cairo')),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        Reveal(index: 1, child: _boardCard()),
      ],
    );
  }
}
