import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../logic/calc.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../widgets/common.dart';
import '../widgets/summary_cards.dart';
import '../widgets/txn_sheet.dart';
import '../widgets/txn_tile.dart';

/// Income or expense entries for a period, with + Add. Tap an entry to edit.
class MonthListScreen extends StatelessWidget {
  final TxnType type;
  final DateRange range;
  final PersonFilter person;
  const MonthListScreen({super.key, required this.type, required this.range, required this.person});

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final list = s.txns
        .where((t) => t.type == type && person.matches(t) && range.contains(parseDayKey(t.date)))
        .toList()
      ..sort((a, b) {
        final d = b.date.compareTo(a.date);
        return d != 0 ? d : b.createdAt.compareTo(a.createdAt);
      });
    final total = list.fold<int>(0, (a, t) => a + t.amount);
    final isIncome = type == TxnType.income;
    final label = range.isSingleMonth ? fmtMonthFull(range.start) : '${fmtDate(range.start)} – ${fmtDate(range.end)}';
    return Scaffold(
      appBar: AppBar(title: Text('${isIncome ? 'Income' : 'Spent'} · $label')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showTxnSheet(context,
            type: type, date: range.contains(today()) ? today() : range.start),
        icon: const Icon(Icons.add),
        label: Text(isIncome ? 'Add income' : 'Add expense'),
      ),
      body: ListView(padding: const EdgeInsets.only(bottom: 96), children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: SummaryCard(
              label: '${list.length} entries',
              amount: total,
              color: isIncome ? incomeColor : spentColor,
              icon: isIncome ? Icons.south_west : Icons.north_east),
        ),
        if (list.isEmpty) EmptyNote(isIncome ? 'No income recorded yet.' : 'No expenses yet.'),
        ...groupedTxnList(context, list),
      ]),
    );
  }
}
