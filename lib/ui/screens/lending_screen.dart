import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../data/store.dart';
import '../../logic/cards.dart';
import '../../logic/wealth.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../widgets/common.dart';
import '../widgets/summary_cards.dart';

class LendingScreen extends StatelessWidget {
  const LendingScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final cc = CardCalc(s);
    final list = s.lendings.map((l) => lendingStatus(s, l)).toList()
      ..sort((a, b) {
        if (a.settled != b.settled) return a.settled ? 1 : -1;
        return (a.l.dueDate ?? '9999').compareTo(b.l.dueDate ?? '9999');
      });
    final familyEmis = s.cardEmis.where((e) => e.forPerson != null).toList();
    final familyLoans = s.loans.where((l) => l.forPerson != null).toList();
    final total = list.fold<int>(0, (a, x) => a + x.outstanding) +
        familyEmis.fold<int>(0, (a, e) => a + familyCardEmiOwed(s, e, cc)) +
        familyLoans.fold<int>(0, (a, l) => a + loanStatus(s, l).familyOwes);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Money lent')),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: () => showLendSheet(context), icon: const Icon(Icons.add), label: const Text('Lend money')),
      body: ListView(padding: const EdgeInsets.only(bottom: 96), children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: SummaryCard(label: 'To get back', amount: total, color: incomeColor, icon: Icons.handshake_outlined),
        ),
        if (list.isEmpty && familyEmis.isEmpty && familyLoans.isEmpty) const EmptyNote('Nothing lent yet.'),
        for (final x in list)
          Card(
            margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            child: ListTile(
              title: Text(x.l.person, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text([
                'Gave ${inr(x.l.amount)} on ${fmtDate(parseDayKey(x.l.date))}',
                if (x.repaid > 0) 'returned ${inr(x.repaid)}',
                if (x.l.dueDate != null && !x.settled) 'due ${fmtDate(parseDayKey(x.l.dueDate!))}',
              ].join(' · ')),
              trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(x.settled ? 'Settled' : inr(x.outstanding),
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: x.settled
                            ? incomeColor
                            : (x.l.dueDate != null && parseDayKey(x.l.dueDate!).isBefore(today()) ? cs.error : null))),
                if (!x.settled && x.l.dueDate != null && parseDayKey(x.l.dueDate!).isBefore(today()))
                  Text('overdue', style: TextStyle(color: cs.error, fontSize: 11)),
              ]),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => LendingDetail(id: x.l.id))),
            ),
          ),
        if (familyEmis.isNotEmpty || familyLoans.isNotEmpty)
          SectionCard(
            title: 'Loans taken for family',
            child: Column(children: [
              for (final e in familyEmis)
                _FamilyRow(
                    title: '${e.forPerson} · ${e.name}',
                    sub: 'Card EMI ${inr(e.amount)}/month',
                    owed: familyCardEmiOwed(s, e, cc),
                    id: e.id,
                    person: e.forPerson!),
              for (final l in familyLoans)
                _FamilyRow(
                    title: '${l.forPerson} · ${l.name}',
                    sub: 'Loan EMI ${inr(l.emi)}/month',
                    owed: loanStatus(s, l).familyOwes,
                    id: l.id,
                    person: l.forPerson!),
            ]),
          ),
      ]),
    );
  }
}

class _FamilyRow extends StatelessWidget {
  final String title, sub, id, person;
  final int owed;
  const _FamilyRow({required this.title, required this.sub, required this.owed, required this.id, required this.person});
  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: Text('$sub · owes ${inr(owed)}'),
        trailing: TextButton(
          onPressed: () => showRepaySheet(context, person: person, loanId: id, suggested: owed),
          child: const Text('Repaid'),
        ),
      );
}

