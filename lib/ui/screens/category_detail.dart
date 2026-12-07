import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../logic/calc.dart';
import '../scope.dart';
import '../widgets/common.dart';
import '../widgets/txn_tile.dart';

class CategoryDetailScreen extends StatelessWidget {
  final String categoryId;
  final DateRange range;
  final PersonFilter person;
  const CategoryDetailScreen({super.key, required this.categoryId, required this.range, required this.person});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final calc = Calc(s);
    final c = s.category(categoryId);
    final entries = calc.entriesOf(categoryId, range, person);
    final bySub = <String, int>{};
    for (final t in entries) {
      if (calc.isPlanned(t)) continue;
      final k = s.category(t.categoryId)?.id ?? '';
      bySub[k] = (bySub[k] ?? 0) + t.amount;
    }
    final total = bySub.values.fold<int>(0, (a, b) => a + b);
    final subs = bySub.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return Scaffold(
      appBar: AppBar(title: Text(c?.name ?? 'Uncategorised')),
      body: ListView(children: [
        SectionCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(range.isSingleMonth ? fmtMonthFull(range.start) : '${fmtDate(range.start)} – ${fmtDate(range.end)}'),
            const SizedBox(height: 4),
            Stat('Spent', total),
            if (subs.length > 1) ...[
              const SizedBox(height: 8),
              for (final e in subs)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    Expanded(child: Text(s.category(e.key)?.name ?? '')),
                    Text(inr(e.value)),
                  ]),
                ),
            ],
          ]),
        ),
        if (entries.isEmpty) const EmptyNote('No entries.'),
        ...groupedTxnList(context, entries),
      ]),
    );
  }
}
