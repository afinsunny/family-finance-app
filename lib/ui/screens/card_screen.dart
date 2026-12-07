import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../data/store.dart';
import '../../logic/calc.dart';
import '../../logic/cards.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../widgets/common.dart';
import '../widgets/summary_cards.dart';
import '../widgets/txn_sheet.dart';
import '../widgets/txn_tile.dart';
import 'money.dart';

class CardScreen extends StatefulWidget {
  final String cardId;
  const CardScreen({super.key, required this.cardId});
  @override
  State<CardScreen> createState() => _CardScreenState();
}

class _CardScreenState extends State<CardScreen> {
  int back = 0; // cycles back from the current one

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final card = s.account(widget.cardId);
    if (card == null) return const Scaffold(body: EmptyNote('Card removed.'));
    final cc = CardCalc(s);
    final calc = Calc(s);
    final cs = Theme.of(context).colorScheme;
    final owed = -calc.balance(card);
    final bill = cc.billStatus(card);
    var cy = cc.currentCycle(card);
    for (var i = 0; i < back; i++) {
      cy = cc.cycleFor(card, cy.start.subtract(const Duration(days: 1)));
    }
    final st = cc.statement(card, cy);
    final emis = s.cardEmis.where((e) => e.cardId == card.id).toList()..sort((a, b) => a.name.compareTo(b.name));
    final cats = st.byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final lb = bill.statement;

    return Scaffold(
      appBar: AppBar(
        title: Text(card.last4.isNotEmpty ? '${card.name} ··${card.last4}' : card.name),
        actions: [IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => showAccountSheet(context, edit: card))],
      ),
      body: ListView(padding: const EdgeInsets.only(bottom: 40), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Row(children: [
            Expanded(child: SummaryCard(label: 'Owed now', amount: owed < 0 ? 0 : owed, color: spentColor, icon: Icons.credit_card)),
            const SizedBox(width: 10),
            Expanded(
              child: SummaryCard(
                  label: card.creditLimit == null ? 'Limit not set' : 'Available',
                  amount: card.creditLimit == null ? 0 : card.creditLimit! - (owed < 0 ? 0 : owed),
                  color: remainingColor,
                  icon: Icons.speed),
            ),
          ]),
        ),
        SectionCard(
          title: 'Last bill · ${fmtDayMonth(lb.cycle.start)} – ${fmtDayMonth(lb.cycle.end)}',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(
              '${inr(lb.spends)} from daily spending, ${inr(lb.emis)} from EMIs'
              '${lb.fees > 0 ? ', ${inr(lb.fees)} fees' : ''}.',
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 8),
            _kv('Statement total (incl. any earlier balance)', inr(bill.billed)),
            _kv('Paid since statement', inr(bill.paid)),
            _kv('Due date', fmtDate(lb.cycle.due)),
            const SizedBox(height: 4),
            Row(children: [
              Expanded(
                child: Text(
                  bill.isPaid ? 'Bill paid' : '${inr(bill.remaining)} to pay',
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: bill.isPaid ? incomeColor : (lb.cycle.due.isBefore(today()) ? cs.error : null)),
                ),
              ),
              FilledButton.icon(
                onPressed: () => showPayBillSheet(context, card, bill.remaining > 0 ? bill.remaining : (owed > 0 ? owed : 0)),
                icon: const Icon(Icons.payments_outlined),
                label: const Text('Pay bill'),
              ),
            ]),
          ]),
        ),
        SectionCard(
          title: 'EMIs on this card',
          trailing: TextButton.icon(
              onPressed: () => showCardEmiSheet(context, card), icon: const Icon(Icons.add), label: const Text('Add')),
          child: emis.isEmpty
              ? const EmptyNote('No EMIs. Add one and its monthly amount is added to each bill automatically.')
              : Column(children: [
                  for (final e in emis)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event_repeat),
                      title: Text(e.name),
                      subtitle: Text(
                          '${inr(e.amount)}/month · ${cc.emisRemaining(e)} of ${e.months} left · from ${fmtMonth(parseMonthKey(e.startMonth))}'
                          '${e.forPerson != null ? ' · for ${e.forPerson}' : ''}'),
                      trailing: const Icon(Icons.edit_outlined, size: 18),
                      onTap: () => showCardEmiSheet(context, card, edit: e),
                    ),
                ]),
        ),
        SectionCard(
          title: back == 0 ? 'This cycle (not billed yet)' : 'Cycle ${fmtDayMonth(cy.start)} – ${fmtDayMonth(cy.end)}',
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(onPressed: () => setState(() => back++), icon: const Icon(Icons.chevron_left)),
            IconButton(onPressed: back == 0 ? null : () => setState(() => back--), icon: const Icon(Icons.chevron_right)),
          ]),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${fmtDate(cy.start)} – ${fmtDate(cy.end)} · due ${fmtDate(cy.due)}', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            _kv('Daily spends', inr(st.spends)),
            _kv('EMIs', inr(st.emis)),
            if (st.fees > 0) _kv('Fees & charges', inr(st.fees)),
            const Divider(),
            _kv('Bill total', inr(st.total), bold: true),
            const SizedBox(height: 8),
            for (final e in cats)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  CategoryAvatar(s.category(e.key), size: 24),
                  const SizedBox(width: 8),
                  Expanded(child: Text(s.category(e.key)?.name ?? 'Uncategorised', overflow: TextOverflow.ellipsis)),
                  Text(inr(e.value)),
                ]),
              ),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              OutlinedButton.icon(
                onPressed: () => showTxnSheet(context, accountId: card.id),
                icon: const Icon(Icons.add),
                label: const Text('Spend'),
              ),
              OutlinedButton.icon(
                onPressed: () => showTxnSheet(context, accountId: card.id, categoryId: cardFeeCategory, note: 'Card fee'),
                icon: const Icon(Icons.receipt_outlined),
                label: const Text('Fee / charge'),
              ),
            ]),
          ]),
        ),
        ...groupedTxnList(context, st.entries),
      ]),
    );
  }

  Widget _kv(String k, String v, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(child: Text(k)),
          Text(v, style: TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.w500)),
        ]),
      );
}

