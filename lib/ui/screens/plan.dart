import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../data/store.dart';
import '../../logic/calc.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../widgets/category_picker.dart';
import '../widgets/common.dart';
import '../widgets/txn_sheet.dart';
import 'plan_extra.dart';
import 'recurring_edit.dart';

class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key});
  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> {
  DateTime month = monthStart(DateTime.now());
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
      if (tab < 2)
      Row(children: [
        IconButton(onPressed: () => setState(() => month = addMonths(month, -1)), icon: const Icon(Icons.chevron_left)),
        Expanded(
            child: Center(
                child: Text(fmtMonthFull(month), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)))),
        IconButton(onPressed: () => setState(() => month = addMonths(month, 1)), icon: const Icon(Icons.chevron_right)),
      ]),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 0, label: FittedBox(child: Text('Budgets'))),
            ButtonSegment(value: 1, label: FittedBox(child: Text('Recurring'))),
            ButtonSegment(value: 2, label: FittedBox(child: Text('Cash flow'))),
            ButtonSegment(value: 3, label: FittedBox(child: Text('Events'))),
          ],
          selected: {tab},
          onSelectionChanged: (v) => setState(() => tab = v.first),
        ),
      ),
      if (tab >= 2) const SizedBox(height: 8),
      switch (tab) {
        0 => _Budgets(month: month),
        1 => _RecurringList(month: month),
        2 => const CashFlowView(),
        _ => const EventsView(),
      },
    ]);
  }
}

// ---------------- budgets ----------------
class _Budgets extends StatelessWidget {
  final DateTime month;
  const _Budgets({required this.month});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final calc = Calc(s);
    final rows = calc.budgetRows(month);
    final total = rows.fold<int>(0, (a, r) => a + (r.budget ?? 0));
    final spent = rows.fold<int>(0, (a, r) => a + r.spent);
    final income = calc.plannedIncome(month);
    final fixed = calc
        .allOccurrences(DateRange.month(month), direction: CatKind.expense)
        .fold<int>(0, (a, o) => a + o.amount);
    return Column(children: [
      SectionCard(
        child: Column(children: [
          Row(children: [
            Expanded(child: Stat('Expected income', income)),
            Expanded(child: Stat('Recurring', fixed)),
            Expanded(child: Stat('Budgets', total)),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: Text(
                'Left after recurring + budgets: ${inr(income - fixed - total)}',
                style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: income - fixed - total < 0 ? Theme.of(context).colorScheme.error : null),
              ),
            ),
          ]),
          const SizedBox(height: 4),
          Text('Spent against budgets so far: ${inr(spent)}', style: Theme.of(context).textTheme.bodySmall),
        ]),
      ),
      SectionCard(
        title: 'Category budgets',
        trailing: TextButton.icon(
          onPressed: () async {
            final id = await pickCategory(context, title: 'Budget for which category?');
            if (id != null && context.mounted) showBudgetSheet(context, id, month);
          },
          icon: const Icon(Icons.add),
          label: const Text('Add'),
        ),
        child: rows.isEmpty
            ? const EmptyNote('No budgets yet.')
            : Column(children: [
                for (final r in rows) ...[
                  _BudgetTile(row: r, month: month),
                  for (final sr in r.subs) _BudgetTile(row: sr, month: month, indent: true),
                  const Divider(height: 8),
                ],
              ]),
      ),
    ]);
  }
}

class _BudgetTile extends StatelessWidget {
  final BudgetRow row;
  final DateTime month;
  final bool indent;
  const _BudgetTile({required this.row, required this.month, this.indent = false});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final b = row.budget;
    final calc = Calc(context.store);
    final own = calc.budgetFor(row.category.id, month);
    return InkWell(
      onTap: () => showBudgetSheet(context, row.category.id, month),
      child: Padding(
        padding: EdgeInsets.only(left: indent ? 24 : 0, top: 6, bottom: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            CategoryAvatar(row.category, size: indent ? 24 : 30),
            const SizedBox(width: 8),
            Expanded(
              child: Text(row.category.name,
                  style: TextStyle(fontWeight: indent ? FontWeight.w400 : FontWeight.w600)),
            ),
            if (own?.daily == true) Icon(Icons.today, size: 14, color: cs.onSurfaceVariant),
            const SizedBox(width: 4),
            Text(b == null ? inr(row.spent) : '${inr(row.spent)} / ${inr(b)}',
                style: TextStyle(color: row.over ? cs.error : null, fontWeight: FontWeight.w500)),
          ]),
          if (b != null) ...[
            const SizedBox(height: 6),
            BudgetBar(spent: row.spent, budget: b),
            if (row.over)
              Text('${inr(row.spent - b)} over', style: TextStyle(color: cs.error, fontSize: 12))
            else
              Text('${inr(b - row.spent)} left', style: Theme.of(context).textTheme.bodySmall),
          ],
        ]),
      ),
    );
  }
}

