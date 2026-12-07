import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../data/store.dart';
import '../../logic/wealth.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../widgets/category_picker.dart';
import '../widgets/common.dart';
import '../widgets/summary_cards.dart';

/// 12-month outlook: expected income minus recurring payments, EMIs,
/// budgets and planned events, starting from today's bank + cash balance.
class CashFlowView extends StatelessWidget {
  const CashFlowView({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final months = cashFlow(s);
    final cs = Theme.of(context).colorScheme;
    final firstNeg = months.where((m) => m.closing < 0).firstOrNull;
    return Column(children: [
      if (firstNeg != null)
        Card(
          color: cs.errorContainer,
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
          child: ListTile(
            leading: Icon(Icons.warning_amber, color: cs.onErrorContainer),
            title: Text('Money may run short in ${fmtMonthFull(firstNeg.month)}',
                style: TextStyle(color: cs.onErrorContainer, fontWeight: FontWeight.w600)),
            subtitle: Text('Expected balance ${inr(firstNeg.closing)}', style: TextStyle(color: cs.onErrorContainer)),
          ),
        ),
      for (final m in months)
        Card(
          margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          child: ExpansionTile(
            shape: const Border(),
            title: Text(fmtMonthFull(m.month), style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('In ${inr(m.income)} · Out ${inr(m.outflow)}'),
            trailing: FittedBox(
              child: Text(inr(m.closing),
                  style: TextStyle(
                      fontWeight: FontWeight.w700, color: m.closing < 0 ? cs.error : remainingColor)),
            ),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            children: [
              _row('Start of month', m.opening),
              _row('Income', m.income),
              _row('Recurring payments', -m.recurring),
              _row('Loan & card EMIs', -m.emis),
              _row('Budgets (day-to-day)', -m.budgets),
              _row('Planned events', -m.events),
              const Divider(),
              _row('End of month', m.closing, bold: true),
            ],
          ),
        ),
      Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          'Starts from today\'s bank + cash balance minus card dues. Payments marked as paid from savings '
          '(like ULIP from Amma Chitti) are left out.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ]);
  }

  Widget _row(String l, int v, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(child: Text(l, style: TextStyle(fontWeight: bold ? FontWeight.w700 : null))),
          Text(inr(v), style: TextStyle(fontWeight: bold ? FontWeight.w700 : null)),
        ]),
      );
}

/// One-off planned expenses or income (gifts, school fees, a bonus…).
class EventsView extends StatelessWidget {
  const EventsView({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final cur = monthKey(DateTime.now());
    final list = s.events..sort((a, b) => a.month.compareTo(b.month));
    final upcoming = list.where((e) => e.month.compareTo(cur) >= 0).toList();
    final past = list.where((e) => e.month.compareTo(cur) < 0).toList();
    Widget tile(PlannedEvent e) => ListTile(
          leading: CategoryAvatar(e.categoryId == null ? null : s.category(e.categoryId!)),
          title: Text(e.name),
          subtitle: Text([
            fmtMonthFull(parseMonthKey(e.month)),
            if (e.paidFromAssetId != null) 'from ${s.assets.where((a) => a.id == e.paidFromAssetId).firstOrNull?.name ?? 'savings'}',
          ].join(' · ')),
          trailing: Text((e.direction == CatKind.income ? '+' : '') + inr(e.amount),
              style: TextStyle(
                  fontWeight: FontWeight.w600, color: e.direction == CatKind.income ? incomeColor : null)),
          onTap: () => showEventSheet(context, edit: e),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: FilledButton.tonalIcon(
            onPressed: () => showEventSheet(context), icon: const Icon(Icons.add), label: const Text('Plan an event')),
      ),
      if (upcoming.isEmpty) const EmptyNote('No upcoming events. Add one-off costs like gifts or fees.'),
      ...upcoming.map(tile),
      if (past.isNotEmpty)
        ExpansionTile(title: Text('Past (${past.length})'), children: past.reversed.map(tile).toList()),
    ]);
  }
}

Future<void> showEventSheet(BuildContext context, {PlannedEvent? edit}) => showModalBottomSheet(
    context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => _EventSheet(edit: edit));

class _EventSheet extends StatefulWidget {
  final PlannedEvent? edit;
  const _EventSheet({this.edit});
  @override
  State<_EventSheet> createState() => _EventSheetState();
}

class _EventSheetState extends State<_EventSheet> {
  late final _name = TextEditingController(text: widget.edit?.name ?? '');
  late final _amt = TextEditingController(text: widget.edit == null ? '' : '${widget.edit!.amount ~/ 100}');
  late DateTime month = widget.edit == null ? addMonths(monthStart(DateTime.now()), 1) : parseMonthKey(widget.edit!.month);
  late CatKind dir = widget.edit?.direction ?? CatKind.expense;
  late String? cat = widget.edit?.categoryId;
  late String? fromAsset = widget.edit?.paidFromAssetId;

