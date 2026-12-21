import '../../../core/constants/quran_metadata.dart';
import 'juz_amma.dart';

// ═══════════════════════════════════════════════════════════════════════════
// «مسابقة اليوم» — ten questions from جزء عمّ, the same for every student on
// a given day (the day is the seed), so they can compare results.
//
// Every question is built from the verses themselves (juz_amma.dart) and from
// the surah order — nothing interpretive, nothing from memory:
//   • a verse is only quoted when its words appear once in the whole Quran;
//   • «أكمل الآية» shows only as many words as identify the verse uniquely;
//   • no wrong option may equal the right one.
// ═══════════════════════════════════════════════════════════════════════════

enum QuizKind { completeVerse, nextVerse, whichSurah, firstVerse, nextSurah, verseCount }

class QuizQuestion {
  const QuizQuestion({
    required this.kind,
    required this.prompt,
    this.quote,
    required this.options,
    required this.answer,
    this.quranOptions = false,
  });

  final QuizKind kind;
  final String prompt;

  /// Quran text shown with the question (null for surah questions).
  final String? quote;
  final List<String> options;

  /// Index of the right option.
  final int answer;

  /// The options are Quran text (shown in the mushaf font).
  final bool quranOptions;
}

/// Park–Miller "minimal standard" generator. Products stay below 2^53, so it
/// gives the same numbers on phones and on the web.
class _Rng {
  _Rng(int seed) : _s = (seed.abs() % 2147483646) + 1;
  int _s;

  int next() {
    _s = (_s * 16807) % 2147483647;
    return _s;
  }

  int below(int n) => next() % n;

  T pick<T>(List<T> list) => list[below(list.length)];

  void shuffle<T>(List<T> list) {
    for (var i = list.length - 1; i > 0; i--) {
      final j = below(i + 1);
      final t = list[i];
      list[i] = list[j];
      list[j] = t;
    }
  }
}

final RegExp _pauseOnly = RegExp(r'^[\u06D6-\u06ED]+$');
final RegExp _marks = RegExp(
  r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640]',
);

/// Words of a verse; a pause mark stays with the word before it.
List<String> verseWords(String verse) {
  final out = <String>[];
  for (final t in verse.split(' ')) {
    if (t.isEmpty) continue;
    if (_pauseOnly.hasMatch(t) && out.isNotEmpty) {
      out[out.length - 1] = '${out.last} $t';
    } else {
      out.add(t);
    }
  }
  return out;
}

/// Letters only — to tell two options apart.
String _plain(String s) => s
    .replaceAll(_marks, '')
    .replaceAll(RegExp('[\u0671\u0623\u0625\u0622]'), 'ا')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

class _Ref {
  const _Ref(this.surah, this.index);
  final JuzAmmaSurah surah;
  final int index;

  String get text => surah.verses[index];
  bool get unique => surah.unique[index] == '1';
  int get prefix => surah.prefix[index];
  int get words => verseWords(text).length;
}

class DailyQuiz {
  DailyQuiz._();

  static const int length = 10;

  /// The day's questions. [isoDay] is 'YYYY-MM-DD' (Damascus).
  static List<QuizQuestion> forDay(String isoDay) {
    final parts = isoDay.split('-').map(int.parse).toList();
    final rng = _Rng(parts[0] * 372 + parts[1] * 31 + parts[2] + 7919);
    for (var i = 0; i < 5; i++) {
      rng.next();
    }

    final all = <_Ref>[
      for (final s in juzAmma)
        for (var i = 0; i < s.verses.length; i++) _Ref(s, i),
    ];

    final plan = <QuizKind>[
      QuizKind.completeVerse,
      QuizKind.completeVerse,
      QuizKind.completeVerse,
      QuizKind.nextVerse,
      QuizKind.nextVerse,
      QuizKind.whichSurah,
      QuizKind.whichSurah,
      QuizKind.firstVerse,
      QuizKind.nextSurah,
      QuizKind.verseCount,
    ];
    rng.shuffle(plan);

    final used = <String>{};
    final out = <QuizQuestion>[];
    for (final kind in plan) {
      QuizQuestion? q;
      for (var attempt = 0; attempt < 40 && q == null; attempt++) {
        q = _build(kind, rng, all, used);
      }
      if (q != null) out.add(q);
    }
    return out;
  }

  static QuizQuestion? _build(
    QuizKind kind,
    _Rng rng,
    List<_Ref> all,
    Set<String> used,
  ) {
    switch (kind) {
      case QuizKind.completeVerse:
        return _completeVerse(rng, all, used);
      case QuizKind.nextVerse:
        return _nextVerse(rng, all, used);
      case QuizKind.whichSurah:
        return _whichSurah(rng, all, used);
      case QuizKind.firstVerse:
        return _firstVerse(rng, used);
      case QuizKind.nextSurah:
        return _nextSurah(rng, used);
      case QuizKind.verseCount:
        return _verseCount(rng, used);
    }
  }

  static QuizQuestion? _completeVerse(_Rng rng, List<_Ref> all, Set<String> used) {
    final r = rng.pick(all);
    final key = 'v${r.surah.number}:${r.index}';
    if (used.contains(key) || r.prefix == 0 || r.words > 16) return null;
    final words = verseWords(r.text);
    final head = words.take(r.prefix).join(' ');
    final tail = words.skip(r.prefix).join(' ');
    final wrong = _otherTails(rng, all, r, tail);
    if (wrong == null) return null;
    used.add(key);
    return _withOptions(
      rng,
      kind: QuizKind.completeVerse,
      prompt: 'أكمل الآية الكريمة:',
      quote: '$head …',
      right: tail,
      wrong: wrong,
      quran: true,
    );
  }

