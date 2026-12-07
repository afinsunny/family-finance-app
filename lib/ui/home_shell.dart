import 'package:material_ui/material_ui.dart';

import '../core/dates.dart';
import '../core/format.dart';
import '../logic/calc.dart';
import '../models/models.dart';
import 'scope.dart';
import 'screens/dashboard.dart';
import 'screens/money.dart';
import 'screens/more.dart';
import 'screens/scan_bill.dart';
import 'screens/plan.dart';
import 'screens/transactions.dart';
import 'widgets/common.dart';
import 'widgets/filters.dart';
import 'widgets/txn_sheet.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int tab = 0;
  final dashFilter = ViewFilter();
  final txFilter = ViewFilter();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _dailyCheck());
  }

  @override
  void dispose() {
    dashFilter.dispose();
    txFilter.dispose();
    super.dispose();
  }

  /// Once a day: a short check-in with today's budget and top alerts.
  void _dailyCheck() {
    if (!mounted) return;
    final s = StoreScope.read(context);
    final key = dayKey(today());
    if (s.device.lastDailyCheck == key) return;
    s.device.lastDailyCheck = key;
    s.saveDevice();
    final calc = Calc(s);
    final d = calc.daily();
    final alerts = calc.alerts().take(3).toList();
    final h = DateTime.now().hour;
    final greet = h < 12 ? 'Good morning' : (h < 17 ? 'Good afternoon' : 'Good evening');
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('$greet, ${s.personName(s.me)}', style: Theme.of(c).textTheme.titleLarge),
                      const SizedBox(height: 12),
                      if (d.monthBudget > 0) ...[
                        Text('${inr(d.spentTotal)} of ${inr(d.monthBudget)} day-to-day budget used'),
                        const SizedBox(height: 6),
                        BudgetBar(spent: d.spentTotal, budget: d.monthBudget),
                        const SizedBox(height: 6),
                        Text(
                          'About ${inr(d.perDay)} a day for the next ${d.daysLeft} days.',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 12),
                      ],
                      for (final a in alerts) AlertTile(a),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(onPressed: () => Navigator.pop(c), child: const Text('Got it')),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(c);
                        showTxnSheet(context);
                      },
                      icon: const Icon(Icons.add),
                      label: const Text('Add expense'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _addMenu() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.remove_circle_outline),
              title: const Text('Expense'),
              onTap: () {
                Navigator.pop(c);
                showTxnSheet(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.add_circle_outline),
              title: const Text('Income'),
              onTap: () {
                Navigator.pop(c);
                showTxnSheet(context, type: TxnType.income);
              },
            ),
            ListTile(
              leading: const Icon(Icons.swap_horiz),
              title: const Text('Transfer between accounts'),
              onTap: () {
                Navigator.pop(c);
                showTxnSheet(context, type: TxnType.transfer);
              },
            ),
            ListTile(
              leading: const Icon(Icons.document_scanner_outlined),
              title: const Text('Scan a bill'),
              onTap: () {
                Navigator.pop(c);
                startBillScan(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const titles = ['Family Finance', 'Transactions', 'Plan', 'Money', 'More'];
    final pages = [
      DashboardScreen(filter: dashFilter, goTab: (i) => setState(() => tab = i)),
      TransactionsScreen(filter: txFilter),
      const PlanScreen(),
      const MoneyScreen(),
      const MoreScreen(),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(titles[tab]), actions: const [SyncChip(), SizedBox(width: 8)]),
      body: SafeArea(
        child: IndexedStack(index: tab, children: pages),
      ),
      floatingActionButton: GestureDetector(
        onLongPress: _addMenu,
        child: FloatingActionButton.large(
          onPressed: () => showTxnSheet(context),
          tooltip: 'Add expense (hold for more)',
          child: const Icon(Icons.add, size: 36),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Entries',
          ),
          NavigationDestination(
            icon: Icon(Icons.event_note_outlined),
            selectedIcon: Icon(Icons.event_note),
            label: 'Plan',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(Icons.account_balance_wallet),
            label: 'Money',
          ),
          NavigationDestination(icon: Icon(Icons.more_horiz), label: 'More'),
        ],
      ),
    );
  }
}
