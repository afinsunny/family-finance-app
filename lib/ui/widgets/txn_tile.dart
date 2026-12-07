import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../models/models.dart';
import '../scope.dart';
import 'common.dart';
import 'txn_sheet.dart';

class TxnTile extends StatelessWidget {
  final Txn t;
  const TxnTile(this.t, {super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final cs = Theme.of(context).colorScheme;
    final c = s.category(t.categoryId);
    final planned = parseDayKey(t.date).isAfter(today());
    final acc = s.account(t.accountId);
    String title;
    if (t.type == TxnType.transfer) {
      title = '${acc?.name ?? '?'} → ${s.account(t.toAccountId)?.name ?? '?'}';
    } else {
      title = c?.name ?? 'Uncategorised';
    }
    final sub = [
      if (t.note.isNotEmpty) t.note,
      if (t.type != TxnType.transfer && acc != null) acc.name,
      s.personName(t.enteredBy),
    ].join(' · ');
    final sign = switch (t.type) { TxnType.expense => '-', TxnType.income => '+', TxnType.transfer => '' };
    final color = switch (t.type) {
      TxnType.expense => null,
      TxnType.income => const Color(0xFF10B981),
      TxnType.transfer => cs.primary,
    };
    return Opacity(
      opacity: planned ? 0.6 : 1,
      child: ListTile(
        leading: t.type == TxnType.transfer
            ? const CircleAvatar(child: Icon(Icons.swap_horiz))
            : CategoryAvatar(c),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('$sign${inr(t.amount)}', style: TextStyle(fontWeight: FontWeight.w600, color: color)),
          if (planned) const Text('planned', style: TextStyle(fontSize: 11)),
        ]),
        onTap: () => showTxnSheet(context, edit: t),
      ),
    );
  }
}

/// List of entries grouped under date headers.
List<Widget> groupedTxnList(BuildContext context, List<Txn> txns) {
  final out = <Widget>[];
  String? last;
  for (final t in txns) {
    if (t.date != last) {
      last = t.date;
      final d = parseDayKey(t.date);
      final dayTotal = txns
          .where((x) => x.date == t.date && x.type == TxnType.expense)
          .fold<int>(0, (a, x) => a + x.amount);
      out.add(Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
        child: Row(children: [
          Expanded(
              child: Text(sameDay(d, today()) ? 'Today · ${fmtDate(d)}' : fmtDate(d),
                  style: Theme.of(context).textTheme.labelLarge)),
          if (dayTotal > 0) Text('-${inr(dayTotal)}', style: Theme.of(context).textTheme.labelMedium),
        ]),
      ));
    }
    out.add(TxnTile(t));
  }
  return out;
}
