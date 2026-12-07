import '../core/dates.dart';
import '../data/store.dart';
import '../models/models.dart';

const cardEmiCategory = 'c_loan_card_emi';
const cardFeeCategory = 'c_card_fees';

/// One billing cycle of a credit card.
class CardCycle {
  final DateTime start; // day after the previous statement date
  final DateTime end; // statement date
  final DateTime due;
  CardCycle(this.start, this.end, this.due);
}

class CardStatement {
  final CardCycle cycle;
  final int spends; // normal expenses (minus refunds)
  final int emis;
  final int fees;
  final Map<String, int> byCategory; // spends by category id
  final List<Txn> entries;
  CardStatement(this.cycle, this.spends, this.emis, this.fees, this.byCategory, this.entries);
  int get total => spends + emis + fees;
}

class CardBillStatus {
  final CardStatement statement; // last closed cycle
  final int billed; // amount owed at the statement date
  final int paid; // paid since the statement date
  CardBillStatus(this.statement, this.billed, this.paid);
  int get remaining => (billed - paid) < 0 ? 0 : billed - paid;
  bool get isPaid => remaining == 0;
}

DateTime _onDay(int year, int month, int day) {
  final m = DateTime(year, month);
  return DateTime(m.year, m.month, day.clamp(1, daysInMonth(m)));
}

class CardCalc {
  final Store s;
  final DateTime now;
  CardCalc(this.s, [DateTime? now]) : now = dayOnly(now ?? DateTime.now());

  int statementDay(Account c) => c.billDay ?? 31;

  DateTime dueFor(Account c, DateTime statementDate) {
    final dd = c.dueDay;
    if (dd == null) return statementDate.add(const Duration(days: 20));
    final same = _onDay(statementDate.year, statementDate.month, dd);
    if (same.isAfter(statementDate)) return same;
    return _onDay(statementDate.year, statementDate.month + 1, dd);
  }

  /// The cycle that contains [d].
  CardCycle cycleFor(Account c, DateTime d) {
    final x = dayOnly(d);
    var end = _onDay(x.year, x.month, statementDay(c));
    if (x.isAfter(end)) end = _onDay(x.year, x.month + 1, statementDay(c));
    final prevEnd = _onDay(end.year, end.month - 1, statementDay(c));
    return CardCycle(prevEnd.add(const Duration(days: 1)), end, dueFor(c, end));
  }

  CardCycle currentCycle(Account c) => cycleFor(c, now);
  CardCycle lastClosedCycle(Account c) => cycleFor(c, currentCycle(c).start.subtract(const Duration(days: 1)));

  CardStatement statement(Account c, CardCycle cy) {
    var spends = 0, emis = 0, fees = 0;
    final byCat = <String, int>{};
    final entries = <Txn>[];
    for (final t in s.txns) {
      if (t.accountId != c.id) continue;
      final d = parseDayKey(t.date);
      if (d.isBefore(cy.start) || d.isAfter(cy.end)) continue;
      if (t.type == TxnType.expense) {
        entries.add(t);
        final cat = s.category(t.categoryId)?.id;
        if (t.cardEmiId != null) {
          emis += t.amount;
        } else if (cat == cardFeeCategory) {
          fees += t.amount;
        } else {
          spends += t.amount;
          final k = cat ?? '_none';
          byCat[k] = (byCat[k] ?? 0) + t.amount;
        }
      } else if (t.type == TxnType.income) {
        // refund / cashback onto the card
        entries.add(t);
        spends -= t.amount;
      }
    }
    entries.sort((a, b) => b.date.compareTo(a.date));
    return CardStatement(cy, spends, emis, fees, byCat, entries);
  }

  /// Card balance at a date (negative = owed), using the card's opening balance.
  int balanceAt(Account c, DateTime d) {
    final open = parseDayKey(c.openingDate);
    var b = c.openingBalance;
    for (final t in s.txns) {
      final td = parseDayKey(t.date);
      if (td.isBefore(open) || td.isAfter(d)) continue;
      if (t.type == TxnType.expense && t.accountId == c.id) b -= t.amount;
      if (t.type == TxnType.income && t.accountId == c.id) b += t.amount;
      if (t.type == TxnType.transfer) {
        if (t.accountId == c.id) b -= t.amount;
        if (t.toAccountId == c.id) b += t.amount;
      }
    }
    return b;
  }

  int paymentsBetween(Account c, DateTime fromExclusive, DateTime toInclusive) {
    var p = 0;
    for (final t in s.txns) {
      if (t.type != TxnType.transfer || t.toAccountId != c.id) continue;
      final d = parseDayKey(t.date);
      if (d.isAfter(fromExclusive) && !d.isAfter(toInclusive)) p += t.amount;
    }
    return p;
  }

  /// Last statement: what was owed at the statement date and what has been paid since.
  CardBillStatus billStatus(Account c) {
    final cy = lastClosedCycle(c);
    final st = statement(c, cy);
    final owed = -balanceAt(c, cy.end);
    final billed = owed > 0 ? owed : 0;
    final paid = paymentsBetween(c, cy.end, now);
    return CardBillStatus(st, billed, paid);
  }

  /// Number of EMIs of [e] billed up to and including the current cycle.
  int emisPosted(CardEmi e) {
    final start = parseMonthKey(e.startMonth);
    final passed = monthsBetween(start, now) + 1;
    return passed.clamp(0, e.months);
  }

  int emisRemaining(CardEmi e) => e.months - emisPosted(e);
}

/// Makes sure every card EMI has exactly one charge per month on its card,
/// from its start month up to the current month. Ids are deterministic
/// (`emi_<id>_<yyyy-MM>`) so both phones produce the same records.
void syncCardEmis(Store s, [DateTime? now]) {
  final today0 = dayOnly(now ?? DateTime.now());
  final cc = CardCalc(s, today0);
  final want = <String, Txn>{};
  for (final e in s.cardEmis) {
    final card = s.account(e.cardId);
    if (card == null) continue;
    final start = parseMonthKey(e.startMonth);
    for (var i = 0; i < e.months; i++) {
      final m = DateTime(start.year, start.month + i);
      if (m.isAfter(monthStart(today0))) break;
      final date = _onDay(m.year, m.month, cc.statementDay(card));
      final mk = monthKey(m);
      final id = 'emi_${e.id}_$mk';
      want[id] = Txn(id, 0, 0, '', false,
          type: TxnType.expense,
          amount: e.amount,
          date: dayKey(date),
          categoryId: cardEmiCategory,
          accountId: card.id,
          enteredBy: s.me,
          note: 'EMI: ${e.name} (${i + 1}/${e.months})',
          cardEmiId: e.id,
          occurrence: mk);
    }
  }
  final batch = <(String, Rec)>[];
  final existing = {for (final t in s.txns.where((t) => t.cardEmiId != null)) t.id: t};
  want.forEach((id, t) {
    final cur = existing[id];
    if (cur == null ||
        cur.amount != t.amount ||
        cur.date != t.date ||
        cur.accountId != t.accountId ||
        cur.note != t.note) {
      if (cur != null) {
        t.createdAt = cur.createdAt;
        t.enteredBy = cur.enteredBy;
      }
      batch.add((Col.txns, t));
    }
  });
  final stale = existing.keys.where((id) => !want.containsKey(id)).toList();
  if (batch.isNotEmpty) s.putAll(batch);
  if (stale.isNotEmpty) s.removeMany(Col.txns, stale);
}
