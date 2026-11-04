import 'package:flutter/material.dart';

import '../theme/taqwa_colors.dart';

// ═══════════════════════════════════════════════════════════════════════════
// Number tiles that explain themselves.
//
// The admin's home screen and the course director's home screen show the
// same kind of figure — students, attendance, teachers — in the same small
// white tile: an icon, one number, a short caption. Tapping a tile opens a
// bottom sheet that says, in plain Modern Standard Arabic, what the number
// counts, which day it describes and which rule produced it, so nobody has
// to guess what «النشِطون: 61» means.
//
// One widget for both screens keeps the two looking and behaving the same.
// ═══════════════════════════════════════════════════════════════════════════

/// What one number means, shown when its tile is tapped.
@immutable
class StatExplanation {
  const StatExplanation({
    required this.title,
    required this.points,
    this.note,
    this.actionLabel,
    this.onAction,
  }) : assert(
          (actionLabel == null) == (onAction == null),
          'actionLabel and onAction go together',
        );

  /// The heading of the sheet, e.g. «الطلاب النشِطون».
  final String title;

  /// Short sentences, one idea each.
  final List<String> points;

  /// A closing line set apart from the points: a rule or a caveat.
  final String? note;

  /// One way onward from the explanation, e.g. «عرض الجلسة».
  final String? actionLabel;
  final VoidCallback? onAction;
}

/// One small figure: icon, number, caption. With an [explanation] the tile
/// is a button that opens it; a faint «ⓘ» in its corner says so.
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.explanation,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final StatExplanation? explanation;

  static const _radius = 14.0;

  @override
  Widget build(BuildContext context) {
    final tappable = explanation != null;
    return Semantics(
      button: tappable,
      label: '$label: $value',
      hint: tappable ? 'اضغط لعرض الشرح' : null,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_radius),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.12),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(_radius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: tappable
                ? () => showStatExplanation(
                      context,
                      icon: icon,
                      color: color,
                      value: value,
                      explanation: explanation!,
                    )
                : null,
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, color: color, size: 24),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          value,
                          maxLines: 1,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: color,
                          ),
                        ),
                      ),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          height: 1.45,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
                if (tappable)
                  PositionedDirectional(
                    top: 7,
                    end: 7,
                    child: Icon(
                      Icons.info_outline_rounded,
                      size: 13,
                      color: Colors.grey.shade400,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tiles in rows of [columns]. Tiles in one row share its height, and a
/// short last row keeps the same tile width as the rows above it.
class StatTileGrid extends StatelessWidget {
  const StatTileGrid({
    super.key,
    required this.tiles,
    this.columns = 2,
    this.spacing = 10,
  }) : assert(columns > 0);

  final List<StatTile> tiles;
  final int columns;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var start = 0; start < tiles.length; start += columns) {
      final cells = <Widget>[];
      for (var i = 0; i < columns; i++) {
        if (i > 0) cells.add(SizedBox(width: spacing));
        final index = start + i;
        cells.add(
          Expanded(child: index < tiles.length ? tiles[index] : const SizedBox.shrink()),
        );
      }
      if (rows.isNotEmpty) rows.add(SizedBox(height: spacing));
      rows.add(
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: cells),
        ),
      );
    }
    return Column(mainAxisSize: MainAxisSize.min, children: rows);
  }
}

/// Opens [explanation] in a bottom sheet headed by the tile's icon and number.
Future<void> showStatExplanation(
  BuildContext context, {
  required IconData icon,
  required Color color,
  required String value,
  required StatExplanation explanation,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.82),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              _SheetHeading(icon: icon, color: color, title: explanation.title, value: value),
              const SizedBox(height: 16),
              for (final point in explanation.points) _SheetPoint(point),
              if (explanation.note != null) ...[
                const SizedBox(height: 6),
                _SheetNote(explanation.note!),
              ],
              const SizedBox(height: 20),
              if (explanation.onAction != null) ...[
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () {
                      Navigator.pop(sheetContext);
                      explanation.onAction!();
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: TaqwaColors.domeBlue,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          explanation.actionLabel!,
                          style: const TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(width: 6),
                        // Points the reading way: towards the left in Arabic.
                        const Icon(Icons.arrow_forward_rounded, size: 18),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    child: const Text(
                      'فهمت',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 14.5, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ] else
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    style: FilledButton.styleFrom(
                      backgroundColor: TaqwaColors.domeBlue,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text(
                      'فهمت',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _SheetHeading extends StatelessWidget {
  const _SheetHeading({
    required this.icon,
    required this.color,
    required this.title,
    required this.value,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
          child: Icon(icon, color: color, size: 24),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: Color(0xFF2C3E50),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: TextStyle(fontFamily: 'Cairo', fontSize: 26, fontWeight: FontWeight.bold, color: color),
        ),
      ],
    );
  }
}

class _SheetPoint extends StatelessWidget {
  const _SheetPoint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 10),
            width: 6,
            height: 6,
            decoration: const BoxDecoration(color: TaqwaColors.minaretGold, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, height: 1.75, color: Color(0xFF34495E)),
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetNote extends StatelessWidget {
  const _SheetNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F9FB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: TaqwaColors.dividerColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.rule_rounded, size: 18, color: Colors.grey.shade600),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontFamily: 'Cairo', fontSize: 12.5, height: 1.7, color: Colors.grey.shade700),
            ),
          ),
        ],
      ),
    );
  }
}
