/// Record types. Every record is stored as JSON with the sync fields:
/// id, createdAt, updatedAt (ms since epoch, hybrid clock), updatedBy, deleted.
library;

typedef Json = Map<String, dynamic>;

int _i(dynamic v, [int d = 0]) => v is int ? v : (v is num ? v.round() : d);
double _d(dynamic v, [double d = 0]) => v is num ? v.toDouble() : d;
String? _s(dynamic v) => v is String ? v : null;
bool _b(dynamic v) => v == true;

/// Collection names inside the data file.
class Col {
  static const people = 'people';
  static const accounts = 'accounts';
  static const categories = 'categories';
  static const txns = 'txns';
  static const recurring = 'recurring';
  static const budgets = 'budgets';
  static const settings = 'settings';
  static const cardEmis = 'cardEmis';
  static const lendings = 'lendings';
  static const loans = 'loans';
  static const assets = 'assets';
  static const investments = 'investments';
  static const events = 'events';
  static const bills = 'bills';
  static const rules = 'categoryRules';
  static const all = [people, accounts, categories, txns, recurring, budgets, settings, cardEmis, lendings, loans,
    assets, investments, events, bills, rules];
}

abstract class Rec {
  String id;
  int createdAt;
  int updatedAt;
  String updatedBy;
  bool deleted;
  Rec(this.id, this.createdAt, this.updatedAt, this.updatedBy, this.deleted);
  Rec.fromJson(Json j)
      : id = j['id'] as String,
        createdAt = _i(j['createdAt']),
        updatedAt = _i(j['updatedAt']),
        updatedBy = _s(j['updatedBy']) ?? '',
        deleted = _b(j['deleted']);
  Json baseJson() => {
        'id': id,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        'updatedBy': updatedBy,
        'deleted': deleted,
      };
  Json toJson();
}

class Person extends Rec {
  String name;
  String role; // me | spouse | family | friend
  Person(super.id, super.createdAt, super.updatedAt, super.updatedBy, super.deleted,
      {required this.name, this.role = 'family'});
  Person.fromJson(super.j)
      : name = _s(j['name']) ?? '',
        role = _s(j['role']) ?? 'family',
        super.fromJson();
  @override
  Json toJson() => {...baseJson(), 'name': name, 'role': role};
}

enum AccountType { bank, cash, card, wallet }

class Account extends Rec {
  String name;
  AccountType type;
  String? ownerId;
  int openingBalance; // paise; for cards a negative number = amount owed
  String openingDate; // yyyy-MM-dd
  bool archived;
  int? billDay;
  int? dueDay;
  int? creditLimit;
  String last4;
  String note;
  Account(super.id, super.createdAt, super.updatedAt, super.updatedBy, super.deleted,
      {required this.name,
      required this.type,
      this.ownerId,
      this.openingBalance = 0,
      required this.openingDate,
      this.archived = false,
      this.billDay,
      this.dueDay,
      this.creditLimit,
      this.last4 = '',
      this.note = ''});
  Account.fromJson(super.j)
      : name = _s(j['name']) ?? '',
        type = AccountType.values.firstWhere((e) => e.name == j['type'],
            orElse: () => AccountType.bank),
        ownerId = _s(j['ownerId']),
        openingBalance = _i(j['openingBalance']),
        openingDate = _s(j['openingDate']) ?? '2026-01-01',
        archived = _b(j['archived']),
        billDay = j['billDay'] == null ? null : _i(j['billDay']),
        dueDay = j['dueDay'] == null ? null : _i(j['dueDay']),
        creditLimit = j['creditLimit'] == null ? null : _i(j['creditLimit']),
        last4 = _s(j['last4']) ?? '',
        note = _s(j['note']) ?? '',
        super.fromJson();
  @override
  Json toJson() => {
        ...baseJson(),
        'name': name,
        'type': type.name,
        'ownerId': ownerId,
        'openingBalance': openingBalance,
        'openingDate': openingDate,
        'archived': archived,
        'billDay': billDay,
        'dueDay': dueDay,
        'creditLimit': creditLimit,
        'last4': last4,
        'note': note,
      };
}

enum CatKind { expense, income }

