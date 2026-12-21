import 'dart:async';

import 'package:flutter/foundation.dart';

import 'hub_api.dart';
import 'hub_models.dart';

/// Adds a student's tasbih to «ورد المسجد» — the whole mosque's count for
/// the day. Taps are gathered and sent every few seconds, never one request
/// per tap; a failed send is kept and tried again later.
class DhikrReporter {
  DhikrReporter._();

  static final DhikrReporter instance = DhikrReporter._();

  final _api = HubApi();

  /// The mosque's count after the last successful send.
  final ValueNotifier<HubDhikr?> latest = ValueNotifier<HubDhikr?>(null);

  int _pending = 0;
  Timer? _timer;
  bool _sending = false;

  void add(int count) {
    if (count <= 0) return;
    _pending += count;
    _timer ??= Timer(const Duration(seconds: 6), flush);
  }

  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    if (_sending || _pending <= 0) return;
    final n = _pending > 1000 ? 1000 : _pending;
    _pending -= n;
    _sending = true;
    try {
      final d = await _api.addDhikr(n);
      if (d != null) latest.value = d;
    } on HubError catch (e) {
      // Refused for good (not a student, old server): drop it.
      if (!e.rejected) _pending += n;
    } catch (_) {
      _pending += n;
    } finally {
      _sending = false;
      if (_pending > 0) {
        _timer ??= Timer(const Duration(seconds: 20), flush);
      }
    }
  }
}