Future<void> showBudgetSheet(BuildContext context, String categoryId, DateTime month) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _BudgetSheet(categoryId: categoryId, month: month),
  );
}

class _BudgetSheet extends StatefulWidget {
  final String categoryId;
  final DateTime month;
  const _BudgetSheet({required this.categoryId, required this.month});
  @override
  State<_BudgetSheet> createState() => _BudgetSheetState();
}

class _BudgetSheetState extends State<_BudgetSheet> {
  final _v = TextEditingController();
  bool isPercent = false, daily = true, onlyThisMonth = false;
  Budget? existing;
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final calc = Calc(StoreScope.read(context));
    existing = calc.budgetFor(widget.categoryId, widget.month);
    final e = existing;
    if (e != null) {
      isPercent = e.isPercent;
      daily = e.daily;
      onlyThisMonth = e.month != null;
      _v.text = e.isPercent ? e.percent.toString() : '${e.amount ~/ 100}';
    }
  }

  @override
  void dispose() {
    _v.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final calc = Calc(s);
    final c = s.category(widget.categoryId);
    final income = calc.plannedIncome(widget.month);
    final val = isPercent ? double.tryParse(_v.text.trim()) : null;
    final amt = isPercent ? null : parseAmount(_v.text);
    final preview = isPercent && val != null ? inr((income * val / 100).round()) : null;
    final valid = isPercent ? (val != null && val >= 0 && val <= 100) : (amt != null);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Budget · ${c?.name ?? ''}', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        SegmentedButton<bool>(
          segments: const [ButtonSegment(value: false, label: Text('Amount ₹')), ButtonSegment(value: true, label: Text('% of income'))],
          selected: {isPercent},
          onSelectionChanged: (v) => setState(() => isPercent = v.first),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _v,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
          decoration: InputDecoration(
            labelText: isPercent ? 'Percent of expected income' : 'Monthly amount',
            prefixText: isPercent ? null : '₹ ',
            suffixText: isPercent ? '%' : null,
            helperText: preview != null ? '= $preview of ${inr(income)} expected income' : null,
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Count in daily budget'),
          subtitle: const Text('Day-to-day spending like groceries and eating out'),
          value: daily,
          onChanged: (v) => setState(() => daily = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Only for ${fmtMonthFull(widget.month)}'),
          subtitle: const Text('Off = every month'),
          value: onlyThisMonth,
          onChanged: (v) => setState(() => onlyThisMonth = v),
        ),
        const SizedBox(height: 8),
        Row(children: [
          if (existing != null)
            TextButton(
              onPressed: () {
                s.remove(Col.budgets, existing!.id);
                Navigator.pop(context);
              },
              child: const Text('Remove budget'),
            ),
          const Spacer(),
          FilledButton(
            onPressed: !valid
                ? null
                : () {
                    final mk = onlyThisMonth ? monthKey(widget.month) : null;
                    // editing a default budget while choosing "only this month" creates an override
                    final b = (existing != null && existing!.month == mk)
                        ? existing!
                        : Budget(newId(), 0, 0, '', false, categoryId: widget.categoryId, month: mk);
                    b
                      ..isPercent = isPercent
                      ..percent = val ?? 0
                      ..amount = amt ?? 0
                      ..daily = daily;
                    s.put(Col.budgets, b);
                    Navigator.pop(context);
                  },
            child: const Text('Save'),
          ),
        ]),
      ]),
    );
  }
}

