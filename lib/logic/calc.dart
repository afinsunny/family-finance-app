import '../core/dates.dart';
import '../core/format.dart';
import '../data/store.dart';
import '../models/models.dart';
import 'cards.dart';
import 'wealth.dart';

/// Whose entries to include. null personId = both.
class PersonFilter {
  final String? personId;
  const PersonFilter.both() : personId = null;
  const PersonFilter.only(this.personId);
  bool matches(Txn t) => personId == null || t.enteredBy == personId;
}

class Occurrence {
  final Recurring rule;
  final String month; // yyyy-MM
  final DateTime date;
  final Txn? paidBy;
  Occurrence(this.rule, this.month, this.date, this.paidBy);
  bool get paid => paidBy != null;
  int get amount => paidBy?.amount ?? rule.amount;
}

class BudgetRow {
  final Category category;
  final int? budget; // paise, null = no budget
  final int spent;
  final List<BudgetRow> subs;
  BudgetRow(this.category, this.budget, this.spent, [this.subs = const []]);
  double get ratio => (budget == null || budget! <= 0) ? 0 : spent / budget!;
  bool get over => budget != null && budget! > 0 && spent > budget!;
  bool get near => budget != null && budget! > 0 && !over && spent >= budget! * 0.85;
}

class DailyStatus {
  final int monthBudget; // daily-tracked budgets this month
  final int spentBeforeToday;
  final int spentToday;
  final int daysLeft; // including today
  final int perDay; // what can be spent per day from today
  final int expectedByToday; // even pace
  DailyStatus(this.monthBudget, this.spentBeforeToday, this.spentToday, this.daysLeft,
      this.perDay, this.expectedByToday);
  int get spentTotal => spentBeforeToday + spentToday;
  bool get overToday => spentToday > perDay;
  bool get overMonth => monthBudget > 0 && spentTotal > monthBudget;
  bool get aheadOfPace => !overMonth && monthBudget > 0 && spentTotal > expectedByToday * 1.1;
}

enum AlertLevel { bad, warn, info }

class Alert {
  final AlertLevel level;
  final String title;
  final String detail;
  Alert(this.level, this.title, this.detail);
}

class UpcomingItem {
  final DateTime date;
  final String title;
  final int amount; // paise
  final bool income;
  final Occurrence? occurrence;
  final Txn? planned;
  final bool overdue;
  UpcomingItem(this.date, this.title, this.amount, this.income,
      {this.occurrence, this.planned, this.overdue = false});
}

class Calc {
  final Store s;
  final DateTime now;
  Calc(this.s, [DateTime? now]) : now = dayOnly(now ?? DateTime.now());

  bool isPlanned(Txn t) => parseDayKey(t.date).isAfter(now);

  String? topOf(String? catId) {
    final c = s.category(catId);
    if (c == null) return null;
    return c.parentId == null ? c.id : (s.category(c.parentId)?.id ?? c.id);
  }

  Iterable<Txn> _in(DateRange r, TxnType type, PersonFilter pf, {bool includePlanned = false}) =>
      s.txns.where((t) {
        if (t.type != type || !pf.matches(t)) return false;
        final d = parseDayKey(t.date);
        if (!r.contains(d)) return false;
        return includePlanned || !d.isAfter(now);
      });

  int expenseTotal(DateRange r, [PersonFilter pf = const PersonFilter.both()]) =>
      _in(r, TxnType.expense, pf).fold(0, (a, t) => a + t.amount);

  int incomeTotal(DateRange r, [PersonFilter pf = const PersonFilter.both()]) =>
      _in(r, TxnType.income, pf).fold(0, (a, t) => a + t.amount);

  int plannedExpenseTotal(DateRange r, [PersonFilter pf = const PersonFilter.both()]) =>
      s.txns
          .where((t) =>
              t.type == TxnType.expense && pf.matches(t) && r.contains(parseDayKey(t.date)) && isPlanned(t))
          .fold(0, (a, t) => a + t.amount);

  /// Spending per top-level category (resolving merged categories).
  Map<String, int> spendByTop(DateRange r, [PersonFilter pf = const PersonFilter.both()]) {
    final m = <String, int>{};
    for (final t in _in(r, TxnType.expense, pf)) {
      final k = topOf(t.categoryId) ?? '_none';
      m[k] = (m[k] ?? 0) + t.amount;
    }
    return m;
  }

  /// Spending per exact category id.
  Map<String, int> spendByCategory(DateRange r, [PersonFilter pf = const PersonFilter.both()]) {
    final m = <String, int>{};
    for (final t in _in(r, TxnType.expense, pf)) {
      final k = s.category(t.categoryId)?.id ?? '_none';
      m[k] = (m[k] ?? 0) + t.amount;
    }
    return m;
  }

