import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../features/terms/presentation/providers/term_provider.dart';
import '../theme/taqwa_colors.dart';
import '../utils/record_date.dart';

/// Earliest day an entry may be dated: the first day of the active course.
///
/// Every entry is filed under the ACTIVE course, so an earlier day would put
/// it in the wrong course's history. The backend enforces the same bound
/// (TermsService.resolveRecordTimestamp); this is the friendly guard.
DateTime recordDateEarliest(BuildContext context) {
  DateTime? start;
  try {
    start = Provider.of<TermProvider>(context, listen: false)
        .activeTerm
        ?.startDate;
  } on ProviderNotFoundException {
    start = null;
  }
  final today = RecordDate.today();
  if (start == null) return DateTime(today.year - 1, today.month, today.day);
  final first = RecordDate.dateOnly(start);
  return first.isAfter(today) ? today : first;
}

/// The app's date picker, bounded to [recordDateEarliest] … today.
Future<DateTime?> showRecordDatePicker(
  BuildContext context, {
  required DateTime initial,
}) {
  final first = recordDateEarliest(context);
  final last = RecordDate.today();
  var init = RecordDate.dateOnly(initial);
  if (init.isBefore(first)) init = first;
  if (init.isAfter(last)) init = last;

  return showDatePicker(
    context: context,
    initialDate: init,
    firstDate: first,
    lastDate: last,
    helpText: 'اختر تاريخ التسجيل',
    cancelText: 'إلغاء',
    confirmText: 'تأكيد',
    builder: (context, child) => Theme(
      data: Theme.of(context).copyWith(
        colorScheme: const ColorScheme.light(
          primary: TaqwaColors.domeBlue,
          onPrimary: Colors.white,
          surface: Colors.white,
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(foregroundColor: TaqwaColors.domeBlue),
        ),
      ),
      child: child!,
    ),
  );
}

/// A tappable «تاريخ التسجيل» row: the chosen day in Arabic, a badge that
/// says whether it is today or an earlier day, and the picker on tap.
class RecordDateTile extends StatelessWidget {
  const RecordDateTile({
    super.key,
    required this.date,
    required this.onChanged,
    this.label = 'تاريخ التسجيل',
    this.enabled = true,
  });

  final DateTime date;
  final ValueChanged<DateTime> onChanged;
  final String label;
  final bool enabled;

  Future<void> _pick(BuildContext context) async {
    final picked = await showRecordDatePicker(context, initial: date);
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final isToday = RecordDate.isToday(date);
    final badgeColor =
        isToday ? TaqwaColors.islamicGreen : TaqwaColors.minaretGold;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: enabled ? () => _pick(context) : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isToday
                  ? Colors.grey.shade200
                  : TaqwaColors.minaretGold.withValues(alpha: 0.6),
              width: isToday ? 1 : 1.5,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: TaqwaColors.domeBlue.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.calendar_month_rounded,
                    color: TaqwaColors.domeBlue, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    Text(
                      RecordDate.formatArabic(date),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: TaqwaColors.domeBlue,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isToday ? 'اليوم' : 'تاريخ سابق',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: isToday
                        ? TaqwaColors.islamicGreen
                        : const Color(0xFF9A7D0A),
                  ),
                ),
              ),
              if (enabled) ...[
                const SizedBox(width: 6),
                Icon(Icons.edit_calendar_rounded,
                    size: 20, color: Colors.grey.shade500),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
