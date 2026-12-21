import 'dart:convert';

import '../../../core/storage/secure_storage_service.dart';
import '../domain/damascus_clock.dart';
import 'hub_api.dart';
import 'hub_models.dart';

/// Prayer times and Hijri dates for the coming weeks, kept on the phone so
/// the page shows the right times even with no connection.
///
/// The server computes everything (the ministry's method, the admin's
/// corrections); the phone only stores the last answer it got.
class CalendarRepository {
  CalendarRepository._();

  static final CalendarRepository instance = CalendarRepository._();

  static const _key = 'hub_calendar_v1';

  final _api = HubApi();
  final _storage = SecureStorageService();

  CalendarData? _memory;

  /// What the phone already has (instantly), or null.
  Future<CalendarData?> cached() async {
    if (_memory != null) return _memory;
    try {
      final raw = await _storage.readSetting(_key);
      if (raw == null || raw.isEmpty) return null;
      final data = CalendarData.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
      DamascusClock.offsetMinutes = data.utcOffsetMinutes;
      _memory = data;
      return data;
    } catch (_) {
      return null;
    }
  }

  /// Fresh from the server (45 days from today), stored for next time.
  Future<CalendarData> refresh() async {
    final raw = await _api.calendarRaw(days: 45);
    final data = CalendarData.fromJson(raw);
    DamascusClock.offsetMinutes = data.utcOffsetMinutes;
    _memory = data;
    try {
      await _storage.writeSetting(_key, jsonEncode(raw));
    } catch (_) {}
    return data;
  }

  /// One month for the روزنامة (not stored).
  Future<CalendarData> month(int year, int month) {
    final first = DateTime.utc(year, month, 1);
    final days = DateTime.utc(year, month + 1, 1).difference(first).inDays;
    return _api.calendar(from: DamascusClock.iso(first), days: days);
  }
}
