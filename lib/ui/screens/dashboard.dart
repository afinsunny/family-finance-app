import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../logic/calc.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../widgets/common.dart';
import '../widgets/filters.dart';
import '../widgets/txn_sheet.dart';
import 'category_detail.dart';

class DashboardScreen extends StatefulWidget {
  final ViewFilter filter;
  const DashboardScreen({super.key, required this.filter});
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
        final income = calc.incomeTotal(r, pf);
        final spent = calc.expenseTotal(r, pf);
        final planned = calc.plannedExpenseTotal(r, pf);
        final isCurrent = r.contains(today());
        final byTop = calc.spendByTop(r, pf);
        final prevByTop = calc.spendByTop(r.previous(), pf);
        final ranked = byTop.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
        final alerts = isCurrent ? calc.alerts() : <Alert>[];
        final cs = Theme.of(context).colorScheme;

        return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
          FilterBar(filter: f),
          SectionCard(
            child: Column(children: [
              Row(children: [
                Expanded(child: Stat('Income', income, color: const Color(0xFF10B981))),
                Expanded(child: Stat('Spent', spent, color: cs.error)),
                Expanded(child: Stat('Remaining', income - spent)),
              ]),
              if (planned > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('Plus ${inr(planned)} planned (future-dated) in this period',
                      style: Theme.of(context).textTheme.bodySmall),
                ),
            ]),
          ),
          if (isCurrent) _DailyCard(calc: calc),
          if (alerts.isNotEmpty)
            SectionCard(
              title: 'Alerts',
              child: Column(children: [for (final a in alerts.take(5)) AlertTile(a)]),
            ),
          SectionCard(
            title: 'Where the money goes',
            child: ranked.isEmpty
                ? const EmptyNote('No spending in this period yet.')
                : Column(children: [
                    SizedBox(height: 190, child: _Donut(ranked: ranked)),
                    const SizedBox(height: 8),
                    for (final e in ranked)
                      _RankRow(
                        category: s.category(e.key),
                        amount: e.value,
                        previous: prevByTop[e.key] ?? 0,
                        share: spent == 0 ? 0 : e.value / spent,
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => CategoryDetailScreen(categoryId: e.key, range: r, person: pf))),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                          'Compared with ${r.isSingleMonth ? fmtMonthFull(r.previous().start) : 'the previous period'}',
                          style: Theme.of(context).textTheme.bodySmall),
                    ),
                  ]),
          ),
          SectionCard(
            title: 'Account balances',
            child: Column(children: [
              for (final a in s.accounts.where((a) => !a.archived))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(accountIcon(a.type)),
                  title: Text(a.name),
                  trailing: Text(inr(calc.balance(a)),
                      style: TextStyle(
                          fontWeight: FontWeight.w600, color: calc.balance(a) < 0 ? cs.error : null)),
                ),
              Text('Set opening balances under Money.', style: Theme.of(context).textTheme.bodySmall),
            ]),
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
        ]);
      },
    );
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
      return const SectionCard(
          title: 'Today', child: Text('Set budgets under Plan to get a daily spending budget.'));
    }
    final left = d.monthBudget - d.spentTotal;
    return SectionCard(
      title: 'Today',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Stat('Spent today', d.spentToday, color: d.overToday ? cs.error : null)),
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

class _Donut extends StatelessWidget {
  final List<MapEntry<String, int>> ranked;
  const _Donut({required this.ranked});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final total = ranked.fold<int>(0, (a, e) => a + e.value);
    final shown = ranked.take(8).toList();
    final rest = ranked.skip(8).fold<int>(0, (a, e) => a + e.value);
    return Stack(alignment: Alignment.center, children: [
      PieChart(PieChartData(
        sectionsSpace: 2,
        centerSpaceRadius: 55,
        sections: [
          for (final e in shown)
            PieChartSectionData(
              value: e.value.toDouble(),
              color: Color(s.category(e.key)?.color ?? 0xFF94A3B8),
              radius: 30,
              showTitle: false,
            ),
          if (rest > 0) PieChartSectionData(value: rest.toDouble(), color: Colors.grey, radius: 30, showTitle: false),
        ],
      )),
      Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Total', style: Theme.of(context).textTheme.labelSmall),
        Text(inr(total), style: const TextStyle(fontWeight: FontWeight.w700)),
      ]),
    ]);
  }
}

class _RankRow extends StatelessWidget {
  final Category? category;
  final int amount, previous;
  final double share;
  final VoidCallback onTap;
  const _RankRow(
      {required this.category, required this.amount, required this.previous, required this.share, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final diff = amount - previous;
    String delta;
    Color? dc;
    if (previous == 0) {
      delta = 'new';
    } else {
      final pct = (diff / previous * 100).round();
      delta = '${pct >= 0 ? '▲' : '▼'} ${pct.abs()}%';
      dc = pct > 0 ? cs.error : const Color(0xFF10B981);
    }
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          CategoryAvatar(category, size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(category?.name ?? 'Uncategorised', style: const TextStyle(fontWeight: FontWeight.w500)),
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
            Text(delta, style: TextStyle(fontSize: 11, color: dc ?? cs.onSurfaceVariant)),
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
              color: u.income ? const Color(0xFF10B981) : (u.overdue ? cs.error : null)),
          title: Text(u.title),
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
