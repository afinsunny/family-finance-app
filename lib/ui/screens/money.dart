import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../data/store.dart';
import '../../logic/calc.dart';
import '../../logic/cards.dart';
import '../../logic/wealth.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../widgets/common.dart';
import '../widgets/summary_cards.dart';
import '../widgets/txn_sheet.dart';
import '../widgets/txn_tile.dart';
import 'card_screen.dart';
import 'lending_screen.dart';
import 'loans_screen.dart';
import 'wealth_screen.dart';

const _accColors = {
  AccountType.bank: Color(0xFF3B82F6),
  AccountType.card: Color(0xFF8B5CF6),
  AccountType.cash: Color(0xFF10B981),
  AccountType.wallet: Color(0xFFF59E0B),
};
Color accountColor(AccountType t) => _accColors[t]!;

class MoneyScreen extends StatelessWidget {
  const MoneyScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final calc = Calc(s);
    final cards = CardCalc(s);
    final nw = netWorth(s);
    final active = s.accounts.where((a) => !a.archived).toList();
    Widget group(String title, List<Account> list) {
      if (list.isEmpty) return const SizedBox.shrink();
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 2),
            child: Text(title, style: Theme.of(context).textTheme.labelLarge)),
        for (final a in list)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: CircleAvatar(
              backgroundColor: accountColor(a.type).withValues(alpha: .15),
              child: Icon(accountIcon(a.type), color: accountColor(a.type)),
            ),
            title: Text(a.type == AccountType.card && a.last4.isNotEmpty ? '${a.name} ··${a.last4}' : a.name,
                maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(_subtitle(s, cards, a), maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: Text(
              a.type == AccountType.card ? inr(-calc.balance(a)) : inr(calc.balance(a)),
              style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: a.type != AccountType.card && calc.balance(a) < 0 ? Theme.of(context).colorScheme.error : null),
            ),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => a.type == AccountType.card ? CardScreen(cardId: a.id) : AccountScreen(accountId: a.id))),
          ),
      ]);
    }

    return ListView(padding: const EdgeInsets.only(bottom: 110), children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: Row(children: [
          Expanded(child: SummaryCard(label: 'Bank & cash', amount: nw.cash, color: remainingColor, icon: Icons.account_balance)),
          const SizedBox(width: 10),
          Expanded(child: SummaryCard(label: 'Card dues', amount: nw.cardDues, color: spentColor, icon: Icons.credit_card)),
        ]),
      ),
      SectionCard(
        title: 'Accounts',
        trailing: TextButton.icon(
            onPressed: () => showAccountSheet(context), icon: const Icon(Icons.add), label: const Text('Add')),
        child: Column(children: [
          group('Bank accounts', active.where((a) => a.type == AccountType.bank).toList()),
          group('Credit cards (amount owed)', active.where((a) => a.type == AccountType.card).toList()),
          group('Cash & wallets', active.where((a) => a.type == AccountType.cash || a.type == AccountType.wallet).toList()),
        ]),
      ),
      SectionCard(
        child: Column(children: [
          _Link(Icons.handshake_outlined, 'Money lent', '${inr(s.lendings.fold(0, (a, l) => a + lendingStatus(s, l).outstanding))} to get back',
              () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LendingScreen()))),
          _Link(Icons.real_estate_agent_outlined, 'Loans', '${inr(nw.loans)} outstanding',
              () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LoansScreen()))),
          _Link(Icons.trending_up, 'Assets & investments', 'Net worth ${inr(nw.total)} · 20-year projection',
              () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WealthScreen()))),
        ]),
      ),
    ]);
  }

  String _subtitle(Store s, CardCalc cards, Account a) {
    final owner = a.ownerId == null ? 'Joint' : s.personName(a.ownerId);
    if (a.type != AccountType.card) return owner;
    final st = cards.billStatus(a);
    if (st.remaining > 0) return '$owner · bill ${inr(st.remaining)} due ${fmtDayMonth(st.statement.cycle.due)}';
    return '$owner · no bill due';
  }
}

class _Link extends StatelessWidget {
  final IconData icon;
  final String title, sub;
  final VoidCallback onTap;
  const _Link(this.icon, this.title, this.sub, this.onTap);
  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      );
}

