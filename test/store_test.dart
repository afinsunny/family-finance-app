import 'package:family_finance/data/store.dart';
import 'package:family_finance/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  test('merging categories moves entries, budgets, recurring and subcategories', () {
    final s = bareStore();
    s.put(Col.txns, expense('t1', 100, '2026-12-01', 'c_groc_snacks'));
    s.put(Col.budgets, Budget('b', 0, 0, '', false, categoryId: 'c_groc_snacks', amount: 500));
    s.put(Col.budgets, Budget('b2', 0, 0, '', false, categoryId: 'c_groc_general', amount: 1000));
    s.put(Col.recurring, Recurring('r', 0, 0, '', false, name: 'x', amount: 1, startMonth: '2026-12', categoryId: 'c_groc_snacks'));
    s.mergeCategory('c_groc_snacks', 'c_groc_general');
    expect(s.txns.single.categoryId, 'c_groc_general');
    expect(s.recurring.single.categoryId, 'c_groc_general');
    expect(s.budgets.single.amount, 1500); // added together, not lost
    expect(s.category('c_groc_snacks')!.id, 'c_groc_general'); // old id resolves
    expect(s.categories.any((c) => c.id == 'c_groc_snacks'), isFalse);
  });

  test('merging a main category into another moves its subcategories under it', () {
    final s = bareStore();
    s.mergeCategory('c_food', 'c_groceries');
    expect(s.category('c_food_outside')!.parentId, 'c_groceries');
  });

  test('merging a main category into its own subcategory keeps a two-level tree', () {
    final s = bareStore();
    s.mergeCategory('c_vehicle', 'c_veh_fuel');
    final fuel = s.category('c_veh_fuel')!;
    expect(fuel.parentId, isNull);
    expect(s.category('c_veh_emi')!.parentId, 'c_veh_fuel');
  });

  test('every write stamps updatedAt/updatedBy and counts as pending', () {
    final s = bareStore(device: 'phone1');
    final before = s.device.pendingChanges;
    final c = Category(newId(), 0, 0, '', false, name: 'Pets');
    s.put(Col.categories, c);
    final j = s.data.col(Col.categories)[c.id]!;
    expect(j['updatedBy'], 'p_afin@phone1');
    expect(j['updatedAt'], greaterThan(0));
    expect(s.device.pendingChanges, before + 1);
  });
}