class Category extends Rec {
  String name;
  String? parentId;
  CatKind kind;
  String icon; // key into the icon palette
  int color; // ARGB
  bool archived;
  String? mergedInto;
  Category(super.id, super.createdAt, super.updatedAt, super.updatedBy, super.deleted,
      {required this.name,
      this.parentId,
      this.kind = CatKind.expense,
      this.icon = 'category',
      this.color = 0xFF4F46E5,
      this.archived = false,
      this.mergedInto});
  Category.fromJson(super.j)
      : name = _s(j['name']) ?? '',
        parentId = _s(j['parentId']),
        kind = j['kind'] == 'income' ? CatKind.income : CatKind.expense,
        icon = _s(j['icon']) ?? 'category',
        color = _i(j['color'], 0xFF4F46E5),
        archived = _b(j['archived']),
        mergedInto = _s(j['mergedInto']),
        super.fromJson();
  bool get isTop => parentId == null;
  @override
  Json toJson() => {
        ...baseJson(),
        'name': name,
        'parentId': parentId,
        'kind': kind.name,
        'icon': icon,
        'color': color,
        'archived': archived,
        'mergedInto': mergedInto,
      };
}

enum TxnType { expense, income, transfer }

class Txn extends Rec {
  TxnType type;
  int amount; // paise, always positive
  String date; // yyyy-MM-dd
  String? categoryId;
  String? accountId; // paid from (expense, transfer) or received into (income)
  String? toAccountId; // transfer destination
  String enteredBy; // person id
  String note;
  String? billId;
  String? recurringId;
  String? occurrence; // yyyy-MM of the recurring occurrence this pays
  String? lendingId; // money lent out / repaid
  String? loanId; // repayment from a family member for a loan taken for them
  String? cardEmiId; // auto-posted card EMI
  Txn(super.id, super.createdAt, super.updatedAt, super.updatedBy, super.deleted,
      {required this.type,
      required this.amount,
      required this.date,
      this.categoryId,
      this.accountId,
      this.toAccountId,
      required this.enteredBy,
      this.note = '',
      this.billId,
      this.recurringId,
      this.occurrence,
      this.lendingId,
      this.loanId,
      this.cardEmiId});
  Txn.fromJson(super.j)
      : type = TxnType.values.firstWhere((e) => e.name == j['type'],
            orElse: () => TxnType.expense),
        amount = _i(j['amount']),
        date = _s(j['date']) ?? '2026-01-01',
        categoryId = _s(j['categoryId']),
        accountId = _s(j['accountId']),
        toAccountId = _s(j['toAccountId']),
        enteredBy = _s(j['enteredBy']) ?? '',
        note = _s(j['note']) ?? '',
        billId = _s(j['billId']),
        recurringId = _s(j['recurringId']),
        occurrence = _s(j['occurrence']),
        lendingId = _s(j['lendingId']),
        loanId = _s(j['loanId']),
        cardEmiId = _s(j['cardEmiId']),
        super.fromJson();
  @override
  Json toJson() => {
        ...baseJson(),
        'lendingId': lendingId,
        'loanId': loanId,
        'cardEmiId': cardEmiId,
        'type': type.name,
        'amount': amount,
        'date': date,
        'categoryId': categoryId,
        'accountId': accountId,
        'toAccountId': toAccountId,
        'enteredBy': enteredBy,
        'note': note,
        'billId': billId,
        'recurringId': recurringId,
        'occurrence': occurrence,
      };
}

class Recurring extends Rec {
  String name;
  CatKind direction;
  int amount; // paise
  String? categoryId;
  String? accountId;
  int everyMonths; // 1 monthly, 2 every-2-months, 3 quarterly, 6, 12 yearly
  String startMonth; // yyyy-MM: first occurrence
  String? endMonth; // last occurrence (inclusive)
  int day; // day of month it falls due
  bool active;
  String? fundId; // phase 5: paid from a savings pot
  String note;
  Recurring(super.id, super.createdAt, super.updatedAt, super.updatedBy, super.deleted,
      {required this.name,
      this.direction = CatKind.expense,
      required this.amount,
      this.categoryId,
      this.accountId,
      this.everyMonths = 1,
      required this.startMonth,
      this.endMonth,
      this.day = 1,
      this.active = true,
      this.fundId,
      this.note = ''});
  Recurring.fromJson(super.j)
      : name = _s(j['name']) ?? '',
        direction = j['direction'] == 'income' ? CatKind.income : CatKind.expense,
        amount = _i(j['amount']),
        categoryId = _s(j['categoryId']),
        accountId = _s(j['accountId']),
        everyMonths = _i(j['everyMonths'], 1).clamp(1, 120),
        startMonth = _s(j['startMonth']) ?? '2026-01',
        endMonth = _s(j['endMonth']),
        day = _i(j['day'], 1).clamp(1, 31),
        active = j['active'] != false,
        fundId = _s(j['fundId']),
        note = _s(j['note']) ?? '',
        super.fromJson();
  @override
  Json toJson() => {
        ...baseJson(),
        'name': name,
        'direction': direction.name,
        'amount': amount,
        'categoryId': categoryId,
        'accountId': accountId,
        'everyMonths': everyMonths,
        'startMonth': startMonth,
        'endMonth': endMonth,
        'day': day,
        'active': active,
        'fundId': fundId,
        'note': note,
      };
}

