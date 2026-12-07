import '../core/dates.dart';
import '../models/models.dart';
import 'app_data.dart';

/// Seed data taken from the old family-budget.html app.
/// Ids are fixed so that two phones that seed independently produce the same
/// records (sync then sees no duplicates). Stamps are 1 so any real edit wins.
const _t = 1;
const _by = 'seed';

const pAfin = 'p_afin';
const pNeethu = 'p_neethu';

const accAfinBank = 'a_afin_bank';
const accNeethuBank = 'a_neethu_bank';
const accCard = 'a_card';
const accCash = 'a_cash';

/// (id, name, icon, color, subs[(id, name, icon)])
const _expenseTree = <(String, String, String, int, List<(String, String, String)>)>[
  ('c_groceries', 'Groceries', 'basket', 0xFF10B981, [
    ('c_groc_general', 'General groceries', 'basket'),
    ('c_groc_fruitveg', 'Fruits & Vegetables', 'eco'),
    ('c_groc_milk', 'Milk & Eggs', 'egg'),
    ('c_groc_meat', 'Meat & Fish', 'set_meal'),
    ('c_groc_snacks', 'Snacks & Beverages', 'cookie'),
  ]),
  ('c_food', 'Food & Dining', 'restaurant', 0xFFF97316, [
    ('c_food_outside', 'Food from outside', 'delivery'),
  ]),
  ('c_shopping', 'Shopping', 'bag', 0xFFEC4899, [
    ('c_shop_clothes', 'Clothes', 'checkroom'),
    ('c_shop_electronics', 'Electronics', 'devices'),
  ]),
  ('c_household', 'Household', 'chair', 0xFF8B5CF6, [
    ('c_house_items', 'Household items', 'cleaning'),
    ('c_house_electricity', 'Electricity', 'bolt'),
    ('c_house_water', 'Water', 'water'),
    ('c_house_internet', 'Internet', 'wifi'),
    ('c_house_gas', 'Cooking gas', 'fire'),
  ]),
  ('c_health', 'Health', 'medical', 0xFFEF4444, [
    ('c_health_medicines', 'Medicines', 'medication'),
    ('c_health_doctor', 'Doctor & tests', 'doctor'),
  ]),
  ('c_vehicle', 'Vehicle', 'car', 0xFF06B6D4, [
    ('c_veh_emi', 'Car Loan EMI', 'payments'),
    ('c_veh_insurance', 'Car Insurance & Service', 'build'),
    ('c_veh_fuel', 'Fuel', 'fuel'),
  ]),
  ('c_home', 'Home', 'home', 0xFF4F46E5, [
    ('c_home_emi', 'Home Loan EMI', 'payments'),
    ('c_home_given', 'Given to home', 'family'),
  ]),
  ('c_loans', 'Loans & EMIs', 'card', 0xFF64748B, [
    ('c_loan_card', 'Loan taken on card', 'card'),
    ('c_loan_vipin', 'Vipin Loan EMI', 'payments'),
    ('c_loan_card_emi', 'Card EMI', 'card'),
    ('c_card_fees', 'Card fees & charges', 'receipt'),
  ]),
  ('c_savings', 'Savings & Investments', 'savings', 0xFF84CC16, [
    ('c_sav_mf', 'Mutual Fund SIP', 'trending'),
    ('c_sav_gold', 'Gold', 'diamond'),
    ('c_sav_rd', 'RD', 'bank'),
    ('c_sav_amma', 'Amma Chitti', 'groups'),
    ('c_sav_sukanya', 'Sukanya Samriddhi', 'child'),
    ('c_sav_nps', 'NPS', 'elderly'),
    ('c_sav_ulip', 'ULIP', 'shield'),
  ]),
  ('c_insurance', 'Insurance', 'shield', 0xFF14B8A6, [
    ('c_ins_term', 'Term insurance', 'shield'),
    ('c_ins_parents', 'Parents medical insurance', 'medical'),
    ('c_ins_self', 'Self medical insurance', 'medical'),
  ]),
  ('c_education', 'Education', 'school', 0xFFA855F7, [
    ('c_edu_aami', "Aami's school fees", 'school'),
  ]),
  ('c_gifts', 'Gifts & Family', 'gift', 0xFFF59E0B, []),
  ('c_others', 'Others', 'more', 0xFF94A3B8, []),
];

