import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../widgets/category_picker.dart';
import '../widgets/common.dart';
import '../widgets/filters.dart';
import '../widgets/txn_tile.dart';

class TransactionsScreen extends StatefulWidget {
  final ViewFilter filter;
  const TransactionsScreen({super.key, required this.filter});
  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  final _q = TextEditingController();
  String? catId;
  TxnType? type;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.filter,
      builder: (context, _) {
        final s = context.store;
        final f = widget.filter;
        final q = _q.text.trim().toLowerCase();
        final list = s.txns.where((t) {
          if (!f.person.matches(t)) return false;
          if (!f.range.contains(parseDayKey(t.date))) return false;
          if (type != null && t.type != type) return false;
          if (catId != null) {
            final c = s.category(t.categoryId);
            if (c == null || (c.id != catId && c.parentId != catId)) return false;
          }
          if (q.isNotEmpty) {
            final c = s.category(t.categoryId);
            final hay = '${t.note} ${c?.name ?? ''} ${s.account(t.accountId)?.name ?? ''} ${t.amount ~/ 100}'.toLowerCase();
            if (!hay.contains(q)) return false;
          }
          return true;
        }).toList()
          ..sort((a, b) {
            final d = b.date.compareTo(a.date);
            return d != 0 ? d : b.createdAt.compareTo(a.createdAt);
          });
        final total = list.where((t) => t.type == TxnType.expense).fold<int>(0, (a, t) => a + t.amount);
        return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
          FilterBar(filter: f),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: TextField(
              controller: _q,
              decoration: const InputDecoration(
                  hintText: 'Search notes, categories, amounts', prefixIcon: Icon(Icons.search), isDense: true,
                  border: OutlineInputBorder()),
              onChanged: (_) => setState(() {}),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Row(children: [
              for (final (t, l) in [(null, 'All'), (TxnType.expense, 'Expenses'), (TxnType.income, 'Income'), (TxnType.transfer, 'Transfers')])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(label: Text(l), selected: type == t, onSelected: (_) => setState(() => type = t)),
                ),
              InputChip(
                avatar: const Icon(Icons.category_outlined, size: 16),
                label: Text(catId == null ? 'Any category' : (s.category(catId)?.name ?? '')),
                onPressed: () async {
                  final id = await pickCategory(context);
                  if (id != null) setState(() => catId = id);
                },
                onDeleted: catId == null ? null : () => setState(() => catId = null),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text('${list.length} entries · ${inr(total)} spent', style: Theme.of(context).textTheme.bodySmall),
          ),
          if (list.isEmpty) const EmptyNote('No entries match.'),
          ...groupedTxnList(context, list),
        ]);
      },
    );
  }
}