class Budget extends Rec {
  String categoryId;
  bool isPercent;
  int amount; // paise (when !isPercent)
  double percent; // of planned monthly income (when isPercent)
  String? month; // yyyy-MM override; null = every month
  bool daily; // counts towards the daily spending budget
  Budget(super.id, super.createdAt, super.updatedAt, super.updatedBy, super.deleted,
      {required this.categoryId,
      this.isPercent = false,
      this.amount = 0,
      this.percent = 0,
      this.month,
      this.daily = true});
  Budget.fromJson(super.j)
      : categoryId = _s(j['categoryId']) ?? '',
        isPercent = _b(j['isPercent']),
        amount = _i(j['amount']),
        percent = _d(j['percent']),
        month = _s(j['month']),
        daily = j['daily'] != false,
        super.fromJson();
  @override
  Json toJson() => {
        ...baseJson(),
        'categoryId': categoryId,
        'isPercent': isPercent,
        'amount': amount,
        'percent': percent,
        'month': month,
        'daily': daily,
      };
}

/// Shared settings (one record, id 'shared').
class SharedSettings extends Rec {
  double returnEquity;
  double returnHybrid;
  double returnDebt;
  String? lastCleanupReminder;
  SharedSettings(super.id, super.createdAt, super.updatedAt, super.updatedBy, super.deleted,
      {this.returnEquity = 12, this.returnHybrid = 10, this.returnDebt = 7, this.lastCleanupReminder});
  SharedSettings.fromJson(super.j)
      : returnEquity = _d(j['returnEquity'], 12),
        returnHybrid = _d(j['returnHybrid'], 10),
        returnDebt = _d(j['returnDebt'], 7),
        lastCleanupReminder = _s(j['lastCleanupReminder']),
        super.fromJson();
  @override
  Json toJson() => {
        ...baseJson(),
        'returnEquity': returnEquity,
        'returnHybrid': returnHybrid,
        'returnDebt': returnDebt,
        'lastCleanupReminder': lastCleanupReminder,
      };
}


/// An EMI running on a credit card (e.g. a phone bought on EMI).
/// One charge per month is posted to the card automatically.
class CardEmi extends Rec {
  String cardId;
  String name;
  int amount; // paise per month
  String startMonth; // yyyy-MM of the first EMI
  int months; // total number of EMIs
  String? forPerson; // name, if taken for family (they repay)
  String note;
  CardEmi(super.id, super.createdAt, super.updatedAt, super.updatedBy, super.deleted,
      {required this.cardId, required this.name, required this.amount, required this.startMonth,
      required this.months, this.forPerson, this.note = ''});
  CardEmi.fromJson(super.j)
      : cardId = _s(j['cardId']) ?? '',
        name = _s(j['name']) ?? '',
        amount = _i(j['amount']),
        startMonth = _s(j['startMonth']) ?? '2026-01',
        months = _i(j['months'], 1).clamp(1, 600),
        forPerson = _s(j['forPerson']),
        note = _s(j['note']) ?? '',
        super.fromJson();
  @override
  Json toJson() => {
        ...baseJson(),
        'cardId': cardId,
        'name': name,
        'amount': amount,
        'startMonth': startMonth,
        'months': months,
        'forPerson': forPerson,
        'note': note,
      };
}

