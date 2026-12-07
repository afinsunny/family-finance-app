import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../logic/calc.dart';
import '../../logic/wealth.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import '../widgets/filters.dart';
import '../widgets/summary_cards.dart';
import '../widgets/txn_sheet.dart';
import 'category_detail.dart';
import 'month_list.dart';

class DashboardScreen extends StatefulWidget {
  final ViewFilter filter;
  final ValueChanged<int> goTab;
  const DashboardScreen({super.key, required this.filter, required this.goTab});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int upcomingDays = 7;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.filter,
      builder: (context, _) {
        final s = context.store;
        final calc = Calc(s);
        final f = widget.filter;
        final r = f.range;
        final pf = f.person;
        final prev = r.previous();
        final income = calc.incomeTotal(r, pf);
        final spent = calc.expenseTotal(r, pf);
        final remaining = income - spent;
        final pIncome = calc.incomeTotal(prev, pf);
        final pSpent = calc.expenseTotal(prev, pf);
        final planned = calc.plannedExpenseTotal(r, pf);
        final isCurrent = r.contains(today());
        final byTop = calc.spendByTop(r, pf);
        final ranked = byTop.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
        final alerts = isCurrent ? calc.alerts() : <Alert>[];
        final cs = Theme.of(context).colorScheme;
        void openList(TxnType t) => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => MonthListScreen(type: t, range: r, person: pf)));
        void openCat(String id) => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => CategoryDetailScreen(categoryId: id, range: r, person: pf)));

        return ListView(padding: const EdgeInsets.only(bottom: 110), children: [
          FilterBar(filter: f),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
            child: Column(children: [
              Row(children: [
                Expanded(
                  child: SummaryCard(
                      label: 'Income',
                      amount: income,
                      previous: pIncome,
                      color: incomeColor,
                      icon: Icons.south_west,
                      onTap: () => openList(TxnType.income)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SummaryCard(
                      label: 'Spent',
                      amount: spent,
                      previous: pSpent,
                      higherIsGood: false,
                      color: spentColor,
                      icon: Icons.north_east,
                      onTap: () => openList(TxnType.expense)),
                ),
              ]),
              const SizedBox(height: 10),
              SummaryCard(
                label: 'Remaining',
                amount: remaining,
                previous: pIncome - pSpent,
                color: remaining < 0 ? cs.error : remainingColor,
                icon: Icons.account_balance_wallet_outlined,
              ),
              if (planned > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('Plus ${inr(planned)} planned (future-dated) in this period',
                      style: Theme.of(context).textTheme.bodySmall),
                ),
            ]),
          ),
          if (isCurrent) _DailyCard(calc: calc),
          if (alerts.isNotEmpty)
            SectionCard(title: 'Alerts', child: Column(children: [for (final a in alerts.take(5)) AlertTile(a)])),
          SectionCard(
            title: 'Where the money goes',
            child: ranked.isEmpty
                ? const EmptyNote('No spending in this period yet.')
                : Column(children: [
                    CategoryDonut(ranked: ranked, onCategory: openCat),
                    const SizedBox(height: 8),
                    for (final e in ranked)
                      _RankRow(
                        category: s.category(e.key),
                        amount: e.value,
                        share: spent == 0 ? 0 : e.value / spent,
                        onTap: () => openCat(e.key),
                      ),
                  ]),
          ),
          SectionCard(
            title: 'Year ${r.start.year}: income vs expenses',
            child: YearBars(year: r.start.year, person: pf, onMonth: (m) => f.setRange(DateRange.month(m))),
          ),
          SectionCard(
            title: 'Upcoming payments',
            trailing: SegmentedButton<int>(
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: const [ButtonSegment(value: 7, label: Text('7 days')), ButtonSegment(value: 30, label: Text('30 days'))],
              selected: {upcomingDays},
              onSelectionChanged: (v) => setState(() => upcomingDays = v.first),
            ),
            child: _UpcomingList(items: calc.upcoming(upcomingDays)),
          ),
          _MoneyOverview(onOpen: () => widget.goTab(3)),
        ]);
      },
    );
  }
}

