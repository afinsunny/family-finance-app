import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../data/store.dart';
import '../../logic/wealth.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../widgets/common.dart';
import '../widgets/summary_cards.dart';
import 'lending_screen.dart';

const _kinds = {
  'home': ('Home loan', Icons.home_outlined, 'c_home_emi'),
  'car': ('Car loan', Icons.directions_car_outlined, 'c_veh_emi'),
  'personal': ('Personal loan', Icons.person_outline, 'c_loans'),
  'card': ('Credit-card loan', Icons.credit_card, 'c_loan_card'),
  'gold': ('Gold loan', Icons.diamond_outlined, 'c_loans'),
  'other': ('Other loan', Icons.description_outlined, 'c_loans'),
};

String _payoff(LoanStatus st) {
  if (st.neverEnds) return 'EMI does not cover the interest';
  final p = st.payoffMonth;
  if (p == null) return 'Paid off';
  final y = st.emisLeft ~/ 12, m = st.emisLeft % 12;
  return 'Paid off ${fmtMonth(parseMonthKey(p))} (${y > 0 ? '$y yr ' : ''}${m > 0 ? '$m mo' : ''})';
}

class LoansScreen extends StatelessWidget {
  const LoansScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final list = s.loans.map((l) => loanStatus(s, l)).toList()..sort((a, b) => b.outstanding.compareTo(a.outstanding));
    final total = list.fold<int>(0, (a, x) => a + x.outstanding);
    final emi = list.where((x) => x.outstanding > 0).fold<int>(0, (a, x) => a + x.loan.emi);
    return Scaffold(
      appBar: AppBar(title: const Text('Loans')),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: () => showLoanSheet(context), icon: const Icon(Icons.add), label: const Text('Add loan')),
      body: ListView(padding: const EdgeInsets.only(bottom: 96), children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(child: SummaryCard(label: 'Outstanding', amount: total, color: spentColor, icon: Icons.account_balance)),
            const SizedBox(width: 10),
            Expanded(child: SummaryCard(label: 'EMIs a month', amount: emi, color: remainingColor, icon: Icons.event_repeat)),
          ]),
        ),
        if (list.isEmpty) const EmptyNote('No loans yet. Add your home loan, car loan or any loan you pay.'),
        for (final st in list)
          Card(
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            child: ListTile(
              leading: Icon(_kinds[st.loan.kind]?.$2 ?? Icons.description_outlined),
              title: Text(st.loan.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('EMI ${inr(st.loan.emi)} · ${_payoff(st)}'
                  '${st.loan.forPerson != null ? ' · for ${st.loan.forPerson}' : ''}'),
              trailing: Text(inr(st.outstanding), style: const TextStyle(fontWeight: FontWeight.w700)),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => LoanDetail(id: st.loan.id))),
            ),
          ),
      ]),
    );
  }
}

class LoanDetail extends StatefulWidget {
  final String id;
  const LoanDetail({super.key, required this.id});
  @override
  State<LoanDetail> createState() => _LoanDetailState();
}