const _incomeCats = <(String, String, String, int)>[
  ('c_inc_salary_afin', 'Salary – Afin', 'work', 0xFF10B981),
  ('c_inc_salary_neethu', 'Salary – Neethu', 'work', 0xFF06B6D4),
  ('c_inc_other', 'In-hand / Other income', 'wallet', 0xFF84CC16),
  ('c_inc_interest', 'Interest', 'percent', 0xFF8B5CF6),
  ('c_inc_returned', 'Money returned', 'undo', 0xFFF59E0B),
];

/// Category that holds the old sheet's credit-card totals (archived: reports only).
const cOldCard = 'c_old_card';

/// Old app: credit-card budget ₹43,000 split by %.
/// (categoryId, rupees)
const _budgets = <(String, int)>[
  ('c_groc_general', 10750), // Grocery 25%
  ('c_groc_milk', 2580), // Milk & Eggs 6%
  ('c_groc_meat', 4300), // Meat & Chicken 10%
  ('c_food', 4300), // Food from outside 10%
  ('c_shopping', 5160), // Shopping 12%
  ('c_house_items', 3440), // Household items 8%
  ('c_loan_card', 6450), // Loan (taken on card) 15%
  ('c_home_given', 2580), // Given to home 6%
  ('c_others', 3440), // Others 8%
];

/// (id, name, direction, rupees, categoryId, everyMonths, startMonth, day, accountId)
const _recurring = <(String, String, CatKind, int, String, int, String, int, String?)>[
  ('r_home_loan', 'Home Loan EMI', CatKind.expense, 35806, 'c_home_emi', 1, '2026-01', 10, accAfinBank),
  ('r_car_loan', 'Car loan EMI', CatKind.expense, 35000, 'c_veh_emi', 1, '2026-01', 10, accAfinBank),
  ('r_mf', 'Mutual Fund SIP', CatKind.expense, 8000, 'c_sav_mf', 1, '2026-01', 5, accAfinBank),
  ('r_gold', 'Gold purchase', CatKind.expense, 100, 'c_sav_gold', 1, '2026-01', 5, accAfinBank),
  ('r_amma', 'Amma (Chitti)', CatKind.expense, 6000, 'c_sav_amma', 1, '2026-01', 5, accAfinBank),
  ('r_rd', 'RD (25K + 5K)', CatKind.expense, 35000, 'c_sav_rd', 1, '2026-01', 5, accAfinBank),
  ('r_sukanya', 'Sukanya Samriddhi', CatKind.expense, 0, 'c_sav_sukanya', 1, '2026-01', 5, accAfinBank),
  ('r_internet', 'Internet bill', CatKind.expense, 0, 'c_house_internet', 1, '2026-12', 5, accCard),
  ('r_vipin', 'Vipin Loan EMI', CatKind.expense, 0, 'c_loan_vipin', 1, '2026-12', 10, accAfinBank),
  ('r_electricity', 'Electricity bill', CatKind.expense, 1500, 'c_house_electricity', 2, '2026-12', 15, accAfinBank),
  ('r_water', 'Water bill', CatKind.expense, 600, 'c_house_water', 2, '2027-01', 15, accAfinBank),
  ('r_term', 'Term insurance', CatKind.expense, 21000, 'c_ins_term', 12, '2027-11', 10, accAfinBank),
  ('r_ulip', 'ULIP premium', CatKind.expense, 100000, 'c_sav_ulip', 12, '2027-01', 10, accAfinBank),
  ('r_nps', 'NPS', CatKind.expense, 50000, 'c_sav_nps', 12, '2027-02', 10, accAfinBank),
  ('r_parents_ins', 'Parents medical insurance', CatKind.expense, 30000, 'c_ins_parents', 12, '2027-03', 10, accAfinBank),
  ('r_edu1', "Aami's education (term 1)", CatKind.expense, 7500, 'c_edu_aami', 12, '2027-05', 10, accAfinBank),
  ('r_edu2', "Aami's education (term 2)", CatKind.expense, 7500, 'c_edu_aami', 12, '2027-08', 10, accAfinBank),
  ('r_edu3', "Aami's education (term 3)", CatKind.expense, 7500, 'c_edu_aami', 12, '2026-12', 10, accAfinBank),
  ('r_self_ins', 'Self medical insurance', CatKind.expense, 15000, 'c_ins_self', 12, '2026-12', 20, accAfinBank),
  ('r_car_service', 'Car service + insurance', CatKind.expense, 25000, 'c_veh_insurance', 12, '2026-12', 20, accAfinBank),
  ('r_salary_afin', 'Salary – Afin', CatKind.income, 167000, 'c_inc_salary_afin', 1, '2026-01', 1, accAfinBank),
];