  /// Entries of a category (and its subcategories when it is top-level).
  List<Txn> entriesOf(String catId, DateRange r, [PersonFilter pf = const PersonFilter.both()]) {
    final l = s.txns.where((t) {
      if (!pf.matches(t) || !r.contains(parseDayKey(t.date))) return false;
      final c = s.category(t.categoryId);
      return c != null && (c.id == catId || c.parentId == catId);
    }).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return l;
  }

  // ---------- recurring ----------
  List<Occurrence> occurrences(Recurring r, DateRange range) {
    final out = <Occurrence>[];
    if (!r.active) return out;
    final start = parseMonthKey(r.startMonth);
    final end = r.endMonth == null ? null : parseMonthKey(r.endMonth!);
    var m = monthStart(range.start);
    final last = monthStart(range.end);
    final paid = <String, Txn>{};
    for (final t in s.txns) {
      if (t.recurringId == r.id && t.occurrence != null) paid[t.occurrence!] = t;
    }
    while (!m.isAfter(last)) {
      final diff = monthsBetween(start, m);
      if (diff >= 0 && diff % r.everyMonths == 0 && (end == null || !m.isAfter(end))) {
        final date = DateTime(m.year, m.month, r.day.clamp(1, daysInMonth(m)));
        if (range.contains(date)) {
          final mk = monthKey(m);
          out.add(Occurrence(r, mk, date, paid[mk]));
        }
      }
      m = DateTime(m.year, m.month + 1);
    }
    return out;
  }

  List<Occurrence> allOccurrences(DateRange range, {CatKind? direction}) {
    final l = <Occurrence>[];
    for (final r in s.recurring) {
      if (direction != null && r.direction != direction) continue;
      l.addAll(occurrences(r, range));
    }
    l.sort((a, b) => a.date.compareTo(b.date));
    return l;
  }

  /// Unpaid recurring payments and planned entries from [overdueFrom] up to
  /// today + [days]. Overdue ones (before today) are included.
  List<UpcomingItem> upcoming(int days, {DateTime? overdueFrom}) {
    final from = overdueFrom ?? monthStart(addMonths(now, -1));
    final to = now.add(Duration(days: days));
    final range = DateRange(from, to);
    final items = <UpcomingItem>[];
    for (final o in allOccurrences(range)) {
      if (o.paid || o.rule.amount <= 0) continue;
      items.add(UpcomingItem(o.date, o.rule.name, o.rule.amount, o.rule.direction == CatKind.income,
          occurrence: o, overdue: o.date.isBefore(now)));
    }
    for (final t in s.txns) {
      if (t.type == TxnType.transfer) continue;
      final d = parseDayKey(t.date);
      if (d.isAfter(now) && !d.isAfter(to)) {
        items.add(UpcomingItem(d, t.note.isNotEmpty ? t.note : (s.category(t.categoryId)?.name ?? 'Planned'),
            t.amount, t.type == TxnType.income,
            planned: t));
      }
    }
    items.sort((a, b) => a.date.compareTo(b.date));
    return items;
  }

  // ---------- budgets ----------
  /// Expected income for a month: recurring income, or actual income if higher.
  int plannedIncome(DateTime month) {
    final r = DateRange.month(month);
    final rec = allOccurrences(r, direction: CatKind.income).fold<int>(0, (a, o) => a + o.amount);
    final actual = s.txns
        .where((t) => t.type == TxnType.income && r.contains(parseDayKey(t.date)))
        .fold<int>(0, (a, t) => a + t.amount);
    return rec > actual ? rec : actual;
  }

  Budget? budgetFor(String catId, DateTime month) {
    final mk = monthKey(month);
    Budget? def;
    for (final b in s.budgets) {
      if (b.categoryId != catId) continue;
      if (b.month == mk) return b;
      if (b.month == null) def = b;
    }
    return def;
  }

  int budgetAmount(Budget b, DateTime month) =>
      b.isPercent ? (plannedIncome(month) * b.percent / 100).round() : b.amount;

  List<BudgetRow> budgetRows(DateTime month, [PersonFilter pf = const PersonFilter.both()]) {
    final r = DateRange.month(month);
    final byCat = spendByCategory(r, pf);
    final rows = <BudgetRow>[];
    final tops = s.categories.where((c) => c.isTop && c.kind == CatKind.expense).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    for (final top in tops) {
      final subs = s.categories.where((c) => c.parentId == top.id).toList()
        ..sort((a, b) => a.name.compareTo(b.name));
      final subRows = <BudgetRow>[];
      var subBudgetSum = 0;
      var anySubBudget = false;
      for (final c in subs) {
        final b = budgetFor(c.id, month);
        final amt = b == null ? null : budgetAmount(b, month);
        if (amt != null) {
          anySubBudget = true;
          subBudgetSum += amt;
        }
        final sp = byCat[c.id] ?? 0;
        if (amt != null || sp > 0) subRows.add(BudgetRow(c, amt, sp));
      }
      final own = budgetFor(top.id, month);
      final ownAmt = own == null ? null : budgetAmount(own, month);
      final spent = (byCat[top.id] ?? 0) + subs.fold<int>(0, (a, c) => a + (byCat[c.id] ?? 0));
      final total = ownAmt ?? (anySubBudget ? subBudgetSum : null);
      if (total != null || spent > 0) rows.add(BudgetRow(top, total, spent, subRows));
    }
    return rows;
  }

