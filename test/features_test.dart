import 'dart:convert';

import 'package:family_finance/core/dates.dart';
import 'package:family_finance/data/app_data.dart';
import 'package:family_finance/data/backup.dart';
import 'package:family_finance/data/migrate.dart';
import 'package:family_finance/data/seed.dart';
import 'package:family_finance/data/store.dart';
import 'package:family_finance/logic/bill_parser.dart';
import 'package:family_finance/logic/calc.dart';
import 'package:family_finance/logic/cards.dart';
import 'package:family_finance/logic/notifications.dart';
import 'package:family_finance/logic/wealth.dart';
import 'package:family_finance/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

final now = DateTime(2026, 12, 7);

/// Bank opens with ₹1,00,000 on 1-Jan-2026; card: statement on the 20th, due on the 5th.
Store setup() {
  final s = bareStore();
  for (final a in s.accounts) {
    a.openingDate = '2026-01-01';
    if (a.id == accAfinBank) a.openingBalance = 100000 * 100;
    if (a.id == accCard) {
      a
        ..billDay = 20
        ..dueDay = 5
        ..creditLimit = 200000 * 100;
    }
    s.put(Col.accounts, a);
  }
  return s;
}

Txn transfer(String id, int rupees, String date, String from, String to) => Txn(id, 0, 0, '', false,
    type: TxnType.transfer, amount: rupees * 100, date: date, accountId: from, toAccountId: to, enteredBy: pAfin);