/// Month figures from the old app's 2026 sheet (Nov from the later chat figures).
const _sheet2026 = <String, Map<String, int>>{
  '2026-01': {'sal': 160000, 'inh': 115800, 'home': 36000, 'mf': 7300, 'gold': 100, 'car': 23500, 'amma': 0, 'card': 87000, 'rd': 45000, 'suk': 2000},
  '2026-02': {'sal': 159000, 'inh': 80000, 'home': 36000, 'mf': 7300, 'gold': 100, 'car': 23500, 'amma': 6000, 'card': 40000, 'rd': 50000, 'suk': 500},
  '2026-03': {'sal': 160000, 'inh': 50000, 'home': 36000, 'mf': 7300, 'gold': 100, 'car': 23500, 'amma': 6000, 'card': 30000, 'rd': 50000, 'suk': 500},
  '2026-04': {'sal': 150000, 'inh': 0, 'home': 36000, 'mf': 8000, 'gold': 100, 'car': 23500, 'amma': 6000, 'card': 25000, 'rd': 40000, 'suk': 0},
  '2026-05': {'sal': 150000, 'inh': 13000, 'home': 36000, 'mf': 8000, 'gold': 100, 'car': 23500, 'amma': 6000, 'card': 46000, 'rd': 40000, 'suk': 0},
  '2026-06': {'sal': 160000, 'inh': 0, 'home': 36000, 'mf': 8000, 'gold': 100, 'car': 32000, 'amma': 6000, 'card': 35000, 'rd': 30000, 'suk': 0},
  '2026-07': {'sal': 160000, 'inh': 10000, 'home': 36000, 'mf': 8000, 'gold': 100, 'car': 32000, 'amma': 6000, 'card': 35000, 'rd': 30000, 'suk': 0},
  '2026-08': {'sal': 160000, 'inh': 0, 'home': 36000, 'mf': 8000, 'gold': 100, 'car': 32000, 'amma': 6000, 'card': 35000, 'rd': 30000, 'suk': 0},
  '2026-09': {'sal': 160000, 'inh': 15000, 'home': 36000, 'mf': 8000, 'gold': 100, 'car': 32000, 'amma': 6000, 'card': 40000, 'rd': 30000, 'suk': 0},
  '2026-10': {'sal': 167000, 'inh': 10800, 'home': 36000, 'mf': 8000, 'gold': 100, 'car': 35000, 'amma': 6000, 'card': 48000, 'rd': 40000, 'suk': 0},
  '2026-11': {'sal': 167000, 'inh': 20800, 'home': 35806, 'mf': 8000, 'gold': 100, 'car': 35000, 'amma': 6000, 'card': 43000, 'rd': 35000, 'suk': 0},
};

Json _base(String id) =>
    {'id': id, 'createdAt': _t, 'updatedAt': _t, 'updatedBy': _by, 'deleted': false};

void _put(AppData d, String col, Rec r) => d.col(col)[r.id] = r.toJson();