// ---------------- recurring ----------------
class _RecurringList extends StatelessWidget {
  final DateTime month;
  const _RecurringList({required this.month});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final calc = Calc(s);
    final occ = calc.allOccurrences(DateRange.month(month));
    final due = occ.where((o) => o.rule.direction == CatKind.expense).toList();
    final inc = occ.where((o) => o.rule.direction == CatKind.income).toList();
    final unpaid = due.where((o) => !o.paid).fold<int>(0, (a, o) => a + o.rule.amount);
    final rules = s.recurring.toList()..sort((a, b) => a.name.compareTo(b.name));
    String freq(int m) => switch (m) {
          1 => 'Monthly',
          2 => 'Every 2 months',
          3 => 'Quarterly',
          6 => 'Every 6 months',
          12 => 'Yearly',
          _ => 'Every $m months',
        };
    return Column(children: [
      SectionCard(
        title: 'Due in ${fmtMonthFull(month)}',
        trailing: Text('${inr(unpaid)} unpaid', style: const TextStyle(fontWeight: FontWeight.w600)),
        child: due.isEmpty
            ? const EmptyNote('Nothing due this month.')
            : Column(children: [for (final o in due) _OccTile(o)]),
      ),
      if (inc.isNotEmpty)
        SectionCard(title: 'Expected income', child: Column(children: [for (final o in inc) _OccTile(o)])),
      SectionCard(
        title: 'All recurring payments',
        trailing: TextButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RecurringEditScreen())),
          icon: const Icon(Icons.add),
          label: const Text('Add'),
        ),
        child: Column(children: [
          for (final r in rules)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CategoryAvatar(s.category(r.categoryId), size: 32),
              title: Text(r.name, style: TextStyle(decoration: r.active ? null : TextDecoration.lineThrough)),
              subtitle: Text(
                  '${freq(r.everyMonths)} · day ${r.day} · from ${fmtMonth(parseMonthKey(r.startMonth))}${r.direction == CatKind.income ? ' · income' : ''}'),
              trailing: Text(r.amount == 0 ? 'set amount' : inr(r.amount)),
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => RecurringEditScreen(edit: r))),
            ),
        ]),
      ),
    ]);
  }
}

class _OccTile extends StatelessWidget {
  final Occurrence o;
  const _OccTile(this.o);
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final cs = Theme.of(context).colorScheme;
    final overdue = !o.paid && o.date.isBefore(today());
    final isIncome = o.rule.direction == CatKind.income;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CategoryAvatar(s.category(o.rule.categoryId), size: 32),
      title: Text(o.rule.name),
      subtitle: Text(o.paid
          ? '${isIncome ? 'Received' : 'Paid'} ${fmtDate(parseDayKey(o.paidBy!.date))}'
          : (overdue ? 'Overdue · was due ${fmtDate(o.date)}' : 'Due ${fmtDate(o.date)}')),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(o.amount == 0 ? '—' : inr(o.amount), style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(width: 6),
        o.paid
            ? IconButton(
                tooltip: 'Mark unpaid',
                icon: const Icon(Icons.check_circle, color: Color(0xFF10B981)),
                onPressed: () async {
                  final ok = await confirm(context, 'Mark as unpaid?',
                      'This removes the ${inr(o.paidBy!.amount)} entry for ${o.rule.name}.',
                      ok: 'Mark unpaid');
                  if (ok && context.mounted) StoreScope.read(context).remove(Col.txns, o.paidBy!.id);
                },
              )
            : IconButton(
                tooltip: isIncome ? 'Mark received' : 'Mark paid',
                icon: Icon(Icons.radio_button_unchecked, color: overdue ? cs.error : null),
                onPressed: () => showTxnSheet(context,
                    type: isIncome ? TxnType.income : TxnType.expense,
                    amount: o.rule.amount,
                    categoryId: o.rule.categoryId,
                    accountId: o.rule.accountId,
                    date: o.date.isAfter(today()) ? today() : o.date,
                    note: o.rule.name,
                    recurringId: o.rule.id,
                    occurrence: o.month),
              ),
      ]),
      onTap: o.paid ? () => showTxnSheet(context, edit: o.paidBy) : null,
    );
  }
}