  static QuizQuestion? _nextVerse(_Rng rng, List<_Ref> all, Set<String> used) {
    final r = rng.pick(all);
    final key = 'v${r.surah.number}:${r.index}';
    if (used.contains(key) ||
        !r.unique ||
        r.index + 1 >= r.surah.verses.length ||
        r.words > 14) {
      return null;
    }
    final right = r.surah.verses[r.index + 1];
    if (verseWords(right).length > 14) return null;
    final pool = [
      for (var i = 0; i < r.surah.verses.length; i++)
        if (i != r.index && i != r.index + 1) r.surah.verses[i],
    ];
    final wrong = _distinct(rng, pool, right, 3, maxWords: 14);
    if (wrong == null) return null;
    used.add(key);
    return _withOptions(
      rng,
      kind: QuizKind.nextVerse,
      prompt: 'ما الآية التي تلي قوله تعالى:',
      quote: r.text,
      right: right,
      wrong: wrong,
      quran: true,
    );
  }

  static QuizQuestion? _whichSurah(_Rng rng, List<_Ref> all, Set<String> used) {
    final r = rng.pick(all);
    final key = 'v${r.surah.number}:${r.index}';
    if (used.contains(key) || !r.unique || r.words < 3 || r.words > 14) {
      return null;
    }
    // A verse that names its own surah would give the answer away.
    final name = getSuraName(r.surah.number);
    if (_plain(r.text).contains(_plain(name).replaceFirst('ال', ''))) {
      return null;
    }
    used.add(key);
    return _withOptions(
      rng,
      kind: QuizKind.whichSurah,
      prompt: 'من أيّ سورة هذه الآية؟',
      quote: r.text,
      right: name,
      wrong: _otherSurahNames(rng, {r.surah.number}),
    );
  }

  static QuizQuestion? _firstVerse(_Rng rng, Set<String> used) {
    final s = rng.pick(juzAmma);
    final key = 'f${s.number}';
    if (used.contains(key)) return null;
    final right = s.verses.first;
    final pool = [
      for (final o in juzAmma)
        if (o.number != s.number) o.verses.first,
    ];
    final wrong = _distinct(rng, pool, right, 3, maxWords: 14);
    if (wrong == null) return null;
    used.add(key);
    return _withOptions(
      rng,
      kind: QuizKind.firstVerse,
      prompt: 'بأيّ آية تبدأ سورة ${getSuraName(s.number)}؟',
      right: right,
      wrong: wrong,
      quran: true,
    );
  }

  static QuizQuestion? _nextSurah(_Rng rng, Set<String> used) {
    final n = 78 + rng.below(36); // 78…113
    final key = 's$n';
    if (used.contains(key)) return null;
    used.add(key);
    return _withOptions(
      rng,
      kind: QuizKind.nextSurah,
      prompt: 'ما السورة التي تأتي بعد سورة ${getSuraName(n)} في المصحف؟',
      right: getSuraName(n + 1),
      wrong: _otherSurahNames(rng, {n, n + 1}),
    );
  }

  static QuizQuestion? _verseCount(_Rng rng, Set<String> used) {
    final s = rng.pick(juzAmma);
    final key = 'c${s.number}';
    if (used.contains(key)) return null;
    final count = s.verses.length;
    final wrong = <int>{};
    for (var guard = 0; wrong.length < 3 && guard < 50; guard++) {
      final d = 1 + rng.below(5);
      final v = rng.below(2) == 0 ? count - d : count + d;
      if (v >= 3 && v != count) wrong.add(v);
    }
    if (wrong.length < 3) return null;
    used.add(key);
    return _withOptions(
      rng,
      kind: QuizKind.verseCount,
      prompt: 'كم عدد آيات سورة ${getSuraName(s.number)}؟',
      right: '$count',
      wrong: [for (final w in wrong) '$w'],
    );
  }

  /// Endings of other verses, as wrong answers to «أكمل الآية».
  static List<String>? _otherTails(
    _Rng rng,
    List<_Ref> all,
    _Ref r,
    String right,
  ) {
    final pool = <String>[];
    for (final o in all) {
      if (identical(o.surah, r.surah) && o.index == r.index) continue;
      final w = verseWords(o.text);
      if (w.length < 3 || w.length > 16) continue;
      pool.add(w.skip((w.length / 2).ceil()).join(' '));
    }
    return _distinct(rng, pool, right, 3, maxWords: 10);
  }

  /// [n] options from [pool], different from [right] and from each other.
  static List<String>? _distinct(
    _Rng rng,
    List<String> pool,
    String right,
    int n, {
    int maxWords = 99,
  }) {
    final seen = {_plain(right)};
    final out = <String>[];
    for (var guard = 0; out.length < n && guard < 200 && pool.isNotEmpty; guard++) {
      final c = rng.pick(pool);
      if (verseWords(c).length > maxWords) continue;
      if (seen.add(_plain(c))) out.add(c);
    }
    return out.length == n ? out : null;
  }

  static List<String> _otherSurahNames(_Rng rng, Set<int> exclude) {
    final out = <String>[];
    final taken = {...exclude};
    while (out.length < 3) {
      final n = 78 + rng.below(37); // 78…114
      if (taken.add(n)) out.add(getSuraName(n));
    }
    return out;
  }

  static QuizQuestion _withOptions(
    _Rng rng, {
    required QuizKind kind,
    required String prompt,
    String? quote,
    required String right,
    required List<String> wrong,
    bool quran = false,
  }) {
    final options = [right, ...wrong];
    rng.shuffle(options);
    return QuizQuestion(
      kind: kind,
      prompt: prompt,
      quote: quote,
      options: options,
      answer: options.indexOf(right),
      quranOptions: quran,
    );
  }
}