/// Bank / cash account: balance and its entries.
class AccountScreen extends StatelessWidget {
  final String accountId;
  const AccountScreen({super.key, required this.accountId});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final a = s.account(accountId);
    if (a == null) return const Scaffold(body: EmptyNote('Account removed.'));
    final calc = Calc(s);
    final list = s.txns.where((t) => t.accountId == a.id || t.toAccountId == a.id).toList()
      ..sort((x, y) => y.date.compareTo(x.date));
    return Scaffold(
      appBar: AppBar(title: Text(a.name), actions: [
        IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => showAccountSheet(context, edit: a)),
      ]),
      body: ListView(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: SummaryCard(
              label: 'Balance today', amount: calc.balance(a), color: accountColor(a.type), icon: accountIcon(a.type)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text('Opening ${inr(a.openingBalance)} on ${fmtDate(parseDayKey(a.openingDate))}',
              style: Theme.of(context).textTheme.bodySmall),
        ),
        if (list.isEmpty) const EmptyNote('No entries for this account yet.'),
        ...groupedTxnList(context, list),
      ]),
    );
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
  final _last4 = TextEditingController();
  final _limit = TextEditingController();
  AccountType type = AccountType.bank;
  String owner = 'joint';
  DateTime date = today();
  int? billDay, dueDay;
  bool overdrawn = false;

  @override
  void initState() {
    super.initState();
    final a = widget.edit;
    if (a != null) {
      _name.text = a.name;
      type = a.type;
      owner = a.ownerId ?? 'joint';
      date = parseDayKey(a.openingDate);
      overdrawn = a.type != AccountType.card && a.openingBalance < 0;
      if (a.openingBalance != 0) _bal.text = _num(a.openingBalance.abs());
      _last4.text = a.last4;
      if (a.creditLimit != null) _limit.text = _num(a.creditLimit!);
      billDay = a.billDay;
      dueDay = a.dueDay;
    }
  }

  String _num(int p) => p % 100 == 0 ? '${p ~/ 100}' : (p / 100).toStringAsFixed(2);

  @override
  void dispose() {
    for (final c in [_name, _bal, _last4, _limit]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _delete() async {
    final s = StoreScope.read(context);
    final a = widget.edit!;
    final used = s.txns.where((t) => t.accountId == a.id || t.toAccountId == a.id).length;
    final ok = await confirm(
        context,
        'Delete ${a.name}?',
        used == 0
            ? 'This account has no entries.'
            : '$used entries use this account. They stay in your history but no longer count towards any balance.',
        ok: 'Delete',
        danger: true);
    if (!ok || !mounted) return;
    s.remove(Col.accounts, a.id);
    Navigator.pop(context);
    if (Navigator.canPop(context)) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final bal = _bal.text.trim().isEmpty ? 0 : parseAmount(_bal.text);
    final limit = _limit.text.trim().isEmpty ? null : parseAmount(_limit.text);
    final isCard = type == AccountType.card;
    final valid = _name.text.trim().isNotEmpty && bal != null && (!isCard || _last4.text.length <= 4);
    final spouses = s.people.where((p) => p.role == 'me' || p.role == 'spouse').toList()
      ..sort((a, b) => a.role == 'me' ? -1 : 1);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.edit == null ? 'New account' : 'Edit account', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          SegmentedButton<AccountType>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: AccountType.bank, label: Text('Bank'), icon: Icon(Icons.account_balance_outlined)),
              ButtonSegment(value: AccountType.card, label: Text('Card'), icon: Icon(Icons.credit_card)),
              ButtonSegment(value: AccountType.cash, label: Text('Cash'), icon: Icon(Icons.payments_outlined)),
            ],
            selected: {type == AccountType.wallet ? AccountType.cash : type},
            onSelectionChanged: (v) => setState(() => type = v.first),
          ),
          const SizedBox(height: 12),
          TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                  labelText: 'Name',
                  hintText: isCard ? 'e.g. HDFC Credit Card' : (type == AccountType.bank ? 'e.g. SBI' : 'Cash'),
                  border: const OutlineInputBorder()),
              onChanged: (_) => setState(() {})),
          const SizedBox(height: 12),
          Wrap(spacing: 6, children: [
            for (final p in spouses)
              ChoiceChip(label: Text(p.name), selected: owner == p.id, onSelected: (_) => setState(() => owner = p.id)),
            ChoiceChip(label: const Text('Joint'), selected: owner == 'joint', onSelected: (_) => setState(() => owner = 'joint')),
          ]),
          const SizedBox(height: 12),
          if (isCard) ...[
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _last4,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'Last 4 digits', counterText: '', border: OutlineInputBorder()),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _limit,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                  decoration: const InputDecoration(labelText: 'Credit limit', prefixText: '₹ ', border: OutlineInputBorder()),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: DropdownButtonFormField<int?>(
                  initialValue: billDay,
                  decoration: const InputDecoration(labelText: 'Statement date'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Month end')),
                    for (var d = 1; d <= 28; d++) DropdownMenuItem(value: d, child: Text('$d')),
                  ],
                  onChanged: (v) => setState(() => billDay = v),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<int?>(
                  initialValue: dueDay,
                  decoration: const InputDecoration(labelText: 'Payment due date'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('20 days later')),
                    for (var d = 1; d <= 28; d++) DropdownMenuItem(value: d, child: Text('$d')),
                  ],
                  onChanged: (v) => setState(() => dueDay = v),
                ),
              ),
            ]),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _bal,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            decoration: InputDecoration(
                labelText: isCard ? 'Amount owed on the card now' : 'Opening balance',
                prefixText: '₹ ',
                border: const OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
          ),
          if (!isCard)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Overdrawn (negative balance)'),
              value: overdrawn,
              onChanged: (v) => setState(() => overdrawn = v ?? false),
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Balance as on'),
            subtitle: Text(fmtDate(date)),
            trailing: const Icon(Icons.edit_calendar),
            onTap: () async {
              final d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2015), lastDate: today());
              if (d != null) setState(() => date = d);
            },
          ),
          const SizedBox(height: 8),
          Row(children: [
            if (widget.edit != null)
              IconButton.outlined(
                  onPressed: _delete, icon: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error)),
            if (widget.edit != null) const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: !valid
                    ? null
                    : () {
                        final a = widget.edit ??
                            Account(newId(), 0, 0, '', false, name: '', type: type, openingDate: dayKey(date));
                        a
                          ..name = _name.text.trim()
                          ..type = type
                          ..ownerId = owner == 'joint' ? null : owner
                          ..openingBalance = (isCard || overdrawn) ? -bal : bal
                          ..openingDate = dayKey(date)
                          ..last4 = isCard ? _last4.text : ''
                          ..creditLimit = isCard ? limit : null
                          ..billDay = isCard ? billDay : null
                          ..dueDay = isCard ? dueDay : null
                          ..archived = false;
                        s.put(Col.accounts, a);
                        Navigator.pop(context);
                      },
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                child: const Text('Save'),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Pay a card bill from a bank account (a transfer bank → card).
Future<void> showPayBillSheet(BuildContext context, Account card, int suggested) {
  return showTxnSheet(context,
      type: TxnType.transfer,
      amount: suggested > 0 ? suggested : null,
      toAccountId: card.id,
      note: '${card.name} bill payment');
}