class _MoneyOverview extends StatelessWidget {
  final VoidCallback onOpen;
  const _MoneyOverview({required this.onOpen});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final calc = Calc(s);
    final nw = netWorth(s);
    final proj = projection(s, years: 20);
    final cs = Theme.of(context).colorScheme;
    Widget row(String l, int v, {Color? c}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(child: Text(l)),
            Text(inr(v), style: TextStyle(fontWeight: FontWeight.w600, color: c)),
          ]),
        );
    return Column(children: [
      SectionCard(
        title: 'Accounts',
        trailing: TextButton(onPressed: onOpen, child: const Text('Open')),
        child: Column(children: [
          for (final a in s.accounts.where((a) => !a.archived))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Icon(accountIcon(a.type), size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text(a.name, overflow: TextOverflow.ellipsis)),
                Text(inr(calc.balance(a)),
                    style: TextStyle(fontWeight: FontWeight.w600, color: calc.balance(a) < 0 ? cs.error : null)),
              ]),
            ),
        ]),
      ),
      SectionCard(
        title: 'Net worth',
        trailing: TextButton(onPressed: onOpen, child: const Text('Open')),
        child: Column(children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(inr(nw.total),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700, color: nw.total < 0 ? cs.error : remainingColor)),
          ),
          const SizedBox(height: 6),
          row('Bank & cash', nw.cash),
          row('Assets', nw.assets),
          row('Investments', nw.investments),
          row('Money owed to you', nw.receivable, c: incomeColor),
          row('Loans outstanding', -nw.loans, c: cs.error),
          row('Credit card dues', -nw.cardDues, c: cs.error),
          if (proj.length > 20 && proj[20].value > 0) ...[
            const Divider(),
            row('Investments in 10 years (estimate)', proj[10].value),
            row('Investments in 20 years (estimate)', proj[20].value),
          ],
        ]),
      ),
    ]);
  }
}

class _DailyCard extends StatelessWidget {
  final Calc calc;
  const _DailyCard({required this.calc});
  @override
  Widget build(BuildContext context) {
    final d = calc.daily();
    final cs = Theme.of(context).colorScheme;
    if (d.monthBudget == 0) {
      return const SectionCard(title: 'Today', child: Text('Set budgets under Plan to get a daily spending budget.'));
    }
    final left = d.monthBudget - d.spentTotal;
    return SectionCard(
      title: 'Today',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Stat('Spent today', d.spentToday, color: d.overToday ? cs.error : null)),
          const SizedBox(width: 8),
          Expanded(child: Stat('Daily budget', d.perDay)),
        ]),
        const SizedBox(height: 10),
        BudgetBar(spent: d.spentTotal, budget: d.monthBudget),
        const SizedBox(height: 6),
        Text(
          left >= 0
              ? '${inr(d.spentTotal)} of ${inr(d.monthBudget)} day-to-day budget used. ${inr(left)} left, about ${inr(d.perDay)}/day for ${d.daysLeft} days.'
              : '${inr(-left)} over the day-to-day budget of ${inr(d.monthBudget)}.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ]),
    );
  }
}

class _RankRow extends StatelessWidget {
  final Category? category;
  final int amount;
  final double share;
  final VoidCallback onTap;
  const _RankRow({required this.category, required this.amount, required this.share, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          CategoryAvatar(category, size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(category?.name ?? 'Uncategorised',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w500)),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                    value: share, minHeight: 5, color: Color(category?.color ?? 0xFF94A3B8),
                    backgroundColor: cs.surfaceContainerHighest),
              ),
            ]),
          ),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(inr(amount), style: const TextStyle(fontWeight: FontWeight.w600)),
            Text('${(share * 100).toStringAsFixed(share < .1 ? 1 : 0)}%',
                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
          ]),
        ]),
      ),
    );
  }
}

class _UpcomingList extends StatelessWidget {
  final List<UpcomingItem> items;
  const _UpcomingList({required this.items});
  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const EmptyNote('Nothing due in this window.');
    final cs = Theme.of(context).colorScheme;
    return Column(children: [
      for (final u in items)
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Icon(u.income ? Icons.south_west : Icons.north_east,
              color: u.income ? incomeColor : (u.overdue ? cs.error : null)),
          title: Text(u.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(u.overdue
              ? 'Overdue since ${fmtDate(u.date)}'
              : '${fmtDate(u.date)}${u.planned != null ? ' · planned' : ''}'),
          trailing: Text(inr(u.amount), style: const TextStyle(fontWeight: FontWeight.w600)),
          onTap: () {
            final o = u.occurrence;
            if (o != null) {
              showTxnSheet(context,
                  type: o.rule.direction == CatKind.income ? TxnType.income : TxnType.expense,
                  amount: o.rule.amount,
                  categoryId: o.rule.categoryId,
                  accountId: o.rule.accountId,
                  date: o.date.isAfter(today()) ? today() : o.date,
                  note: o.rule.name,
                  recurringId: o.rule.id,
                  occurrence: o.month);
            } else if (u.planned != null) {
              showTxnSheet(context, edit: u.planned);
            }
          },
        ),
    ]);
  }
}