Future<void> showCardEmiSheet(BuildContext context, Account card, {CardEmi? edit}) => showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _CardEmiSheet(card: card, edit: edit));

class _CardEmiSheet extends StatefulWidget {
  final Account card;
  final CardEmi? edit;
  const _CardEmiSheet({required this.card, this.edit});
  @override
  State<_CardEmiSheet> createState() => _CardEmiSheetState();
}

class _CardEmiSheetState extends State<_CardEmiSheet> {
  final _name = TextEditingController();
  final _amt = TextEditingController();
  final _months = TextEditingController();
  final _left = TextEditingController();
  final _for = TextEditingController();
  DateTime start = monthStart(DateTime.now());

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    if (e != null) {
      _name.text = e.name;
      _amt.text = e.amount % 100 == 0 ? '${e.amount ~/ 100}' : (e.amount / 100).toStringAsFixed(2);
      _months.text = '${e.months}';
      start = parseMonthKey(e.startMonth);
      _for.text = e.forPerson ?? '';
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _amt, _months, _left, _for]) {
      c.dispose();
    }
    super.dispose();
  }

  /// If "months remaining" is typed, the start month is worked out from it.
  void _applyLeft() {
    final n = int.tryParse(_months.text) ?? 0;
    final left = int.tryParse(_left.text);
    if (left == null || n <= 0 || left > n) return;
    final paid = n - left; // EMIs already billed before this month
    setState(() => start = addMonths(monthStart(today()), -paid + 1));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final amt = parseAmount(_amt.text);
    final n = int.tryParse(_months.text) ?? 0;
    final valid = _name.text.trim().isNotEmpty && amt != null && amt > 0 && n > 0 && n <= 600;
    final tmp = CardEmi('x', 0, 0, '', false,
        cardId: widget.card.id, name: '', amount: 0, startMonth: monthKey(start), months: n <= 0 ? 1 : n);
    final left = n <= 0 ? 0 : CardCalc(s).emisRemaining(tmp);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.edit == null ? 'Card EMI' : 'Edit card EMI', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Item', hintText: 'e.g. Phone, Fridge', border: OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _amt,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                decoration: const InputDecoration(labelText: 'EMI per month', prefixText: '₹ ', border: OutlineInputBorder()),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _months,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Number of months', border: OutlineInputBorder()),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Start month'),
                subtitle: Text(fmtMonth(start)),
                onTap: () async {
                  final d = await showDatePicker(
                      context: context, initialDate: start, firstDate: DateTime(2015), lastDate: DateTime(2040));
                  if (d != null) setState(() => start = monthStart(d));
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _left,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                    labelText: 'Months remaining', hintText: '$left', border: const OutlineInputBorder()),
                onChanged: (_) => _applyLeft(),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _for,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
                labelText: 'Taken for (optional)', hintText: 'Family member who repays you', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          Row(children: [
            if (widget.edit != null)
              TextButton(
                onPressed: () {
                  s.remove(Col.cardEmis, widget.edit!.id);
                  syncCardEmis(s);
                  Navigator.pop(context);
                },
                child: const Text('Delete EMI'),
              ),
            const Spacer(),
            FilledButton(
              onPressed: !valid
                  ? null
                  : () {
                      final e = widget.edit ??
                          CardEmi(newId(), 0, 0, '', false,
                              cardId: widget.card.id, name: '', amount: 0, startMonth: '', months: 1);
                      e
                        ..name = _name.text.trim()
                        ..amount = amt
                        ..months = n
                        ..startMonth = monthKey(start)
                        ..forPerson = _for.text.trim().isEmpty ? null : _for.text.trim();
                      s.put(Col.cardEmis, e);
                      syncCardEmis(s);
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
