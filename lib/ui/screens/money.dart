import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../data/store.dart';
import '../../logic/calc.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../widgets/common.dart';
import '../widgets/txn_sheet.dart';

class MoneyScreen extends StatelessWidget {
  const MoneyScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final calc = Calc(s);
    final accs = s.accounts.toList()..sort((a, b) => a.type.index.compareTo(b.type.index));
    final total = accs.where((a) => !a.archived).fold<int>(0, (x, a) => x + calc.balance(a));
    return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
      SectionCard(child: Stat('Total across accounts', total)),
      SectionCard(
        title: 'Accounts',
        trailing: TextButton.icon(
            onPressed: () => showAccountSheet(context), icon: const Icon(Icons.add), label: const Text('Add')),
        child: Column(children: [
          for (final a in accs)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(accountIcon(a.type)),
              title: Text(a.name, style: TextStyle(color: a.archived ? Theme.of(context).disabledColor : null)),
              subtitle: Text('${s.person(a.ownerId)?.name ?? 'Shared'} · opening ${inr(a.openingBalance)} on ${fmtDate(parseDayKey(a.openingDate))}'),
              trailing: Text(inr(calc.balance(a)), style: const TextStyle(fontWeight: FontWeight.w600)),
              onTap: () => showAccountSheet(context, edit: a),
            ),
          const SizedBox(height: 4),
          Text(
              'Balance = opening balance + all income, expenses and transfers from the opening date. Credit cards show what you owe as a negative number.',
              style: Theme.of(context).textTheme.bodySmall),
        ]),
      ),
      const SectionCard(
        title: 'Coming in Phase 2',
        child: Text('Credit-card bills, money lent (with repayments), loans with amortisation, and low-balance alerts.'),
      ),
    ]);
  }
}

Future<void> showAccountSheet(BuildContext context, {Account? edit}) => showModalBottomSheet(
    context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => _AccountSheet(edit: edit));

class _AccountSheet extends StatefulWidget {
  final Account? edit;
  const _AccountSheet({this.edit});
  @override
  State<_AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends State<_AccountSheet> {
  final _name = TextEditingController();
  final _bal = TextEditingController();
  AccountType type = AccountType.bank;
  String? owner;
  DateTime date = today();
  bool owed = false, archived = false;

  @override
  void initState() {
    super.initState();
    final a = widget.edit;
    if (a != null) {
      _name.text = a.name;
      type = a.type;
      owner = a.ownerId;
      date = parseDayKey(a.openingDate);
      owed = a.openingBalance < 0;
      _bal.text = '${a.openingBalance.abs() ~/ 100}';
      archived = a.archived;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _bal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final bal = _bal.text.trim().isEmpty ? 0 : parseAmount(_bal.text);
    final valid = _name.text.trim().isNotEmpty && bal != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.edit == null ? 'New account' : 'Edit account', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Name', border: OutlineInputBorder()),
              onChanged: (_) => setState(() {})),
          const SizedBox(height: 12),
          SegmentedButton<AccountType>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: AccountType.bank, label: Text('Bank')),
              ButtonSegment(value: AccountType.card, label: Text('Card')),
              ButtonSegment(value: AccountType.cash, label: Text('Cash')),
              ButtonSegment(value: AccountType.wallet, label: Text('Wallet')),
            ],
            selected: {type},
            onSelectionChanged: (v) => setState(() => type = v.first),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            initialValue: owner,
            decoration: const InputDecoration(labelText: 'Whose account'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Shared')),
              for (final p in s.people.where((p) => p.role == 'me' || p.role == 'spouse'))
                DropdownMenuItem(value: p.id, child: Text(p.name)),
            ],
            onChanged: (v) => setState(() => owner = v),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _bal,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            decoration: InputDecoration(
                labelText: type == AccountType.card ? 'Amount owed on the card' : 'Balance',
                prefixText: '₹ ',
                border: const OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
          ),
          if (type != AccountType.card)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Overdrawn (negative)'),
              value: owed,
              onChanged: (v) => setState(() => owed = v ?? false),
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Balance as on'),
            subtitle: Text(fmtDate(date)),
            trailing: const Icon(Icons.edit_calendar),
            onTap: () async {
              final d = await showDatePicker(
                  context: context, initialDate: date, firstDate: DateTime(2015), lastDate: today());
              if (d != null) setState(() => date = d);
            },
          ),
          if (widget.edit != null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Archived (hide from pickers)'),
              value: archived,
              onChanged: (v) => setState(() => archived = v),
            ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: !valid
                ? null
                : () {
                    final a = widget.edit ??
                        Account(newId(), 0, 0, '', false, name: '', type: type, openingDate: dayKey(date));
                    final neg = type == AccountType.card ? true : owed;
                    a
                      ..name = _name.text.trim()
                      ..type = type
                      ..ownerId = owner
                      ..openingBalance = neg ? -bal : bal
                      ..openingDate = dayKey(date)
                      ..archived = archived;
                    s.put(Col.accounts, a);
                    Navigator.pop(context);
                  },
            child: const Text('Save'),
          ),
        ]),
      ),
    );
  }
}
