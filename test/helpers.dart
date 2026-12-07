import 'package:family_finance/data/app_data.dart';
import 'package:family_finance/data/seed.dart';
import 'package:family_finance/data/store.dart';
import 'package:family_finance/models/models.dart';

/// A store with only people, accounts and categories from the seed
/// (no budgets, recurring or history) so tests control every number.
Store bareStore({String person = pAfin, String device = 'dev-a'}) {
  final seed = buildSeed();
  final d = AppData();
  for (final c in [Col.people, Col.accounts, Col.categories, Col.settings]) {
    d.cols[c] = seed.col(c);
  }
  d.clock = seed.clock;
  return Store.memory(data: d, personId: person, deviceId: device);
}

Txn expense(String id, int rupees, String date, String cat,
        {String? acc = accAfinBank, String by = pAfin, String? rec, String? occ}) =>
    Txn(id, 0, 0, '', false,
        type: TxnType.expense,
        amount: rupees * 100,
        date: date,
        categoryId: cat,
        accountId: acc,
        enteredBy: by,
        recurringId: rec,
        occurrence: occ);

Txn income(String id, int rupees, String date, {String acc = accAfinBank, String cat = 'c_inc_salary_afin'}) =>
    Txn(id, 0, 0, '', false,
        type: TxnType.income, amount: rupees * 100, date: date, categoryId: cat, accountId: acc, enteredBy: pAfin);
