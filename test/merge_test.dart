import 'package:family_finance/data/app_data.dart';
import 'package:family_finance/data/merge.dart';
import 'package:family_finance/data/seed.dart';
import 'package:family_finance/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

AppData copyOf(AppData d) => AppData.fromJson(d.toJson());

void main() {
  test('both phones add expenses at the same time: none lost', () {
    final a = bareStore(device: 'A');
    final b = bareStore(person: pNeethu, device: 'B');
    a.put(Col.txns, expense('a1', 100, '2026-12-07', 'c_others'));
    a.put(Col.txns, expense('a2', 200, '2026-12-07', 'c_others'));
    b.put(Col.txns, expense('b1', 300, '2026-12-07', 'c_others', by: pNeethu));
    a.mergeIncoming(copyOf(b.data));
    b.mergeIncoming(copyOf(a.data));
    for (final s in [a, b]) {
      expect(s.txns.map((t) => t.id).toSet(), {'a1', 'a2', 'b1'});
    }
  });

  test('same record edited on both phones: newest edit wins on both', () {
    final a = bareStore(device: 'A');
    final b = bareStore(device: 'B');
    a.put(Col.txns, expense('x', 100, '2026-12-07', 'c_others'));
    b.mergeIncoming(copyOf(a.data));
    final ax = a.txns.single..amount = 11100;
    a.data.clock = 1000; // A's edit is older
    a.put(Col.txns, ax);
    final bx = b.txns.single..amount = 22200;
    b.data.clock = 5000000000000;
    b.put(Col.txns, bx);
    a.mergeIncoming(copyOf(b.data));
    b.mergeIncoming(copyOf(a.data));
    expect(a.txns.single.amount, 22200);
    expect(b.txns.single.amount, 22200);
  });

  test('delete on one phone, older edit on the other: delete wins', () {
    final a = bareStore(device: 'A');
    final b = bareStore(device: 'B');
    a.put(Col.txns, expense('x', 100, '2026-12-07', 'c_others'));
    b.mergeIncoming(copyOf(a.data));
    final bx = b.txns.single..note = 'edited';
    b.put(Col.txns, bx);
    a.data.clock = b.data.clock + 10; // delete happens after the edit
    a.remove(Col.txns, 'x');
    b.mergeIncoming(copyOf(a.data));
    a.mergeIncoming(copyOf(b.data));
    expect(a.txns, isEmpty);
    expect(b.txns, isEmpty);
  });

  test('edit after delete brings the record back (newest wins)', () {
    final a = bareStore(device: 'A');
    final b = bareStore(device: 'B');
    a.put(Col.txns, expense('x', 100, '2026-12-07', 'c_others'));
    b.mergeIncoming(copyOf(a.data));
    a.remove(Col.txns, 'x');
    b.data.clock = a.data.clock + 10;
    final bx = b.txns.single..note = 'keep me';
    b.put(Col.txns, bx);
    a.mergeIncoming(copyOf(b.data));
    expect(a.txns.single.note, 'keep me');
  });

  test('phone with a slow clock still stamps after what it has seen', () {
    final a = bareStore(device: 'A');
    a.data.clock = DateTime(2030).millisecondsSinceEpoch; // saw a record from "the future"
    a.put(Col.txns, expense('x', 1, '2026-12-07', 'c_others'));
    expect(a.data.col(Col.txns)['x']!['updatedAt'], greaterThan(DateTime(2030).millisecondsSinceEpoch));
  });

  test('exact tie is resolved the same way on both sides', () {
    final base = {'id': 'x', 'createdAt': 1, 'updatedAt': 100, 'deleted': false, 'type': 'expense', 'amount': 1, 'date': '2026-12-01', 'enteredBy': pAfin};
    final l = AppData()..col(Col.txns)['x'] = {...base, 'updatedBy': 'A', 'amount': 111};
    final r = AppData()..col(Col.txns)['x'] = {...base, 'updatedBy': 'B', 'amount': 222};
    expect(mergeData(l, r).data.col(Col.txns)['x']!['amount'], 222);
    expect(mergeData(r, l).data.col(Col.txns)['x']!['amount'], 222);
  });

  test('merge is idempotent and keeps unknown collections and fields', () {
    final a = bareStore(device: 'A');
    final other = copyOf(a.data);
    other.col('futureThing')['f1'] = {'id': 'f1', 'updatedAt': 5, 'newField': 42};
    other.col(Col.categories)['c_others']!['futureField'] = 'x';
    other.col(Col.categories)['c_others']!['updatedAt'] = 999999999999999;
    final r1 = mergeData(a.data, other);
    final r2 = mergeData(r1.data, other);
    expect(r2.changed, 0);
    expect(r1.data.col('futureThing')['f1']!['newField'], 42);
    expect(r1.data.col(Col.categories)['c_others']!['futureField'], 'x');
  });

  test('two phones that seed separately see no duplicates', () {
    final a = buildSeed(), b = buildSeed();
    final r = mergeData(a, b);
    expect(r.changed, 0);
    expect(r.data.recordCount, a.recordCount);
  });
}
