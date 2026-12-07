import 'dart:math' as math;

import '../core/dates.dart';
import '../data/store.dart';
import '../models/models.dart';
import 'calc.dart';
import 'cards.dart';

// ---------------- money lent ----------------
class LendingStatus {
  final Lending l;
  final int repaid;
  final List<Txn> repayments;
  LendingStatus(this.l, this.repaid, this.repayments);
  int get outstanding => math.max(0, l.amount - repaid);
  bool get settled => outstanding == 0;
}

LendingStatus lendingStatus(Store s, Lending l) {
  final reps = s.txns
      .where((t) => t.lendingId == l.id && t.id != 'lend_${l.id}' && t.type == TxnType.transfer)
      .toList()
    ..sort((a, b) => b.date.compareTo(a.date));
  return LendingStatus(l, reps.fold(0, (a, t) => a + t.amount), reps);
}

/// Creates or updates the "money out" entry for a lending (no entry if no account).
void saveLending(Store s, Lending l) {
  final out = Txn('lend_${l.id}', 0, 0, '', false,
      type: TxnType.transfer,
      amount: l.amount,
      date: l.date,
      accountId: l.accountId,
      enteredBy: s.me,
      note: 'Lent to ${l.person}',
      lendingId: l.id);
  final existing = s.data.col(Col.txns)['lend_${l.id}'];
  if (existing != null) out.createdAt = (existing['createdAt'] as int?) ?? 0;
  if (l.accountId == null) {
    s.put(Col.lendings, l);
    if (existing != null && existing['deleted'] != true) s.remove(Col.txns, out.id);
  } else {
    s.putAll([(Col.lendings, l), (Col.txns, out)]);
  }
}

void addRepayment(Store s, {required String lendingId, String? loanId, required int amount, required DateTime date,
    String? intoAccountId, required String person}) {
  s.put(
      Col.txns,
      Txn(newId(), 0, 0, '', false,
          type: TxnType.transfer,
          amount: amount,
          date: dayKey(date),
          toAccountId: intoAccountId,
          enteredBy: s.me,
          note: 'Returned by $person',
          lendingId: lendingId.isEmpty ? null : lendingId,
          loanId: loanId));
}

/// What a family member still owes for a card EMI taken for them:
/// EMIs billed so far minus what they've paid back.
int familyCardEmiOwed(Store s, CardEmi e, [CardCalc? cc]) {
  final billed = (cc ?? CardCalc(s)).emisPosted(e) * e.amount;
  final back = s.txns.where((t) => t.loanId == e.id).fold<int>(0, (a, t) => a + t.amount);
  return math.max(0, billed - back);
}

// ---------------- loans ----------------
class AmortRow {
  final String month;
  final int payment, interest, principal, balance;
  AmortRow(this.month, this.payment, this.interest, this.principal, this.balance);
}

class LoanStatus {
  final Loan loan;
  final int outstanding; // now
  final List<AmortRow> schedule; // remaining EMIs from next month
  final bool neverEnds; // EMI does not cover interest
  final int familyPaidByMe; // EMIs I paid (for loans taken for family)
  final int familyRepaid;
  LoanStatus(this.loan, this.outstanding, this.schedule, this.neverEnds, this.familyPaidByMe, this.familyRepaid);
  int get emisLeft => schedule.length;
  int get interestLeft => schedule.fold(0, (a, r) => a + r.interest);
  String? get payoffMonth => schedule.isEmpty ? null : schedule.last.month;
  int get familyOwes => math.max(0, familyPaidByMe - familyRepaid);
}

/// Month-by-month amortisation from [balance] (paise) at [rate]% a year.
List<AmortRow> amortise(int balance, double rate, int emi, DateTime firstMonth, {int maxMonths = 600}) {
  final r = rate / 1200;
  final out = <AmortRow>[];
  var bal = balance.toDouble();
  var m = monthStart(firstMonth);
  while (bal > 50 && out.length < maxMonths) {
    final interest = bal * r;
    if (emi <= interest + 0.5) return out..clear();
    final pay = math.min(emi.toDouble(), bal + interest);
    final principal = pay - interest;
    bal -= principal;
    out.add(AmortRow(monthKey(m), pay.round(), interest.round(), principal.round(), math.max(0, bal.round())));
    m = DateTime(m.year, m.month + 1);
  }
  return out;
}