/// Builds a fresh data set with everything from the old app.
AppData buildSeed() {
  final d = AppData();
  Person p(String id, String name, String role) =>
      Person.fromJson({..._base(id), 'name': name, 'role': role});
  _put(d, Col.people, p(pAfin, 'Afin', 'me'));
  _put(d, Col.people, p(pNeethu, 'Neethu', 'spouse'));

  final open = dayKey(today());
  Account a(String id, String name, AccountType t, String? owner) => Account.fromJson(
      {..._base(id), 'name': name, 'type': t.name, 'ownerId': owner, 'openingBalance': 0, 'openingDate': open});
  _put(d, Col.accounts, a(accAfinBank, 'Afin – Bank', AccountType.bank, pAfin));
  _put(d, Col.accounts, a(accNeethuBank, 'Neethu – Bank', AccountType.bank, pNeethu));
  _put(d, Col.accounts, a(accCard, 'Credit card', AccountType.card, pAfin));
  _put(d, Col.accounts, a(accCash, 'Cash', AccountType.cash, null));

  for (final (id, name, icon, color, subs) in _expenseTree) {
    _put(d, Col.categories,
        Category.fromJson({..._base(id), 'name': name, 'icon': icon, 'color': color, 'kind': 'expense'}));
    for (final (sid, sname, sicon) in subs) {
      _put(d, Col.categories, Category.fromJson({
        ..._base(sid), 'name': sname, 'icon': sicon, 'color': color, 'kind': 'expense', 'parentId': id,
      }));
    }
  }
  _put(d, Col.categories, Category.fromJson({
    ..._base(cOldCard), 'name': 'Card spends (2026 sheet)', 'icon': 'card', 'color': 0xFF64748B,
    'kind': 'expense', 'parentId': 'c_others', 'archived': true,
  }));
  for (final (id, name, icon, color) in _incomeCats) {
    _put(d, Col.categories,
        Category.fromJson({..._base(id), 'name': name, 'icon': icon, 'color': color, 'kind': 'income'}));
  }

  for (final (cat, rupees) in _budgets) {
    _put(d, Col.budgets, Budget.fromJson(
        {..._base('b_$cat'), 'categoryId': cat, 'amount': rupees * 100, 'daily': true}));
  }

  for (final (id, name, dir, rupees, cat, every, start, day, acc) in _recurring) {
    _put(d, Col.recurring, Recurring.fromJson({
      ..._base(id), 'name': name, 'direction': dir.name, 'amount': rupees * 100, 'categoryId': cat,
      'everyMonths': every, 'startMonth': start, 'day': day, 'accountId': acc, 'active': true,
    }));
  }

  // 2026 history from the sheet. No account, so it never changes a balance.
  const keyMap = {
    'home': ('r_home_loan', 'c_home_emi', 10),
    'car': ('r_car_loan', 'c_veh_emi', 10),
    'mf': ('r_mf', 'c_sav_mf', 5),
    'gold': ('r_gold', 'c_sav_gold', 5),
    'amma': ('r_amma', 'c_sav_amma', 5),
    'rd': ('r_rd', 'c_sav_rd', 5),
    'suk': ('r_sukanya', 'c_sav_sukanya', 5),
  };
  _sheet2026.forEach((mk, v) {
    void tx(String id, TxnType type, int rupees, String cat, int day,
        {String? rec, String note = 'From 2026 sheet'}) {
      if (rupees <= 0) return;
      _put(d, Col.txns, Txn.fromJson({
        ..._base(id), 'type': type.name, 'amount': rupees * 100, 'date': '$mk-${day.toString().padLeft(2, '0')}',
        'categoryId': cat, 'enteredBy': pAfin, 'note': note, 'recurringId': rec, 'occurrence': rec == null ? null : mk,
      }));
    }

    tx('t_${mk}_sal', TxnType.income, v['sal']!, 'c_inc_salary_afin', 1, rec: 'r_salary_afin');
    tx('t_${mk}_inh', TxnType.income, v['inh']!, 'c_inc_other', 1);
    keyMap.forEach((k, m) => tx('t_${mk}_$k', TxnType.expense, v[k]!, m.$2, m.$3, rec: m.$1));
    tx('t_${mk}_card', TxnType.expense, v['card']!, cOldCard, 25, note: 'Credit card total (2026 sheet)');
  });

  // One-off from the old app: niece's baptism gift, January 2027 (planned).
  _put(d, Col.txns, Txn.fromJson({
    ..._base('t_2027_baptism_gift'), 'type': 'expense', 'amount': 3000000, 'date': '2027-01-15',
    'categoryId': 'c_gifts', 'accountId': accAfinBank, 'enteredBy': pAfin, 'note': "Niece's baptism gift",
  }));

  _put(d, Col.settings, SharedSettings.fromJson(_base('shared')));
  d.clock = _t;
  return d;
}
