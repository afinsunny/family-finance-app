import 'package:family_finance/core/fuzzy.dart';
import 'package:family_finance/ui/widgets/category_picker.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  final cats = bareStore().categories;

  test('case-insensitive and plural duplicates are caught', () {
    expect(findDuplicate(cats, 'groceries')?.id, 'c_groceries');
    expect(findDuplicate(cats, 'Medicine')?.id, 'c_health_medicines');
    expect(findDuplicate(cats, 'fruits and vegetables')?.id, 'c_groc_fruitveg');
    expect(findDuplicate(cats, 'Grocerys')?.id, 'c_groceries');
  });

  test('genuinely new names are not flagged', () {
    expect(findDuplicate(cats, 'Pet food'), isNull);
    expect(findDuplicate(cats, 'Haircut'), isNull);
  });

  test('search ranks prefix matches first', () {
    final r = searchCategories(cats, 'med');
    expect(r.first.$1.name, anyOf('Medicines', 'Self medical insurance', 'Parents medical insurance'));
    expect(r.map((e) => e.$1.id), contains('c_health_medicines'));
    expect(searchCategories(cats, 'fuel').first.$1.id, 'c_veh_fuel');
  });

  test('similarity basics', () {
    expect(nameSimilarity('Milk & Eggs', 'milk and egg'), greaterThan(0.95));
    expect(levenshtein('kitten', 'sitting'), 3);
  });
}