class _LoanDetailState extends State<LoanDetail> {
  final _sim = TextEditingController();
  @override
  void dispose() {
    _sim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final l = s.loans.where((x) => x.id == widget.id).firstOrNull;
    if (l == null) return const Scaffold(body: EmptyNote('Removed.'));
    final st = loanStatus(s, l);
    final simEmi = parseAmount(_sim.text);
    List<AmortRow>? sim;
    if (simEmi != null && simEmi > 0 && st.outstanding > 0) {
      sim = amortise(st.outstanding, l.rate, simEmi, st.schedule.isEmpty ? today() : parseMonthKey(st.schedule.first.month));
    }
    final simInterest = sim?.fold<int>(0, (a, r) => a + r.interest);
    return Scaffold(
      appBar: AppBar(title: Text(l.name), actions: [
        IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => showLoanSheet(context, edit: l)),
      ]),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Row(children: [
          Expanded(child: SummaryCard(label: 'Outstanding', amount: st.outstanding, color: spentColor, icon: Icons.account_balance)),
          const SizedBox(width: 10),
          Expanded(child: SummaryCard(label: 'Interest left', amount: st.interestLeft, color: remainingColor, icon: Icons.percent)),
        ]),
        const SizedBox(height: 10),
        Text('${l.lender.isNotEmpty ? '${l.lender} · ' : ''}${l.rate}% a year · EMI ${inr(l.emi)} on day ${l.emiDay}'),
        Text('${st.emisLeft} EMIs left · ${_payoff(st)}', style: const TextStyle(fontWeight: FontWeight.w600)),
        if (l.principal > 0) Text('Original amount ${inr(l.principal)}, ${l.tenureMonths} months from ${fmtMonth(parseMonthKey(l.startMonth))}'),
        const Text('Mark each month\'s EMI paid in Plan → Recurring; the balance updates from those payments.',
            style: TextStyle(fontSize: 12)),
        if (l.forPerson != null) ...[
          const SizedBox(height: 12),
          SectionCard(
            title: 'Taken for ${l.forPerson}',
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('EMIs you paid ${inr(st.familyPaidByMe)} · they repaid ${inr(st.familyRepaid)}'),
              Text('They owe ${inr(st.familyOwes)}', style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              FilledButton.tonal(
                onPressed: () => showRepaySheet(context, person: l.forPerson!, loanId: l.id, suggested: st.familyOwes),
                child: const Text('Record repayment'),
              ),
            ]),
          ),
        ],
        const SizedBox(height: 12),
        SectionCard(
          title: 'What if I pay more each month?',
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(
              controller: _sim,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(labelText: 'New EMI', prefixText: '₹ ', hintText: '${l.emi ~/ 100}', border: const OutlineInputBorder()),
              onChanged: (_) => setState(() {}),
            ),
            if (sim != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(sim.isEmpty
                    ? 'That EMI does not cover the interest.'
                    : 'Paid off ${fmtMonth(parseMonthKey(sim.last.month))} (${sim.length} EMIs), interest ${inr(simInterest!)}'
                        ' — saves ${inr(st.interestLeft - simInterest)} and ${st.emisLeft - sim.length} months.'),
              ),
          ]),
        ),
        SectionCard(
          title: 'Repayment schedule',
          child: st.schedule.isEmpty
              ? const EmptyNote('Nothing left to pay.')
              : Column(children: [
                  const Row(children: [
                    Expanded(flex: 3, child: Text('Month', style: TextStyle(fontWeight: FontWeight.w600))),
                    Expanded(flex: 3, child: Text('Interest', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w600))),
                    Expanded(flex: 3, child: Text('Principal', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w600))),
                    Expanded(flex: 4, child: Text('Balance', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w600))),
                  ]),
                  const Divider(),
                  for (final r in st.schedule.take(36))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(children: [
                        Expanded(flex: 3, child: Text(fmtMonth(parseMonthKey(r.month)), style: const TextStyle(fontSize: 12))),
                        Expanded(flex: 3, child: Text(inr(r.interest), textAlign: TextAlign.right, style: const TextStyle(fontSize: 12))),
                        Expanded(flex: 3, child: Text(inr(r.principal), textAlign: TextAlign.right, style: const TextStyle(fontSize: 12))),
                        Expanded(flex: 4, child: FittedBox(alignment: Alignment.centerRight, fit: BoxFit.scaleDown, child: Text(inr(r.balance), style: const TextStyle(fontSize: 12)))),
                      ]),
                    ),
                  if (st.schedule.length > 36) Text('… ${st.schedule.length - 36} more months', style: const TextStyle(fontSize: 12)),
                ]),
        ),
      ]),
    );
  }
}

Future<void> showLoanSheet(BuildContext context, {Loan? edit}) => showModalBottomSheet(
    context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => _LoanSheet(edit: edit));

class _LoanSheet extends StatefulWidget {
  final Loan? edit;
  const _LoanSheet({this.edit});
  @override
  State<_LoanSheet> createState() => _LoanSheetState();
}

