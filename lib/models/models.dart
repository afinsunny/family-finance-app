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
  static const all = [people, accounts, categories, txns, recurring, budgets, settings];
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
      this.occurrence});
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
        super.fromJson();
  @override
  Json toJson() => {
        ...baseJson(),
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