  @override
  void dispose() {
    _name.dispose();
    _amt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final amt = parseAmount(_amt.text);
    final valid = _name.text.trim().isNotEmpty && amt != null && amt > 0;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.edit == null ? 'Plan an event' : 'Edit event', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          SegmentedButton<CatKind>(
            segments: const [
              ButtonSegment(value: CatKind.expense, label: Text('Expense')),
              ButtonSegment(value: CatKind.income, label: Text('Income')),
            ],
            selected: {dir},
            onSelectionChanged: (v) => setState(() => dir = v.first),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'What', hintText: 'e.g. School fees', border: OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amt,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            decoration: const InputDecoration(labelText: 'Amount', prefixText: '₹ ', border: OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 4),
          Row(children: [
            IconButton(onPressed: () => setState(() => month = addMonths(month, -1)), icon: const Icon(Icons.chevron_left)),
            Expanded(child: Center(child: Text(fmtMonthFull(month)))),
            IconButton(onPressed: () => setState(() => month = addMonths(month, 1)), icon: const Icon(Icons.chevron_right)),
          ]),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CategoryAvatar(cat == null ? null : s.category(cat!)),
            title: Text(cat == null ? 'Category (optional)' : s.category(cat!)?.name ?? ''),
            onTap: () async {
              final c = await pickCategory(context, kind: dir);
              if (c != null) setState(() => cat = c);
            },
          ),
          if (dir == CatKind.expense && s.assets.isNotEmpty)
            DropdownButtonFormField<String?>(
              initialValue: fromAsset,
              decoration: const InputDecoration(labelText: 'Paid from', border: OutlineInputBorder()),
              items: [
                const DropdownMenuItem(value: null, child: Text('Monthly money')),
                for (final a in s.assets) DropdownMenuItem(value: a.id, child: Text('Savings: ${a.name}')),
              ],
              onChanged: (v) => setState(() => fromAsset = v),
            ),
          const SizedBox(height: 16),
          Row(children: [
            if (widget.edit != null)
              TextButton.icon(
                icon: const Icon(Icons.delete_outline),
                label: const Text('Delete'),
                onPressed: () {
                  s.remove(Col.events, widget.edit!.id);
                  Navigator.pop(context);
                },
              ),
            const Spacer(),
            FilledButton(
              onPressed: !valid
                  ? null
                  : () {
                      final e = widget.edit ?? PlannedEvent(newId(), 0, 0, '', false, name: '', month: '', amount: 0);
                      e
                        ..name = _name.text.trim()
                        ..amount = amt
                        ..month = monthKey(month)
                        ..direction = dir
                        ..categoryId = cat
                        ..paidFromAssetId = dir == CatKind.expense ? fromAsset : null;
                      s.put(Col.events, e);
                      Navigator.pop(context);
                    },
              child: const Text('Save'),
            ),
          ]),
        ]),
      ),
    );
  }
}