LoanStatus loanStatus(Store s, Loan l, [DateTime? now]) {
  final today0 = dayOnly(now ?? DateTime.now());
  var bal = l.outstanding.toDouble();
  final r = l.rate / 1200;
  final paid = s.txns
      .where((t) => t.recurringId != null && t.recurringId == l.recurringId && t.occurrence != null)
      .toList()
    ..sort((a, b) => a.occurrence!.compareTo(b.occurrence!));
  for (final t in paid) {
    if (t.occurrence!.compareTo(l.outstandingAsOf) <= 0) continue;
    final interest = bal * r;
    bal = math.max(0, bal - (t.amount - interest));
  }
  final current = bal.round();
  // next EMI month: current month if this month's EMI is not paid yet
  final cm = monthKey(today0);
  final paidThisMonth = paid.any((t) => t.occurrence == cm) || l.outstandingAsOf.compareTo(cm) >= 0;
  final first = paidThisMonth ? addMonths(monthStart(today0), 1) : monthStart(today0);
  final sched = current > 0 ? amortise(current, l.rate, l.emi, first) : <AmortRow>[];
  final never = current > 0 && sched.isEmpty;
  final famPaid = l.forPerson == null ? 0 : paid.fold<int>(0, (a, t) => a + t.amount);
  final famRepaid = s.txns.where((t) => t.loanId == l.id).fold<int>(0, (a, t) => a + t.amount);
  return LoanStatus(l, current, sched, never, famPaid, famRepaid);
}

// ---------------- projection ----------------
class ProjectionPoint {
  final int year; // 0..20
  final int value; // paise
  final int invested; // money put in (start value + SIPs)
  ProjectionPoint(this.year, this.value, this.invested);
}

double rateFor(SharedSettings st, String type) => switch (type) {
      'equity' => st.returnEquity,
      'hybrid' => st.returnHybrid,
      'debt' => st.returnDebt,
      _ => 0,
    };

/// Future value with monthly compounding and a monthly contribution.
double futureValue(double start, double monthly, double annualRate, int months) {
  final r = annualRate / 1200;
  if (r == 0) return start + monthly * months;
  final g = math.pow(1 + r, months);
  return start * g + monthly * (g - 1) / r;
}

/// 20-year projection of investments and FD/RD/chit-type assets, assuming no
/// withdrawals and SIPs continuing.
List<ProjectionPoint> projection(Store s, {int years = 20}) {
  final st = s.settings;
  final out = <ProjectionPoint>[];
  for (var y = 0; y <= years; y++) {
    var v = 0.0, inv = 0.0;
    for (final i in s.investments) {
      v += futureValue(i.currentValue.toDouble(), i.sip.toDouble(), rateFor(st, i.type), y * 12);
      inv += i.currentValue + i.sip * 12.0 * y;
    }
    for (final a in s.assets) {
      if (a.rate <= 0 && a.monthly <= 0) continue;
      v += futureValue(a.value.toDouble(), a.monthly.toDouble(), a.rate, y * 12);
      inv += a.value + a.monthly * 12.0 * y;
    }
    out.add(ProjectionPoint(y, v.round(), inv.round()));
  }
  return out;
}

// ---------------- net worth ----------------
class NetWorth {
  final int cash; // bank + cash + wallet balances
  final int cardDues;
  final int assets;
  final int investments;
  final int receivable; // lent + family loans owed back
  final int loans;
  NetWorth(this.cash, this.cardDues, this.assets, this.investments, this.receivable, this.loans);
  int get total => cash + assets + investments + receivable - cardDues - loans;
}

NetWorth netWorth(Store s) {
  final c = Calc(s);
  var cash = 0, dues = 0;
  for (final a in s.accounts.where((a) => !a.archived)) {
    final b = c.balance(a);
    if (a.type == AccountType.card) {
      if (b < 0) dues += -b;
    } else {
      cash += b;
    }
  }
  final assets = s.assets.fold<int>(0, (x, a) => x + a.value);
  final cc = CardCalc(s);
  final cardFamily = s.cardEmis.where((e) => e.forPerson != null).fold<int>(0, (x, e) => x + familyCardEmiOwed(s, e, cc));
  final inv = s.investments.fold<int>(0, (x, i) => x + i.currentValue);
  var recv = s.lendings.fold<int>(0, (x, l) => x + lendingStatus(s, l).outstanding) + cardFamily;
  var loans = 0;
  for (final l in s.loans) {
    final st = loanStatus(s, l);
    loans += st.outstanding;
    recv += st.familyOwes;
  }
  return NetWorth(cash, dues, assets, inv, recv, loans);
}