/// Money given to someone that should come back.
class Lending extends Rec {
  String person;
  int amount; // paise
  String date; // yyyy-MM-dd given
  String? dueDate; // expected return
  String? accountId; // taken from (null = no balance change)
  String note;
  Lending(super.id, super.createdAt, super.updatedAt, super.updatedBy, super.deleted,
      {required this.person, required this.amount, required this.date, this.dueDate, this.accountId, this.note = ''});
  Lending.fromJson(super.j)
      : person = _s(j['person']) ?? '',
        amount = _i(j['amount']),
        date = _s(j['date']) ?? '2026-01-01',
        dueDate = _s(j['dueDate']),
        accountId = _s(j['accountId']),
        note = _s(j['note']) ?? '',
        super.fromJson();
  @override
  Json toJson() => {
        ...baseJson(),
        'person': person,
        'amount': amount,
        'date': date,
        'dueDate': dueDate,
        'accountId': accountId,
        'note': note,
      };
}

/// A loan I owe (home, car, personal, gold, credit-card loan…).
class Loan extends Rec {
  String name;
  String lender;
  String kind; // home | car | personal | gold | card | other
  int principal; // original amount (paise)
  double rate; // % per year
  int emi; // paise
  String startMonth; // first EMI month
  int tenureMonths;
  int emiDay;
  int outstanding; // paise, as of [outstandingAsOf]
  String outstandingAsOf; // yyyy-MM: balance after that month's EMI
  String? recurringId; // the recurring payment that pays the EMI
  String? forPerson; // taken for a family member who repays me
  String note;
  Loan(super.id, super.createdAt, super.updatedAt, super.updatedBy, super.deleted,
      {required this.name, this.lender = '', this.kind = 'other', this.principal = 0, this.rate = 0, this.emi = 0,
      required this.startMonth, this.tenureMonths = 0, this.emiDay = 10, this.outstanding = 0,
      required this.outstandingAsOf, this.recurringId, this.forPerson, this.note = ''});
  Loan.fromJson(super.j)
      : name = _s(j['name']) ?? '',
        lender = _s(j['lender']) ?? '',
        kind = _s(j['kind']) ?? 'other',
        principal = _i(j['principal']),
        rate = _d(j['rate']),
        emi = _i(j['emi']),
        startMonth = _s(j['startMonth']) ?? '2026-01',
        tenureMonths = _i(j['tenureMonths']),
        emiDay = _i(j['emiDay'], 10).clamp(1, 31),
        outstanding = _i(j['outstanding']),
        outstandingAsOf = _s(j['outstandingAsOf']) ?? '2026-01',
        recurringId = _s(j['recurringId']),
        forPerson = _s(j['forPerson']),
        note = _s(j['note']) ?? '',
        super.fromJson();
  @override
  Json toJson() => {
        ...baseJson(),
        'name': name,
        'lender': lender,
        'kind': kind,
        'principal': principal,
        'rate': rate,
        'emi': emi,
        'startMonth': startMonth,
        'tenureMonths': tenureMonths,
        'emiDay': emiDay,
        'outstanding': outstanding,
        'outstandingAsOf': outstandingAsOf,
        'recurringId': recurringId,
        'forPerson': forPerson,
        'note': note,
      };
}

/// FD, RD, gold, property, vehicle, chit, ULIP, other.
class Asset extends Rec {
  String name;
  String type; // fd | rd | gold | property | vehicle | chit | ulip | other
  int value; // current value, paise
  double rate; // % a year for FD/RD (0 = not projected)
  int monthly; // monthly contribution for RD / chit (paise)
  String? maturity; // yyyy-MM-dd
  String? ownerId;
  String note;
  Asset(super.id, super.createdAt, super.updatedAt, super.updatedBy, super.deleted,
      {required this.name, this.type = 'other', this.value = 0, this.rate = 0, this.monthly = 0, this.maturity,
      this.ownerId, this.note = ''});
  Asset.fromJson(super.j)
      : name = _s(j['name']) ?? '',
        type = _s(j['type']) ?? 'other',
        value = _i(j['value']),
        rate = _d(j['rate']),
        monthly = _i(j['monthly']),
        maturity = _s(j['maturity']),
        ownerId = _s(j['ownerId']),
        note = _s(j['note']) ?? '',
        super.fromJson();
  @override
  Json toJson() => {
        ...baseJson(),
        'name': name,
        'type': type,
        'value': value,
        'rate': rate,
        'monthly': monthly,
        'maturity': maturity,
        'ownerId': ownerId,
        'note': note,
      };
}