class LendingDetail extends StatelessWidget {
  final String id;
  const LendingDetail({super.key, required this.id});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final l = s.lendings.where((x) => x.id == id).firstOrNull;
    if (l == null) return const Scaffold(body: EmptyNote('Removed.'));
    final st = lendingStatus(s, l);
    return Scaffold(
      appBar: AppBar(title: Text(l.person), actions: [
        IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => showLendSheet(context, edit: l)),
      ]),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Row(children: [
          Expanded(child: SummaryCard(label: 'Given', amount: l.amount, color: spentColor, icon: Icons.north_east)),
          const SizedBox(width: 10),
          Expanded(child: SummaryCard(label: 'Returned', amount: st.repaid, color: incomeColor, icon: Icons.south_west)),
        ]),
        const SizedBox(height: 10),
        SummaryCard(label: 'Remaining', amount: st.outstanding, color: remainingColor, icon: Icons.hourglass_bottom),
        const SizedBox(height: 8),
        Text('Given on ${fmtDate(parseDayKey(l.date))} from ${s.account(l.accountId)?.name ?? 'no account'}'
            '${l.dueDate != null ? ' · promised by ${fmtDate(parseDayKey(l.dueDate!))}' : ''}'),
        if (l.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(l.note)),
        const SizedBox(height: 12),
        if (!st.settled)
          FilledButton.icon(
            onPressed: () => showRepaySheet(context, person: l.person, lendingId: l.id, suggested: st.outstanding),
            icon: const Icon(Icons.south_west),
            label: const Text('Record money returned'),
          ),
        const SizedBox(height: 12),
        Text('History', style: Theme.of(context).textTheme.titleMedium),
        if (st.repayments.isEmpty) const EmptyNote('Nothing returned yet.'),
        for (final t in st.repayments)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.south_west, color: incomeColor),
            title: Text(inr(t.amount)),
            subtitle: Text('${fmtDate(parseDayKey(t.date))} · into ${s.account(t.toAccountId)?.name ?? 'no account'}'),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (await confirm(context, 'Remove this repayment?', inr(t.amount), ok: 'Remove', danger: true) &&
                    context.mounted) {
                  s.remove(Col.txns, t.id);
                }
              },
            ),
          ),
      ]),
    );
  }
}

Future<void> showLendSheet(BuildContext context, {Lending? edit}) => showModalBottomSheet(
    context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => _LendSheet(edit: edit));

class _LendSheet extends StatefulWidget {
  final Lending? edit;
  const _LendSheet({this.edit});
  @override
  State<_LendSheet> createState() => _LendSheetState();
}