void main() {
  group('balances', () {
    test('card spends do not touch the bank; paying the bill does', () {
      final s = setup();
      s.putAll([
        (Col.txns, expense('t1', 2000, '2026-12-01', 'c_groc_general', acc: accCard)),
        (Col.txns, expense('t2', 500, '2026-12-02', 'c_groc_general')),
      ]);
      final c = Calc(s, now);
      expect(c.balance(s.account(accAfinBank)!), (100000 - 500) * 100);
      expect(c.balance(s.account(accCard)!), -2000 * 100);
      s.put(Col.txns, transfer('p1', 2000, '2026-12-05', accAfinBank, accCard));
      final c2 = Calc(s, now);
      expect(c2.balance(s.account(accAfinBank)!), (100000 - 2500) * 100);
      expect(c2.balance(s.account(accCard)!), 0);
    });

    test('Indian grouping for the summary cards', () {
      final s = setup();
      s.put(Col.txns, income('i1', 1234567, '2026-12-01'));
      expect(Calc(s, now).incomeTotal(DateRange.month(now)), 1234567 * 100);
    });
  });

  group('card bill', () {
    test('bill = daily spending + EMIs, and pay bill clears it', () {
      final s = setup();
      s.putAll([
        (Col.txns, expense('a', 3000, '2026-11-25', 'c_groc_general', acc: accCard)),
        (Col.txns, expense('b', 1500, '2026-12-03', 'c_food_outside', acc: accCard)),
        (Col.txns, expense('next', 999, '2026-12-25', 'c_food_outside', acc: accCard)), // next cycle
        (Col.cardEmis, CardEmi('e1', 0, 0, '', false, cardId: accCard, name: 'Phone', amount: 2500 * 100, startMonth: '2026-11', months: 6)),
      ]);
      syncCardEmis(s, now);
      final cc = CardCalc(s, DateTime(2026, 12, 22));
      final card = s.account(accCard)!;
      final st = cc.billStatus(card);
      // cycle 21-Nov..20-Dec: spends 4500, EMI posted on 20-Dec (Dec)
      expect(st.statement.spends, 4500 * 100);
      expect(st.statement.emis, 2500 * 100);
      expect(st.statement.cycle.due, DateTime(2027, 1, 5));
      // Nov EMI (posted 20-Nov) belongs to the previous cycle, so it's owed too
      expect(st.billed, (4500 + 2500 + 2500) * 100);
      expect(cc.emisPosted(s.cardEmis.first), 2);
      expect(cc.emisRemaining(s.cardEmis.first), 4);

      s.put(Col.txns, transfer('pay', 9500, '2026-12-23', accAfinBank, accCard));
      final after = CardCalc(s, DateTime(2026, 12, 23)).billStatus(card);
      expect(after.isPaid, isTrue);
    });

    test('EMI posting is idempotent across phones (same ids)', () {
      final a = setup();
      a.put(Col.cardEmis, CardEmi('e1', 0, 0, '', false, cardId: accCard, name: 'TV', amount: 1000 * 100, startMonth: '2026-10', months: 3));
      syncCardEmis(a, now);
      final ids = a.txns.where((t) => t.cardEmiId == 'e1').map((t) => t.id).toSet();
      expect(ids, {'emi_e1_2026-10', 'emi_e1_2026-11', 'emi_e1_2026-12'});
      final v = a.version;
      syncCardEmis(a, now);
      expect(a.version, v, reason: 'second run changes nothing');
    });
  });

  group('migration', () {
    test('format 1 data gains new collections and seed categories, keeps entries', () {
      final src = bareStore().data;
      src.cols.remove(Col.cardEmis);
      src.col(Col.categories).remove('c_loan_card_emi');
      src.col(Col.txns)['x'] = expense('x', 10, '2026-05-01', 'c_groc_general').toJson()
        ..addAll({'updatedAt': 5, 'updatedBy': 'p_afin@old'});
      final old = src.toJson()..remove('format');
      final d = AppData.fromJson(jsonDecode(jsonEncode(old)) as Map<String, dynamic>);
      expect(d.format, 1);
      final m = migrate(d);
      expect(m.format, AppData.formatVersion);
      expect(m.cols.containsKey(Col.cardEmis), isTrue);
      expect(m.col(Col.categories).containsKey('c_loan_card_emi'), isTrue);
      expect(m.col(Col.txns)['x']!['amount'], 1000);
    });
  });

  group('sync merge after update', () {
    test('two phones edit different things offline and both survive', () {
      final a = setup();
      final b = Store.memory(data: AppData.fromJson(jsonDecode(jsonEncode(a.data.toJson()))), personId: pNeethu, deviceId: 'dev-b');
      a.put(Col.txns, expense('fromA', 100, '2026-12-01', 'c_groc_general'));
      b.put(Col.lendings, Lending('l1', 0, 0, '', false, person: 'Sujin', amount: 5000 * 100, date: '2026-12-01'));
      a.mergeIncoming(AppData.fromJson(jsonDecode(jsonEncode(b.data.toJson()))));
      b.mergeIncoming(AppData.fromJson(jsonDecode(jsonEncode(a.data.toJson()))));
      expect(a.lendings.single.person, 'Sujin');
      expect(b.txns.any((t) => t.id == 'fromA'), isTrue);
      expect(jsonDecode(jsonEncode(a.data.cols)), equals(jsonDecode(jsonEncode(b.data.cols))));
    });
  });

  group('wealth', () {
    test('lending repayments and projection', () {
      final s = setup();
      final l = Lending('l1', 0, 0, '', false, person: 'Sujin', amount: 10000 * 100, date: '2026-11-01', accountId: accAfinBank);
      saveLending(s, l);
      addRepayment(s, lendingId: 'l1', amount: 4000 * 100, date: DateTime(2026, 12, 1), intoAccountId: accAfinBank, person: 'Sujin');
      final st = lendingStatus(s, s.lendings.single);
      expect(st.outstanding, 6000 * 100);
      expect(Calc(s, now).balance(s.account(accAfinBank)!), (100000 - 10000 + 4000) * 100);

      s.put(Col.investments, Investment('i1', 0, 0, '', false, name: 'Index', type: 'equity', currentValue: 100000 * 100));
      final p = projection(s);
      expect(p.first.value, 100000 * 100);
      expect(p[20].value / 100, closeTo(100000 * 10.9, 100000 * 0.2)); // 12% monthly-compounded ≈ 10.9x
    });

    test('loan amortisation finishes', () {
      final rows = amortise(1000000 * 100, 9, 20000 * 100, DateTime(2027, 1));
      expect(rows.isNotEmpty, isTrue);
      expect(rows.last.balance, 0);
      expect(rows.length, inInclusiveRange(60, 64));
    });
  });

  group('bill scanning', () {
    const text = 'ABC SUPERMARKET\nKochi\nDate: 05/12/2026  Bill No 123\nOnion 1kg  45.00\nMilk 500ml  2  56.00\n'
        'Surf Excel 1kg  210.00\nCGST 2.5%  5.00\nGrand Total  316.00\nCash  500.00';
    test('reads store, date, items and total', () {
      final b = parseBillText(text);
      expect(b.store, 'ABC SUPERMARKET');
      expect(b.date, DateTime(2026, 12, 5));
      expect(b.items.map((i) => i.name), ['Onion', 'Milk 500ml', 'Surf Excel']);
      expect(b.itemsTotal, 31100);
      expect(b.total, 31600);
    });

    test('learned rules beat keywords', () {
      final rules = [CategoryRule('r1', 0, 0, '', false, text: 'Surf Excel 1kg', categoryId: 'c_others')];
      expect(categorise('Onion 1kg', rules), 'c_groc_fruitveg');
      expect(categorise('Surf Excel 1kg', rules), 'c_others');
      expect(categorise('surf excel 1 kg', const []), 'c_house_items');
    });
  });

  group('backup & cleanup', () {
    test('export then import merges without duplicates', () {
      final s = setup();
      s.put(Col.txns, expense('t', 100, '2026-12-01', 'c_groc_general'));
      final json = exportBackupJson(s);
      final other = setup();
      expect(importBackup(other, json), contains('merged'));
      expect(other.txns.where((t) => t.id == 't').length, 1);
      expect(importBackup(other, json), contains('nothing new'));
    });

    test('old HTML planner backup brings in daily entries', () {
      final s = setup();
      final old = {
        'months': {
          '2026-10': {
            'items': [
              {'id': 'g', 'name': 'Grocery', 'subs': [{'id': 'veg', 'name': 'Fruits & Vegetables'}]},
              {'id': 'p', 'name': 'Pet care'},
            ],
            'tx': [
              {'id': 'x1', 'cat': 'veg', 'amt': 250, 'mem': 'Wife', 'd': '2026-10-03', 'note': 'market'},
              {'id': 'x2', 'cat': 'p', 'amt': 600, 'mem': 'Afin', 'd': '2026-10-04'},
            ],
          },
        },
      };
      final msg = importBackup(s, jsonEncode(old));
      expect(msg, contains('Imported 2'));
      final t1 = s.txns.firstWhere((t) => t.id == 'old_x1');
      expect(t1.categoryId, 'c_groc_fruitveg');
      expect(t1.enteredBy, pNeethu);
      expect(s.category(s.txns.firstWhere((t) => t.id == 'old_x2').categoryId)!.name, 'Pet care');
      importBackup(s, jsonEncode(old));
      expect(s.txns.where((t) => t.id.startsWith('old_')).length, 2);
    });

    test('cleanup keeps every balance the same', () {
      final s = setup();
      s.putAll([
        (Col.txns, expense('o1', 700, '2026-02-01', 'c_groc_general')),
        (Col.txns, expense('o2', 300, '2026-03-01', 'c_groc_general', acc: accCard)),
        (Col.txns, expense('n1', 50, '2026-12-01', 'c_groc_general')),
      ]);
      final before = {for (final a in s.accounts) a.id: Calc(s, now).balance(a)};
      final removed = cleanupBefore(s, DateTime(2026, 6, 1), now: now);
      expect(removed, 2);
      for (final a in s.accounts) {
        expect(Calc(s, now).balance(a), before[a.id], reason: a.name);
      }
    });
  });

  test('reminders: card due 3 days before and on the day', () {
    final s = setup();
    s.put(Col.txns, expense('c', 1000, '2026-12-01', 'c_groc_general', acc: accCard));
    final r = plannedReminders(s, now: DateTime(2026, 12, 21));
    final titles = r.map((x) => '${x.at.month}-${x.at.day} ${x.title}').toList();
    expect(titles, contains('1-2 Credit card bill due in 3 days'));
    expect(titles, contains('1-5 Credit card bill due today'));
  });
}