/// Mutual fund or other market investment.
class Investment extends Rec {
  String name;
  String type; // equity | hybrid | debt
  int invested; // paise
  int currentValue; // paise
  int sip; // monthly SIP, paise
  int sipDay;
  Investment(super.id, super.createdAt, super.updatedAt, super.updatedBy, super.deleted,
      {required this.name, this.type = 'equity', this.invested = 0, this.currentValue = 0, this.sip = 0,
      this.sipDay = 5});
  Investment.fromJson(super.j)
      : name = _s(j['name']) ?? '',
        type = _s(j['type']) ?? 'equity',
        invested = _i(j['invested']),
        currentValue = _i(j['currentValue']),
        sip = _i(j['sip']),
        sipDay = _i(j['sipDay'], 5).clamp(1, 31),
        super.fromJson();
  @override
  Json toJson() => {
        ...baseJson(),
        'name': name,
        'type': type,
        'invested': invested,
        'currentValue': currentValue,
        'sip': sip,
        'sipDay': sipDay,
      };
}

/// A one-off planned expense or expected income in a future month.
class PlannedEvent extends Rec {
  String name;
  String month; // yyyy-MM
  int amount;
  CatKind direction;
  String? categoryId;
  String? paidFromAssetId; // e.g. ULIP paid from Amma Chitti: no effect on cash flow
  PlannedEvent(super.id, super.createdAt, super.updatedAt, super.updatedBy, super.deleted,
      {required this.name, required this.month, required this.amount, this.direction = CatKind.expense,
      this.categoryId, this.paidFromAssetId});
  PlannedEvent.fromJson(super.j)
      : name = _s(j['name']) ?? '',
        month = _s(j['month']) ?? '2026-01',
        amount = _i(j['amount']),
        direction = j['direction'] == 'income' ? CatKind.income : CatKind.expense,
        categoryId = _s(j['categoryId']),
        paidFromAssetId = _s(j['paidFromAssetId']),
        super.fromJson();
  @override
  Json toJson() => {
        ...baseJson(),
        'name': name,
        'month': month,
        'amount': amount,
        'direction': direction.name,
        'categoryId': categoryId,
        'paidFromAssetId': paidFromAssetId,
      };
}

class BillItem {
  String name;
  int amount;
  String? categoryId;
  BillItem(this.name, this.amount, this.categoryId);
  BillItem.fromJson(Json j)
      : name = _s(j['name']) ?? '',
        amount = _i(j['amount']),
        categoryId = _s(j['categoryId']);
  Json toJson() => {'name': name, 'amount': amount, 'categoryId': categoryId};
}

/// A scanned purchase bill. Its split expenses are Txns with billId.
class Bill extends Rec {
  String store;
  String date;
  int total;
  String? imageFile; // file name in the app's bills folder (also uploaded to Drive)
  List<BillItem> items;
  Bill(super.id, super.createdAt, super.updatedAt, super.updatedBy, super.deleted,
      {required this.store, required this.date, required this.total, this.imageFile, List<BillItem>? items})
      : items = items ?? [];
  Bill.fromJson(super.j)
      : store = _s(j['store']) ?? '',
        date = _s(j['date']) ?? '2026-01-01',
        total = _i(j['total']),
        imageFile = _s(j['imageFile']),
        items = (j['items'] is List)
            ? (j['items'] as List).whereType<Map>().map((m) => BillItem.fromJson(Map<String, dynamic>.from(m))).toList()
            : [],
        super.fromJson();
  @override
  Json toJson() => {
        ...baseJson(),
        'store': store,
        'date': date,
        'total': total,
        'imageFile': imageFile,
        'items': items.map((e) => e.toJson()).toList(),
      };
}

/// Learned bill-item → category mapping (id = normalised item text).
class CategoryRule extends Rec {
  String text;
  String categoryId;
  int hits;
  CategoryRule(super.id, super.createdAt, super.updatedAt, super.updatedBy, super.deleted,
      {required this.text, required this.categoryId, this.hits = 1});
  CategoryRule.fromJson(super.j)
      : text = _s(j['text']) ?? '',
        categoryId = _s(j['categoryId']) ?? '',
        hits = _i(j['hits'], 1),
        super.fromJson();
  @override
  Json toJson() => {...baseJson(), 'text': text, 'categoryId': categoryId, 'hits': hits};
}
