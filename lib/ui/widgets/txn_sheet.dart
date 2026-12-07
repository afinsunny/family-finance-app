import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../data/store.dart';
import '../../logic/calc.dart';
import '../../models/models.dart';
import '../icons.dart';
import '../scope.dart';
import 'category_picker.dart';
import 'common.dart';

/// Opens the quick-add / edit sheet.
Future<void> showTxnSheet(BuildContext context,
    {Txn? edit,
    TxnType type = TxnType.expense,
    String? categoryId,
    int? amount,
    DateTime? date,
    String? accountId,
    String? toAccountId,
    String? note,
    String? recurringId,
    String? occurrence}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => TxnSheet(
        edit: edit,
        type: type,
        categoryId: categoryId,
        amount: amount,
        date: date,
        accountId: accountId,
        toAccountId: toAccountId,
        note: note,
        recurringId: recurringId,
        occurrence: occurrence),
  );
}

class TxnSheet extends StatefulWidget {
  final Txn? edit;
  final TxnType type;
  final String? categoryId, accountId, toAccountId, note, recurringId, occurrence;
  final int? amount;
  final DateTime? date;
  const TxnSheet(
      {super.key,
      this.edit,
      this.type = TxnType.expense,
      this.categoryId,
      this.amount,
      this.date,
      this.accountId,
      this.toAccountId,
      this.note,
      this.recurringId,
      this.occurrence});
  @override
  State<TxnSheet> createState() => _TxnSheetState();
}

