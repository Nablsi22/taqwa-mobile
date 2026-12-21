import 'package:flutter/material.dart';

import '../../../azkar/presentation/widgets/tasbih_counter.dart';
import '../../data/dhikr_reporter.dart';
import '../../data/hub_api.dart';
import '../../data/hub_models.dart';
import '../widgets/hub_ui.dart';

/// «المسبحة» for a student: the counter, and the mosque's shared count for
/// the day that every tap adds to.
class TasbihScreen extends StatefulWidget {
  const TasbihScreen({super.key, this.initial});

  final HubDhikr? initial;

  @override
  State<TasbihScreen> createState() => _TasbihScreenState();
}

class _TasbihScreenState extends State<TasbihScreen> {
  HubDhikr? _dhikr;

  @override
  void initState() {
    super.initState();
    _dhikr = widget.initial;
    HubApi().dhikr().then((d) {
      if (mounted && d != null) setState(() => _dhikr = d);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    DhikrReporter.instance.flush();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: HubColors.sand,
        appBar: AppBar(
          title: const Text(
            'المسبحة',
            style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
          ),
          backgroundColor: HubColors.dome,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        body: ListView(
          padding: const EdgeInsets.only(top: 14, bottom: 30),
          children: [
            ValueListenableBuilder<HubDhikr?>(
              valueListenable: DhikrReporter.instance.latest,
              builder: (context, latest, _) {
                final d = latest ?? _dhikr;
                if (d == null) return const SizedBox.shrink();
                return Reveal(
                  child: HubCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.mosque_rounded,
                                color: HubColors.emerald, size: 22),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text('ورد المسجد اليوم', style: hubTitle),
                            ),
                            AnimatedCount(
                              value: d.total,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: HubColors.emerald,
                              ),
                            ),
                            Text(' / ${d.goal}', style: hubMuted),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SoftProgress(value: d.progress),
                        const SizedBox(height: 6),
                        Text(
                          'كل تسبيحة هنا تُضاف إلى ورد المسجد · شارك ${d.people} طالباً',
                          style: hubMuted,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            Reveal(
              index: 1,
              child: HubCard(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
                child: TasbihCounter(onCount: DhikrReporter.instance.add),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