class _LendSheetState extends State<_LendSheet> {
  final _who = TextEditingController();
  final _amt = TextEditingController();
  final _note = TextEditingController();
  DateTime date = today();
  DateTime? due;
  String? acc;
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final s = StoreScope.read(context);
    final l = widget.edit;
    if (l != null) {
      _who.text = l.person;
      _amt.text = '${l.amount ~/ 100}';
      _note.text = l.note;
      date = parseDayKey(l.date);
      due = l.dueDate == null ? null : parseDayKey(l.dueDate!);
      acc = l.accountId;
    } else {
      final banks = s.accounts.where((a) => a.type == AccountType.bank && !a.archived && a.ownerId == s.me);
      acc = banks.isEmpty ? null : banks.first.id;
    }
  }

  @override
  void dispose() {
    for (final c in [_who, _amt, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final amt = parseAmount(_amt.text);
    final valid = _who.text.trim().isNotEmpty && amt != null && amt > 0;
    final names = {...s.lendings.map((l) => l.person)}.toList()..sort();
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.edit == null ? 'Lend money' : 'Edit', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(
            controller: _who,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'To whom', hintText: 'e.g. Sujin', border: OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
          ),
          if (names.isNotEmpty)
            Wrap(spacing: 6, children: [
              for (final n in names) ActionChip(label: Text(n), onPressed: () => setState(() => _who.text = n)),
            ]),
          const SizedBox(height: 12),
          TextField(
            controller: _amt,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            decoration: const InputDecoration(labelText: 'Amount', prefixText: '₹ ', border: OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Text('Taken from', style: Theme.of(context).textTheme.labelLarge),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final a in s.accounts.where((a) => !a.archived))
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(label: Text(a.name), selected: acc == a.id, onSelected: (_) => setState(() => acc = a.id)),
                ),
              ChoiceChip(label: const Text("Don't change balances"), selected: acc == null, onSelected: (_) => setState(() => acc = null)),
            ]),
          ),
          Row(children: [
            Expanded(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Given on'),
                subtitle: Text(fmtDate(date)),
                onTap: () async {
                  final d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2010), lastDate: DateTime(2040));
                  if (d != null) setState(() => date = d);
                },
              ),
            ),
            Expanded(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Return by'),
                subtitle: Text(due == null ? 'Not set' : fmtDate(due!)),
                trailing: due == null ? null : IconButton(icon: const Icon(Icons.clear), onPressed: () => setState(() => due = null)),
                onTap: () async {
                  final d = await showDatePicker(
                      context: context, initialDate: due ?? today().add(const Duration(days: 30)), firstDate: DateTime(2010), lastDate: DateTime(2040));
                  if (d != null) setState(() => due = d);
                },
              ),
            ),
          ]),
          TextField(
            controller: _note,
            decoration: const InputDecoration(labelText: 'Note (optional)', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          Row(children: [
            if (widget.edit != null)
              TextButton(
                onPressed: () async {
                  final ok = await confirm(context, 'Delete this record?', 'Its repayments are deleted too.', ok: 'Delete', danger: true);
                  if (!ok || !context.mounted) return;
                  final id = widget.edit!.id;
                  s.removeMany(Col.txns, s.txns.where((t) => t.lendingId == id).map((t) => t.id));
                  s.remove(Col.lendings, id);
                  Navigator.pop(context);
                  if (Navigator.canPop(context)) Navigator.pop(context);
                },
                child: const Text('Delete'),
              ),
            const Spacer(),
            FilledButton(
              onPressed: !valid
                  ? null
                  : () {
                      final l = widget.edit ?? Lending(newId(), 0, 0, '', false, person: '', amount: 0, date: '');
                      l
                        ..person = _who.text.trim()
                        ..amount = amt
                        ..date = dayKey(date)
                        ..dueDate = due == null ? null : dayKey(due!)
                        ..accountId = acc
                        ..note = _note.text.trim();
                      saveLending(s, l);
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

Future<void> showRepaySheet(BuildContext context,
    {required String person, String? lendingId, String? loanId, required int suggested}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _RepaySheet(person: person, lendingId: lendingId, loanId: loanId, suggested: suggested),
  );
}

class _RepaySheet extends StatefulWidget {
  final String person;
  final String? lendingId, loanId;
  final int suggested;
  const _RepaySheet({required this.person, this.lendingId, this.loanId, required this.suggested});
  @override
  State<_RepaySheet> createState() => _RepaySheetState();
}

class _RepaySheetState extends State<_RepaySheet> {
  final _amt = TextEditingController();
  DateTime date = today();
  String? acc;
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final s = StoreScope.read(context);
    if (widget.suggested > 0) _amt.text = '${widget.suggested ~/ 100}';
    final banks = s.accounts.where((a) => a.type == AccountType.bank && !a.archived && a.ownerId == s.me);
    acc = banks.isEmpty ? null : banks.first.id;
  }

  @override
  void dispose() {
    _amt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final amt = parseAmount(_amt.text);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${widget.person} returned money', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        TextField(
          controller: _amt,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
          decoration: InputDecoration(
              labelText: 'Amount received',
              prefixText: '₹ ',
              helperText: widget.suggested > 0 ? 'Outstanding ${inr(widget.suggested)}' : null,
              border: const OutlineInputBorder()),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        Text('Received into', style: Theme.of(context).textTheme.labelLarge),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final a in s.accounts.where((a) => !a.archived && a.type != AccountType.card))
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(label: Text(a.name), selected: acc == a.id, onSelected: (_) => setState(() => acc = a.id)),
              ),
          ]),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Date'),
          subtitle: Text(fmtDate(date)),
          onTap: () async {
            final d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2010), lastDate: today());
            if (d != null) setState(() => date = d);
          },
        ),
        FilledButton(
          onPressed: amt == null || amt <= 0
              ? null
              : () {
                  addRepayment(s,
                      lendingId: widget.lendingId ?? '',
                      loanId: widget.loanId,
                      amount: amt,
                      date: date,
                      intoAccountId: acc,
                      person: widget.person);
                  Navigator.pop(context);
                  toast(context, '${inr(amt)} received from ${widget.person}');
                },
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          child: const Text('Save'),
        ),
      ]),
    );
  }
}