class _TxnSheetState extends State<TxnSheet> {
  late TxnType type;
  final _amt = TextEditingController();
  final _note = TextEditingController();
  String? cat, acc, toAcc, who;
  late DateTime date;
  bool _init = false;

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    type = e?.type ?? widget.type;
    final a = e?.amount ?? widget.amount;
    if (a != null && a > 0) _amt.text = (a % 100 == 0) ? '${a ~/ 100}' : (a / 100).toStringAsFixed(2);
    _note.text = e?.note ?? widget.note ?? '';
    cat = e?.categoryId ?? widget.categoryId;
    acc = e?.accountId ?? widget.accountId;
    toAcc = e?.toAccountId ?? widget.toAccountId;
    date = e != null ? parseDayKey(e.date) : dayOnly(widget.date ?? DateTime.now());
    who = e?.enteredBy;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final s = StoreScope.read(context);
    who ??= s.me;
    acc ??= _defaultAccount(s);
    if (type == TxnType.transfer && acc == toAcc) {
      final banks = s.accounts.where((a) => !a.archived && a.type == AccountType.bank && a.id != toAcc).toList()
        ..sort((a, b) => (a.ownerId == s.me ? 0 : 1).compareTo(b.ownerId == s.me ? 0 : 1));
      acc = banks.isEmpty ? null : banks.first.id;
    }
  }

  String? _defaultAccount(Store s) {
    final mine = s.txns.where((t) => t.enteredBy == s.me && t.type == type && t.accountId != null).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    for (final t in mine) {
      final a = s.account(t.accountId);
      if (a != null && !a.archived) return a.id;
    }
    final accs = s.accounts.where((a) => !a.archived).toList();
    final own = accs.where((a) => a.ownerId == s.me && a.type == AccountType.bank);
    if (own.isNotEmpty) return own.first.id;
    return accs.isEmpty ? null : accs.first.id;
  }

  @override
  void dispose() {
    _amt.dispose();
    _note.dispose();
    super.dispose();
  }

  int? get _paise => parseAmount(_amt.text);

  bool get _valid {
    final p = _paise;
    if (p == null || p <= 0) return false;
    if (type == TxnType.transfer) return acc != null && toAcc != null && acc != toAcc;
    return cat != null;
  }

  void _save() {
    if (!_valid) return;
    final s = StoreScope.read(context);
    final e = widget.edit;
    final t = e ??
        Txn(newId(), 0, 0, '', false,
            type: type, amount: 0, date: '', enteredBy: who ?? s.me,
            recurringId: widget.recurringId, occurrence: widget.occurrence);
    t
      ..type = type
      ..amount = _paise!
      ..date = dayKey(date)
      ..categoryId = type == TxnType.transfer ? null : cat
      ..accountId = acc
      ..toAccountId = type == TxnType.transfer ? toAcc : null
      ..enteredBy = who ?? s.me
      ..note = _note.text.trim();
    s.put(Col.txns, t);
    Navigator.pop(context);
    final planned = date.isAfter(today());
    toast(context, '${e == null ? 'Saved' : 'Updated'} ${inr(t.amount)}${planned ? ' (planned for ${fmtDate(date)})' : ''}');
  }

  Future<void> _delete() async {
    final e = widget.edit;
    if (e == null) return;
    final ok = await confirm(context, 'Delete this entry?', '${inr(e.amount)} on ${fmtDate(parseDayKey(e.date))}',
        ok: 'Delete', danger: true);
    if (!ok || !mounted) return;
    StoreScope.read(context).remove(Col.txns, e.id);
    Navigator.pop(context);
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(2015),
      lastDate: DateTime(today().year + 5, 12, 31),
    );
    if (d != null) setState(() => date = d);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final calc = Calc(s);
    final cs = Theme.of(context).colorScheme;
    final kind = type == TxnType.income ? CatKind.income : CatKind.expense;
    final recent = calc.recentCategories(kind, limit: 6);
    final selected = s.category(cat);
    final chipsCats = [
      ?selected,
      ...recent.where((c) => c.id != selected?.id),
    ].take(7).toList();
    if (chipsCats.length < 4) {
      // first run: suggest common top-level ones
      for (final c in s.categories.where((c) => c.kind == kind && !c.archived && c.isTop)) {
        if (chipsCats.length >= 6) break;
        if (!chipsCats.any((x) => x.id == c.id)) chipsCats.add(c);
      }
    }
    final accounts = s.accounts.where((a) => !a.archived || a.id == acc).toList();
    final t0 = today();
    final planned = date.isAfter(t0);

    Widget accountChips(String? value, ValueChanged<String> onSel) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final a in accounts)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(a.type == AccountType.card && a.last4.isNotEmpty ? '${a.name} ··${a.last4}' : a.name),
                  avatar: Icon(_accIcon(a.type), size: 16),
                  selected: value == a.id,
                  onSelected: (_) => onSel(a.id),
                ),
              ),
          ]),
        );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SegmentedButton<TxnType>(
            segments: const [
              ButtonSegment(value: TxnType.expense, label: Text('Expense'), icon: Icon(Icons.remove_circle_outline)),
              ButtonSegment(value: TxnType.income, label: Text('Income'), icon: Icon(Icons.add_circle_outline)),
              ButtonSegment(value: TxnType.transfer, label: Text('Transfer'), icon: Icon(Icons.swap_horiz)),
            ],
            selected: {type},
            onSelectionChanged: (v) => setState(() {
              type = v.first;
              final c = s.category(cat);
              if (c != null && c.kind != (type == TxnType.income ? CatKind.income : CatKind.expense)) cat = null;
            }),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amt,
            autofocus: widget.edit == null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
            decoration: const InputDecoration(prefixText: '₹ ', hintText: '0', border: OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _save(),
          ),
          if (_amt.text.isNotEmpty && _paise == null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Enter a valid amount', style: TextStyle(color: cs.error)),
            ),
          const SizedBox(height: 12),
          if (type != TxnType.transfer) ...[
            Text('Category', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 4, children: [
              for (final c in chipsCats)
                ChoiceChip(
                  avatar: Icon(iconFor(c.icon), size: 16, color: Color(c.color)),
                  label: Text(c.name),
                  selected: cat == c.id,
                  onSelected: (_) => setState(() => cat = c.id),
                ),
              ActionChip(
                avatar: const Icon(Icons.search, size: 16),
                label: const Text('Search / + New'),
                onPressed: () async {
                  final id = await pickCategory(context, kind: kind);
                  if (id != null) setState(() => cat = id);
                },
              ),
            ]),
            const SizedBox(height: 12),
            Text(type == TxnType.income ? 'Received into' : 'Paid from', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 6),
            accountChips(acc, (v) => setState(() => acc = v)),
          ] else ...[
            Text('From', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 6),
            accountChips(acc, (v) => setState(() => acc = v)),
            const SizedBox(height: 8),
            Text('To', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 6),
            accountChips(toAcc, (v) => setState(() => toAcc = v)),
            if (acc != null && acc == toAcc)
              Text('Choose two different accounts', style: TextStyle(color: cs.error)),
          ],
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            ChoiceChip(label: const Text('Today'), selected: sameDay(date, t0), onSelected: (_) => setState(() => date = t0)),
            ChoiceChip(
                label: const Text('Yesterday'),
                selected: sameDay(date, t0.subtract(const Duration(days: 1))),
                onSelected: (_) => setState(() => date = t0.subtract(const Duration(days: 1)))),
            ActionChip(avatar: const Icon(Icons.event, size: 16), label: Text(fmtDate(date)), onPressed: _pickDate),
            if (planned)
              Chip(
                label: const Text('Planned'),
                avatar: const Icon(Icons.schedule, size: 16),
                backgroundColor: cs.tertiaryContainer,
              ),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Note (optional)', border: OutlineInputBorder(), isDense: true),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Text('Entered by', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(width: 8),
            for (final p in s.people.where((p) => p.role == 'me' || p.role == 'spouse'))
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(label: Text(p.name), selected: who == p.id, onSelected: (_) => setState(() => who = p.id)),
              ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            if (widget.edit != null)
              IconButton.outlined(onPressed: _delete, icon: Icon(Icons.delete_outline, color: cs.error)),
            if (widget.edit != null) const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                onPressed: _valid ? _save : null,
                icon: const Icon(Icons.check),
                label: Text(widget.edit == null ? 'Save' : 'Update'),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

IconData _accIcon(AccountType t) => switch (t) {
      AccountType.bank => Icons.account_balance_outlined,
      AccountType.cash => Icons.payments_outlined,
      AccountType.card => Icons.credit_card,
      AccountType.wallet => Icons.account_balance_wallet_outlined,
    };
IconData accountIcon(AccountType t) => _accIcon(t);