  int totalBudget(DateTime month) =>
      budgetRows(month).fold(0, (a, r) => a + (r.budget ?? 0));

  /// Category ids (including subcategories of a budgeted top) that count
  /// towards the daily budget.
  Set<String> _dailyCats(DateTime month) {
    final ids = <String>{};
    for (final b in s.budgets) {
      if (!b.daily) continue;
      if (b.month != null && b.month != monthKey(month)) continue;
      final c = s.category(b.categoryId);
      if (c == null) continue;
      ids.add(c.id);
      if (c.isTop) {
        ids.addAll(s.categories.where((x) => x.parentId == c.id).map((x) => x.id));
      }
    }
    return ids;
  }

  DailyStatus daily([DateTime? day]) {
    final d = dayOnly(day ?? now);
    final month = monthStart(d);
    final ids = _dailyCats(month);
    var monthBudget = 0;
    final counted = <String>{};
    for (final b in s.budgets) {
      if (!b.daily) continue;
      final c = s.category(b.categoryId);
      if (c == null || counted.contains(c.id)) continue;
      final eff = budgetFor(c.id, month);
      if (eff == null || !eff.daily) continue;
      // skip a sub budget when its top also has a daily budget (avoid double count)
      if (!c.isTop && budgetFor(c.parentId!, month)?.daily == true) continue;
      counted.add(c.id);
      monthBudget += budgetAmount(eff, month);
    }
    var before = 0, todaySpent = 0;
    for (final t in s.txns) {
      if (t.type != TxnType.expense || t.recurringId != null) continue;
      final cid = s.category(t.categoryId)?.id;
      if (cid == null || !ids.contains(cid)) continue;
      final td = parseDayKey(t.date);
      if (td.year != d.year || td.month != d.month || td.isAfter(d)) continue;
      if (sameDay(td, d)) {
        todaySpent += t.amount;
      } else {
        before += t.amount;
      }
    }
    final dim = daysInMonth(d);
    final daysLeft = dim - d.day + 1;
    final remaining = monthBudget - before;
    final perDay = remaining <= 0 ? 0 : (remaining / daysLeft).floor();
    final expected = (monthBudget * d.day / dim).round();
    return DailyStatus(monthBudget, before, todaySpent, daysLeft, perDay, expected);
  }

  // ---------- accounts ----------
  /// Balance = opening balance + everything on or after the opening date up to [asOf].
  int balance(Account a, {DateTime? asOf}) {
    final until = dayOnly(asOf ?? now);
    final open = parseDayKey(a.openingDate);
    var b = a.openingBalance;
    for (final t in s.txns) {
      final d = parseDayKey(t.date);
      if (d.isBefore(open) || d.isAfter(until)) continue;
      switch (t.type) {
        case TxnType.expense:
          if (t.accountId == a.id) b -= t.amount;
        case TxnType.income:
          if (t.accountId == a.id) b += t.amount;
        case TxnType.transfer:
          if (t.accountId == a.id) b -= t.amount;
          if (t.toAccountId == a.id) b += t.amount;
      }
    }
    return b;
  }

  // ---------- categories ----------
  /// Categories ordered by recent use (last 90 days), most frequent first.
  List<Category> recentCategories(CatKind kind, {int limit = 8}) {
    final since = now.subtract(const Duration(days: 90));
    final score = <String, double>{};
    for (final t in s.txns) {
      if (t.note.contains('2026 sheet')) continue;
      final c = s.category(t.categoryId);
      if (c == null || c.kind != kind || c.archived) continue;
      final d = parseDayKey(t.date);
      if (d.isBefore(since) || d.isAfter(now)) continue;
      // recent entries weigh more
      final age = now.difference(d).inDays;
      score[c.id] = (score[c.id] ?? 0) + 1 + (90 - age) / 90;
    }
    final ids = score.keys.toList()..sort((a, b) => score[b]!.compareTo(score[a]!));
    return ids.take(limit).map((id) => s.category(id)!).toList();
  }