class _LoanSheetState extends State<_LoanSheet> {
  final c = {for (final k in ['name', 'lender', 'principal', 'rate', 'emi', 'tenure', 'outstanding', 'for']) k: TextEditingController()};
  String kind = 'home';
  int day = 10;
  DateTime start = monthStart(DateTime.now());
  String? recurringId;
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final l = widget.edit;
    if (l != null) {
      c['name']!.text = l.name;
      c['lender']!.text = l.lender;
      if (l.principal > 0) c['principal']!.text = '${l.principal ~/ 100}';
      if (l.rate > 0) c['rate']!.text = '${l.rate}';
      c['emi']!.text = '${l.emi ~/ 100}';
      if (l.tenureMonths > 0) c['tenure']!.text = '${l.tenureMonths}';
      c['outstanding']!.text = '${loanStatus(StoreScope.read(context), l).outstanding ~/ 100}';
      c['for']!.text = l.forPerson ?? '';
      kind = l.kind;
      day = l.emiDay;
      start = parseMonthKey(l.startMonth);
      recurringId = l.recurringId;
    }
  }

  @override
  void dispose() {
    for (final x in c.values) {
      x.dispose();
    }
    super.dispose();
  }

  Widget _f(String k, String label, {bool money = false, bool number = false, String? hint}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c[k],
          keyboardType: (money || number) ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(labelText: label, hintText: hint, prefixText: money ? '₹ ' : null, border: const OutlineInputBorder()),
          onChanged: (_) => setState(() {}),
        ),
      );

  void _save() {
    final s = StoreScope.read(context);
    final emi = parseAmount(c['emi']!.text) ?? 0;
    final out = parseAmount(c['outstanding']!.text) ?? 0;
    final l = widget.edit ?? Loan(newId(), 0, 0, '', false, name: '', startMonth: monthKey(start), outstandingAsOf: '');
    final cm = monthKey(today());
    l
      ..name = c['name']!.text.trim()
      ..lender = c['lender']!.text.trim()
      ..kind = kind
      ..principal = parseAmount(c['principal']!.text) ?? 0
      ..rate = double.tryParse(c['rate']!.text.trim()) ?? 0
      ..emi = emi
      ..tenureMonths = int.tryParse(c['tenure']!.text.trim()) ?? 0
      ..startMonth = monthKey(start)
      ..emiDay = day
      ..forPerson = c['for']!.text.trim().isEmpty ? null : c['for']!.text.trim();
    // "Outstanding now" is the balance before this month's EMI unless it is already paid.
    final rec = s.recurringById(recurringId);
    final paidThisMonth = rec != null && s.txns.any((t) => t.recurringId == rec.id && t.occurrence == cm);
    l
      ..outstanding = out
      ..outstandingAsOf = paidThisMonth ? cm : monthKey(addMonths(monthStart(today()), -1));
    final batch = <(String, Rec)>[];
    Recurring r;
    if (rec != null) {
      r = rec
        ..amount = emi
        ..day = day;
    } else {
      final banks = s.accounts.where((a) => a.type == AccountType.bank && !a.archived && a.ownerId == s.me);
      r = Recurring(newId(), 0, 0, '', false,
          name: '${l.name} EMI',
          amount: emi,
          categoryId: _kinds[kind]!.$3,
          accountId: banks.isEmpty ? null : banks.first.id,
          startMonth: cm,
          day: day);
    }
    l.recurringId = r.id;
    batch.add((Col.recurring, r));
    batch.add((Col.loans, l));
    s.putAll(batch);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final valid = c['name']!.text.trim().isNotEmpty &&
        (parseAmount(c['emi']!.text) ?? 0) > 0 &&
        parseAmount(c['outstanding']!.text) != null;
    final recs = s.recurring.where((r) => r.direction == CatKind.expense && r.everyMonths == 1).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.edit == null ? 'Add loan' : 'Edit loan', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final e in _kinds.entries)
              ChoiceChip(
                  avatar: Icon(e.value.$2, size: 16),
                  label: Text(e.value.$1),
                  selected: kind == e.key,
                  onSelected: (_) => setState(() => kind = e.key)),
          ]),
          const SizedBox(height: 12),
          _f('name', 'Name', hint: 'e.g. SBI Home loan'),
          _f('lender', 'Lender (optional)'),
          Row(children: [
            Expanded(child: _f('outstanding', 'Outstanding now', money: true)),
            const SizedBox(width: 10),
            Expanded(child: _f('emi', 'EMI', money: true)),
          ]),
          Row(children: [
            Expanded(child: _f('rate', 'Interest % a year', number: true)),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: DropdownButtonFormField<int>(
                  initialValue: day,
                  decoration: const InputDecoration(labelText: 'EMI date'),
                  items: [for (var d = 1; d <= 28; d++) DropdownMenuItem(value: d, child: Text('$d'))],
                  onChanged: (v) => setState(() => day = v ?? 10),
                ),
              ),
            ),
          ]),
          Row(children: [
            Expanded(child: _f('principal', 'Original amount', money: true)),
            const SizedBox(width: 10),
            Expanded(child: _f('tenure', 'Tenure (months)', number: true)),
          ]),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Start month'),
            subtitle: Text(fmtMonth(start)),
            onTap: () async {
              final d = await showDatePicker(context: context, initialDate: start, firstDate: DateTime(2000), lastDate: DateTime(2050));
              if (d != null) setState(() => start = monthStart(d));
            },
          ),
          DropdownButtonFormField<String?>(
            initialValue: recs.any((r) => r.id == recurringId) ? recurringId : null,
            decoration: const InputDecoration(labelText: 'EMI is paid by recurring payment'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Create a new one')),
              for (final r in recs) DropdownMenuItem(value: r.id, child: Text(r.name)),
            ],
            onChanged: (v) => setState(() => recurringId = v),
          ),
          const SizedBox(height: 10),
          _f('for', 'Taken for (optional)', hint: 'Family member who repays you'),
          Row(children: [
            if (widget.edit != null)
              TextButton(
                onPressed: () async {
                  final ok = await confirm(context, 'Delete ${widget.edit!.name}?',
                      'Its recurring EMI payment stays; delete it in Plan if you no longer need it.',
                      ok: 'Delete', danger: true);
                  if (!ok || !context.mounted) return;
                  s.remove(Col.loans, widget.edit!.id);
                  Navigator.pop(context);
                  if (Navigator.canPop(context)) Navigator.pop(context);
                },
                child: const Text('Delete'),
              ),
            const Spacer(),
            FilledButton(onPressed: valid ? _save : null, child: const Text('Save')),
          ]),
        ]),
      ),
    );
  }
}
