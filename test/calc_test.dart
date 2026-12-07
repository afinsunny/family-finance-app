import 'package:family_finance/core/dates.dart';
import 'package:family_finance/data/seed.dart';
import 'package:family_finance/data/store.dart';
import 'package:family_finance/logic/calc.dart';
import 'package:family_finance/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  final day = DateTime(2026, 12, 10);

  group('balances', () {
    test('opening + income - expenses +/- transfers, from the opening date only', () {
      final s = bareStore();
      final a = s.account(accAfinBank)!
        ..openingBalance = 5000000 // ₹50,000
        ..openingDate = '2026-12-01';
      s.put(Col.accounts, a);
      s.put(Col.accounts, s.account(accCash)!..openingDate = '2026-12-01');
      s.put(Col.txns, income('i1', 100000, '2026-12-01'));
      s.put(Col.txns, expense('e1', 2000, '2026-12-05', 'c_groc_general'));
      s.put(Col.txns, expense('old', 9999, '2026-11-30', 'c_groc_general')); // before opening: ignored
      s.put(Col.txns, expense('future', 500, '2026-12-20', 'c_groc_general')); // planned: not yet
      s.put(Col.txns, Txn('tr', 0, 0, '', false,
          type: TxnType.transfer, amount: 1000000, date: '2026-12-06',
          accountId: accAfinBank, toAccountId: accCash, enteredBy: pAfin));
      final c = Calc(s, day);
      expect(c.balance(s.account(accAfinBank)!), (50000 + 100000 - 2000 - 10000) * 100);
      expect(c.balance(s.account(accCash)!), 10000 * 100);
      expect(c.balance(s.account(accAfinBank)!, asOf: DateTime(2026, 12, 31)),
          (50000 + 100000 - 2000 - 10000 - 500) * 100);
    });

    test('deleted entries do not count', () {
      final s = bareStore();
      s.put(Col.txns, expense('e1', 100, dayKey(today()), 'c_others'));
      s.remove(Col.txns, 'e1');
      expect(Calc(s).balance(s.account(accAfinBank)!), 0);
    });
  });

  group('planned vs actual', () {
    test('future-dated expenses are planned until their date', () {
      final s = bareStore();
      s.put(Col.txns, expense('f', 1000, '2026-12-25', 'c_gifts'));
      final r = DateRange.month(day);
      expect(Calc(s, day).expenseTotal(r), 0);
      expect(Calc(s, day).plannedExpenseTotal(r), 100000);
      expect(Calc(s, DateTime(2026, 12, 25)).expenseTotal(r), 100000);
    });
  });

  group('recurring', () {
    test('every 2 months from December: Dec, Feb, Apr…', () {
      final s = bareStore();
      s.put(Col.recurring, Recurring('r', 0, 0, '', false,
          name: 'Electricity', amount: 150000, everyMonths: 2, startMonth: '2026-12', day: 15, categoryId: 'c_house_electricity'));
      final occ = Calc(s, day).allOccurrences(DateRange(DateTime(2026, 11, 1), DateTime(2027, 6, 30)));
      expect(occ.map((o) => o.month), ['2026-12', '2027-02', '2027-04', '2027-06']);
      expect(occ.first.date, DateTime(2026, 12, 15));
    });

    test('day 31 clamps to month end; yearly; end month respected', () {
      final s = bareStore();
      s.put(Col.recurring, Recurring('y', 0, 0, '', false,
          name: 'ULIP', amount: 1, everyMonths: 12, startMonth: '2027-01', day: 31, endMonth: '2028-01'));
      s.put(Col.recurring, Recurring('m', 0, 0, '', false, name: 'Rent', amount: 1, startMonth: '2027-02', day: 31));
      final c = Calc(s, day);
      final y = c.occurrences(s.recurringById('y')!, DateRange(DateTime(2026, 1, 1), DateTime(2030, 12, 31)));
      expect(y.map((o) => o.month), ['2027-01', '2028-01']);
      final m = c.occurrences(s.recurringById('m')!, DateRange.month(DateTime(2027, 2)));
      expect(m.single.date, DateTime(2027, 2, 28));
    });

    test('paid / unpaid status and upcoming list', () {
      final s = bareStore();
      s.put(Col.recurring, Recurring('home', 0, 0, '', false,
          name: 'Home Loan EMI', amount: 3580600, startMonth: '2026-11', day: 10, categoryId: 'c_home_emi'));
      s.put(Col.txns, expense('p', 35806, '2026-11-10', 'c_home_emi', rec: 'home', occ: '2026-11'));
      final c = Calc(s, DateTime(2026, 12, 8));
      final occ = c.occurrences(s.recurringById('home')!, DateRange(DateTime(2026, 11, 1), DateTime(2026, 12, 31)));
      expect(occ[0].paid, isTrue);
      expect(occ[1].paid, isFalse);
      final up = c.upcoming(7);
      expect(up.single.title, 'Home Loan EMI');
      expect(up.single.date, DateTime(2026, 12, 10));
      // overdue after the 10th
      final late = Calc(s, DateTime(2026, 12, 12));
      expect(late.upcoming(7).single.overdue, isTrue);
      expect(late.alerts().any((a) => a.title.contains('not marked paid')), isTrue);
    });
  });

  group('budgets', () {
    test('group budget = own or sum of sub budgets; spending includes subcategories', () {
      final s = bareStore();
      s.put(Col.budgets, Budget('b1', 0, 0, '', false, categoryId: 'c_groc_general', amount: 1000000));
      s.put(Col.budgets, Budget('b2', 0, 0, '', false, categoryId: 'c_groc_milk', amount: 200000));
      s.put(Col.txns, expense('a', 3000, '2026-12-02', 'c_groc_general'));
      s.put(Col.txns, expense('b', 500, '2026-12-03', 'c_groc_fruitveg'));
      s.put(Col.txns, expense('c', 2100, '2026-12-04', 'c_groc_milk'));
      final rows = Calc(s, day).budgetRows(DateTime(2026, 12));
      final g = rows.firstWhere((r) => r.category.id == 'c_groceries');
      expect(g.budget, 1200000);
      expect(g.spent, 560000);
      final milk = g.subs.firstWhere((r) => r.category.id == 'c_groc_milk');
      expect(milk.over, isTrue);
      final gen = g.subs.firstWhere((r) => r.category.id == 'c_groc_general');
      expect(gen.over, isFalse);
    });

    test('percent budgets use expected income; month override beats default', () {
      final s = bareStore();
      s.put(Col.recurring, Recurring('sal', 0, 0, '', false,
          name: 'Salary', direction: CatKind.income, amount: 10000000, startMonth: '2026-01', categoryId: 'c_inc_salary_afin'));
      s.put(Col.budgets, Budget('p', 0, 0, '', false, categoryId: 'c_shopping', isPercent: true, percent: 10));
      s.put(Col.budgets, Budget('o', 0, 0, '', false, categoryId: 'c_shopping', amount: 50000, month: '2027-01'));
      final c = Calc(s, day);
      expect(c.budgetAmount(c.budgetFor('c_shopping', DateTime(2026, 12))!, DateTime(2026, 12)), 1000000);
      expect(c.budgetAmount(c.budgetFor('c_shopping', DateTime(2027, 1))!, DateTime(2027, 1)), 50000);
    });

    test('daily budget: remaining spread over days left, today tracked separately', () {
      final s = bareStore();
      s.put(Col.budgets, Budget('d', 0, 0, '', false, categoryId: 'c_groceries', amount: 3100000)); // ₹31,000
      s.put(Col.txns, expense('x', 9000, '2026-12-05', 'c_groc_general'));
      s.put(Col.txns, expense('t', 1500, '2026-12-10', 'c_groc_milk'));
      s.put(Col.txns, expense('emi', 99999, '2026-12-03', 'c_groc_general', rec: 'r', occ: '2026-12')); // recurring: excluded
      final d = Calc(s, day).daily();
      expect(d.monthBudget, 3100000);
      expect(d.spentBeforeToday, 900000);
      expect(d.spentToday, 150000);
      expect(d.daysLeft, 22);
      expect(d.perDay, ((3100000 - 900000) / 22).floor());
      expect(d.expectedByToday, 1000000);
      expect(d.aheadOfPace, isFalse);
    });

    test('a sub budget is not double counted when its group also has a daily budget', () {
      final s = bareStore();
      s.put(Col.budgets, Budget('g', 0, 0, '', false, categoryId: 'c_groceries', amount: 100000));
      s.put(Col.budgets, Budget('m', 0, 0, '', false, categoryId: 'c_groc_milk', amount: 30000));
      expect(Calc(s, day).daily().monthBudget, 100000);
    });
  });

  test('empty data never crashes', () {
    final s = Store.memory(data: null);
    s.replaceAll(s.data..cols.clear());
    final c = Calc(s, day);
    expect(c.alerts(), isNotEmpty); // just the "nothing logged today" hint
    expect(c.budgetRows(day), isEmpty);
    expect(c.upcoming(30), isEmpty);
    expect(c.daily().perDay, 0);
    expect(c.spendByTop(DateRange.month(day)), isEmpty);
  });

  test('seed data loads with the old app figures', () {
    final s = Store.memory();
    final c = Calc(s, day);
    expect(s.recurringById('r_home_loan')!.amount, 3580600);
    expect(c.incomeTotal(DateRange.month(DateTime(2026, 11))), (167000 + 20800) * 100);
    expect(c.daily().monthBudget, 4300000); // old card budget ₹43,000
    final dec = c.allOccurrences(DateRange.month(DateTime(2026, 12))).map((o) => o.rule.id).toSet();
    expect(dec, containsAll(['r_home_loan', 'r_electricity', 'r_edu3', 'r_self_ins', 'r_car_service']));
    expect(dec.contains('r_water'), isFalse);
  });
}