  // ---------- alerts ----------
  List<Alert> alerts() {
    final out = <Alert>[];
    final month = monthStart(now);
    for (final r in budgetRows(month)) {
      final rows = [r, ...r.subs];
      for (final x in rows) {
        if (x.over) {
          out.add(Alert(AlertLevel.bad, '${x.category.name} over budget',
              '${inr(x.spent)} spent of ${inr(x.budget!)} planned.'));
        } else if (x.near) {
          out.add(Alert(AlertLevel.warn, '${x.category.name} almost used',
              '${inr(x.spent)} of ${inr(x.budget!)} spent, ${inr(x.budget! - x.spent)} left.'));
        }
      }
    }
    final d = daily();
    if (d.monthBudget > 0) {
      if (d.overMonth) {
        out.add(Alert(AlertLevel.bad, 'Daily spending budget used up',
            'Spent ${inr(d.spentTotal)} of ${inr(d.monthBudget)} this month.'));
      } else if (d.aheadOfPace) {
        out.add(Alert(AlertLevel.warn, 'Spending is ahead of pace',
            'By today you would normally be near ${inr(d.expectedByToday)}; you are at ${inr(d.spentTotal)}.'));
      }
      if (d.spentToday > d.perDay && d.perDay > 0) {
        out.add(Alert(AlertLevel.warn, "Today's spending is over the daily budget",
            '${inr(d.spentToday)} today vs ${inr(d.perDay)} per day.'));
      }
    }
    for (final u in upcoming(3)) {
      if (u.income) continue;
      if (u.overdue && u.occurrence != null) {
        out.add(Alert(AlertLevel.bad, '${u.title} not marked paid',
            '${inr(u.amount)} was due on ${fmtDate(u.date)}.'));
      } else if (u.occurrence != null) {
        final dl = u.date.difference(now).inDays;
        out.add(Alert(AlertLevel.warn, '${u.title} due ${dl == 0 ? 'today' : 'on ${fmtDayMonth(u.date)}'}',
            '${inr(u.amount)}.'));
      }
    }
    for (final lb in lowBalances(s, now: now)) {
      out.add(Alert(AlertLevel.bad, 'Add ${inr(lb.shortBy)} to ${lb.account.name} by ${fmtDayMonth(lb.date)}',
          'Otherwise "${lb.payment}" can\'t be paid from it.'));
    }
    final cc = CardCalc(s, now);
    for (final card in s.accounts.where((a) => a.type == AccountType.card && !a.archived)) {
      final st = cc.billStatus(card);
      if (st.remaining <= 0) continue;
      final due = st.statement.cycle.due;
      final dl = due.difference(now).inDays;
      if (dl < 0) {
        out.add(Alert(AlertLevel.bad, '${card.name} bill overdue', '${inr(st.remaining)} was due on ${fmtDate(due)}.'));
      } else if (dl <= 5) {
        out.add(Alert(AlertLevel.warn, '${card.name} bill due ${dl == 0 ? 'today' : 'on ${fmtDayMonth(due)}'}',
            '${inr(st.remaining)} to pay.'));
      }
    }
    for (final l in s.lendings) {
      final st = lendingStatus(s, l);
      if (st.settled || l.dueDate == null) continue;
      final due = parseDayKey(l.dueDate!);
      final dl = due.difference(now).inDays;
      if (dl < 0) {
        out.add(Alert(AlertLevel.bad, '${l.person} hasn\'t returned ${inr(st.outstanding)}',
            'Promised by ${fmtDate(due)} (${-dl} days ago).'));
      } else if (dl <= 3) {
        out.add(Alert(AlertLevel.warn, '${l.person} should return ${inr(st.outstanding)}',
            dl == 0 ? 'Due today.' : 'Due on ${fmtDayMonth(due)}.'));
      }
    }
    final last = s.settings.lastCleanupReminder;
    final created = s.txns.isEmpty ? null : s.txns.map((t) => t.date).reduce((a, b) => a.compareTo(b) < 0 ? a : b);
    if (created != null &&
        now.difference(parseDayKey(created)).inDays > 365 &&
        (last == null || now.difference(parseDayKey(last)).inDays >= 90)) {
      out.add(Alert(AlertLevel.info, 'Tidy up old history?',
          'You can export and remove old entries under More → History cleanup. Nothing is deleted automatically.'));
    }
    final loggedToday = s.txns.any((t) => t.type == TxnType.expense && t.date == dayKey(now));
    if (!loggedToday) {
      out.add(Alert(AlertLevel.info, 'No expenses logged today',
          "Tap + to add today's spends so the dashboard stays accurate."));
    }
    final rank = {AlertLevel.bad: 0, AlertLevel.warn: 1, AlertLevel.info: 2};
    out.sort((a, b) => rank[a.level]!.compareTo(rank[b.level]!));
    return out;
  }
}