// ---------------- 12-month cash flow ----------------
class CashFlowMonth {
  final DateTime month;
  final int opening, income, recurring, emis, budgets, events, closing;
  CashFlowMonth(this.month, this.opening, this.income, this.recurring, this.emis, this.budgets, this.events,
      this.closing);
  int get outflow => recurring + emis + budgets + events;
}

List<CashFlowMonth> cashFlow(Store s, {int months = 12, DateTime? now}) {
  final c = Calc(s, now);
  final today0 = c.now;
  final loanRecurring = {for (final l in s.loans) if (l.recurringId != null) l.recurringId!};
  final nw = netWorth(s);
  var opening = nw.cash - nw.cardDues;
  final out = <CashFlowMonth>[];
  for (var i = 0; i < months; i++) {
    final m = DateTime(today0.year, today0.month + i);
    final r = DateRange.month(m);
    final isCurrent = i == 0;
    var income = 0, rec = 0, emis = 0, events = 0;
    for (final o in c.allOccurrences(r)) {
      if (isCurrent && o.paid) continue; // already in the balance
      if (o.rule.fundId != null) continue; // paid from a savings pot
      if (o.rule.direction == CatKind.income) {
        income += o.rule.amount;
      } else if (loanRecurring.contains(o.rule.id)) {
        emis += o.rule.amount;
      } else {
        rec += o.rule.amount;
      }
    }
    for (final e in s.cardEmis) {
      final start = parseMonthKey(e.startMonth);
      final k = monthsBetween(start, m);
      if (k >= 0 && k < e.months && !(isCurrent && s.txns.any((t) => t.id == 'emi_${e.id}_${monthKey(m)}' && !c.isPlanned(t)))) {
        emis += e.amount;
      }
    }
    for (final e in s.events.where((e) => e.month == monthKey(m))) {
      if (e.paidFromAssetId != null) continue;
      if (e.direction == CatKind.income) {
        income += e.amount;
      } else {
        events += e.amount;
      }
    }
    for (final t in s.txns.where((t) => r.contains(parseDayKey(t.date)) && c.isPlanned(t) && t.cardEmiId == null)) {
      if (t.type == TxnType.expense) events += t.amount;
      if (t.type == TxnType.income) income += t.amount;
    }
    var budgets = c.totalBudget(m);
    if (isCurrent) {
      final spent = c.budgetRows(m).fold<int>(0, (a, b) => a + (b.budget == null ? 0 : math.min(b.spent, b.budget!)));
      budgets = math.max(0, budgets - spent);
    }
    final closing = opening + income - rec - emis - budgets - events;
    out.add(CashFlowMonth(m, opening, income, rec, emis, budgets, events, closing));
    opening = closing;
  }
  return out;
}

// ---------------- low balance ----------------
class LowBalance {
  final Account account;
  final DateTime date;
  final String payment;
  final int shortBy;
  LowBalance(this.account, this.date, this.payment, this.shortBy);
}

/// For each bank/cash account, walks the unpaid payments due from it in the
/// next [days] and reports the first one it can't cover.
List<LowBalance> lowBalances(Store s, {int days = 30, DateTime? now}) {
  final c = Calc(s, now);
  final out = <LowBalance>[];
  final ups = c.upcoming(days, overdueFrom: c.now);
  final cards = CardCalc(s, c.now);
  for (final a in s.accounts.where((a) => !a.archived && a.type != AccountType.card)) {
    var bal = c.balance(a);
    for (final u in ups) {
      final acc = u.occurrence?.rule.accountId ?? u.planned?.accountId;
      if (acc != a.id) continue;
      bal += u.income ? u.amount : -u.amount;
      if (bal < 0) {
        out.add(LowBalance(a, u.date, u.title, -bal));
        break;
      }
    }
  }
  // card bills are paid from the card owner's first bank account by default
  for (final card in s.accounts.where((a) => a.type == AccountType.card && !a.archived)) {
    final st = cards.billStatus(card);
    if (st.remaining <= 0) continue;
    if (st.statement.cycle.due.isBefore(c.now) || st.statement.cycle.due.difference(c.now).inDays > days) continue;
    final bank = s.accounts.where((a) => a.type == AccountType.bank && !a.archived && a.ownerId == card.ownerId);
    if (bank.isEmpty) continue;
    final b = c.balance(bank.first);
    if (b < st.remaining) {
      out.add(LowBalance(bank.first, st.statement.cycle.due, '${card.name} bill', st.remaining - b));
    }
  }
  return out;
}
