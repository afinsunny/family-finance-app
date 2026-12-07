import 'dart:io';

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../models/models.dart';
import 'app_data.dart';
import 'merge.dart';
import 'migrate.dart';
import 'seed.dart';
import 'storage.dart';

const _uuid = Uuid();
String newId() => _uuid.v4();

/// Settings that belong to this phone only (never synced).
class DeviceSettings {
  String deviceId;
  String? personId;
  bool lockEnabled;
  String? lastDailyCheck;
  String themeMode; // system | light | dark
  int pendingChanges;
  int? lastSyncAt;
  String? driveClientId; // Web OAuth client id from Google Cloud
  bool syncOn; // signed in to Google Drive sync on this phone
  String? syncEmail;
  DeviceSettings(
      {required this.deviceId,
      this.personId,
      this.lockEnabled = false,
      this.lastDailyCheck,
      this.themeMode = 'system',
      this.pendingChanges = 0,
      this.lastSyncAt,
      this.driveClientId,
      this.syncOn = false,
      this.syncEmail});
  factory DeviceSettings.fromJson(Map<String, dynamic> j) => DeviceSettings(
        deviceId: j['deviceId'] as String? ?? newId(),
        personId: j['personId'] as String?,
        lockEnabled: j['lockEnabled'] == true,
        lastDailyCheck: j['lastDailyCheck'] as String?,
        themeMode: j['themeMode'] as String? ?? 'system',
        pendingChanges: j['pendingChanges'] as int? ?? 0,
        lastSyncAt: j['lastSyncAt'] as int?,
        driveClientId: j['driveClientId'] as String?,
        syncOn: j['syncOn'] == true,
        syncEmail: j['syncEmail'] as String?,
      );
  Map<String, dynamic> toJson() => {
        'deviceId': deviceId,
        'personId': personId,
        'lockEnabled': lockEnabled,
        'lastDailyCheck': lastDailyCheck,
        'themeMode': themeMode,
        'pendingChanges': pendingChanges,
        'lastSyncAt': lastSyncAt,
        'driveClientId': driveClientId,
        'syncOn': syncOn,
        'syncEmail': syncEmail,
      };
}

/// Holds all data in memory, persists every change immediately, and exposes
/// typed views. UI listens to it via [ChangeNotifier].
class Store extends ChangeNotifier {
  AppData _data;
  DeviceSettings device;
  final JsonFile? _dataFile;
  final JsonFile? _deviceFile;
  int _version = 0;

  Store._(this._data, this.device, this._dataFile, this._deviceFile);

  /// In-memory store for tests.
  factory Store.memory({AppData? data, String personId = pAfin, String deviceId = 'test-device'}) =>
      Store._(migrate(data ?? buildSeed()), DeviceSettings(deviceId: deviceId, personId: personId), null, null);

  static Future<Store> open() async {
    final dir = await getApplicationDocumentsDirectory();
    final dataFile = JsonFile(File('${dir.path}/data.json'));
    final deviceFile = JsonFile(File('${dir.path}/device.json'));
    final dj = await deviceFile.read();
    final device = dj == null ? DeviceSettings(deviceId: newId()) : DeviceSettings.fromJson(dj);
    final raw = await dataFile.read();
    final loaded = raw == null ? buildSeed() : AppData.fromJson(raw);
    final before = loaded.format;
    final data = migrate(loaded);
    final s = Store._(data, device, dataFile, deviceFile);
    if (raw == null || before != data.format) await s._persist();
    if (dj == null) await s.saveDevice();
    return s;
  }

  AppData get data => _data;
  int get version => _version;
  String get me => device.personId ?? pAfin;
  String get author => '${device.personId ?? '?'}@${device.deviceId}';

  Future<void> _persist() async {
    await _dataFile?.write(_data.toJson());
  }

  Future<void> saveDevice() async {
    await _deviceFile?.write(device.toJson());
    notifyListeners();
  }

  void _changed({bool local = true}) {
    _version++;
    _cache.clear();
    if (local) device.pendingChanges++;
    _persist();
    if (local) _deviceFile?.write(device.toJson());
    notifyListeners();
  }

  // ---------- typed views ----------
  final Map<String, List<Rec>> _cache = {};
  List<T> _list<T extends Rec>(String col, T Function(Json) f) {
    final c = _cache[col];
    if (c != null) return c.cast<T>();
    final l = <T>[];
    for (final j in _data.col(col).values) {
      if (j['deleted'] == true) continue;
      try {
        l.add(f(j));
      } catch (_) {
        // skip a malformed record rather than crash
      }
    }
    _cache[col] = l;
    return l;
  }

  List<Person> get people => _list(Col.people, Person.fromJson);
  List<Account> get accounts => _list(Col.accounts, Account.fromJson);
  List<Category> get categories => _list(Col.categories, Category.fromJson);
  List<Txn> get txns => _list(Col.txns, Txn.fromJson);
  List<Recurring> get recurring => _list(Col.recurring, Recurring.fromJson);
  List<Budget> get budgets => _list(Col.budgets, Budget.fromJson);
  List<CardEmi> get cardEmis => _list(Col.cardEmis, CardEmi.fromJson);
  List<Lending> get lendings => _list(Col.lendings, Lending.fromJson);
  List<Loan> get loans => _list(Col.loans, Loan.fromJson);
  List<Asset> get assets => _list(Col.assets, Asset.fromJson);
  List<Investment> get investments => _list(Col.investments, Investment.fromJson);
  List<PlannedEvent> get events => _list(Col.events, PlannedEvent.fromJson);
  List<Bill> get bills => _list(Col.bills, Bill.fromJson);
  List<CategoryRule> get rules => _list(Col.rules, CategoryRule.fromJson);
  SharedSettings get settings {
    final j = _data.col(Col.settings)['shared'];
    return j == null
        ? SharedSettings('shared', 0, 0, '', false)
        : SharedSettings.fromJson(j);
  }

  Person? person(String? id) => id == null ? null : _byId(people, id);
  Account? account(String? id) => id == null ? null : _byId(accounts, id);
  Recurring? recurringById(String? id) => id == null ? null : _byId(recurring, id);

  /// Follows merges so that old ids still resolve to the surviving category.
  Category? category(String? id) {
    var cur = id;
    for (var i = 0; i < 10 && cur != null; i++) {
      final j = _data.col(Col.categories)[cur];
      if (j == null) return null;
      final c = Category.fromJson(j);
      if (c.mergedInto != null) {
        cur = c.mergedInto;
        continue;
      }
      return c.deleted ? null : c;
    }
    return null;
  }

  T? _byId<T extends Rec>(List<T> l, String id) {
    for (final x in l) {
      if (x.id == id) return x;
    }
    return null;
  }

  String personName(String? id) => person(id)?.name ?? 'Someone';

  // ---------- writes ----------
  void put(String col, Rec r) {
    final now = nextStamp(_data);
    if (r.createdAt == 0) r.createdAt = now;
    r.updatedAt = now;
    r.updatedBy = author;
    _data.col(col)[r.id] = r.toJson();
    _changed();
  }

  void putAll(List<(String, Rec)> items) {
    for (final (col, r) in items) {
      final now = nextStamp(_data);
      if (r.createdAt == 0) r.createdAt = now;
      r.updatedAt = now;
      r.updatedBy = author;
      _data.col(col)[r.id] = r.toJson();
    }
    _changed();
  }

  /// Soft delete: the record stays (marked deleted) so the delete syncs.
  void remove(String col, String id) => removeMany(col, [id]);

  void removeMany(String col, Iterable<String> ids) {
    var any = false;
    for (final id in ids) {
      final j = _data.col(col)[id];
      if (j == null) continue;
      j['deleted'] = true;
      j['updatedAt'] = nextStamp(_data);
      j['updatedBy'] = author;
      any = true;
    }
    if (any) _changed();
  }

  /// Applies records from another phone (sync). Returns how many changed.
  int mergeIncoming(AppData incoming) {
    final r = mergeData(_data, migrate(incoming));
    if (r.changed > 0) {
      _data = r.data;
      _changed(local: false);
    } else {
      _data.clock = r.data.clock;
    }
    return r.changed;
  }

  void replaceAll(AppData d) {
    _data = migrate(d);
    _changed();
  }

  // ---------- category operations ----------
  /// Moves every entry, budget, recurring payment and subcategory of [fromId]
  /// into [intoId], then marks [fromId] as merged.
  void mergeCategory(String fromId, String intoId) {
    if (fromId == intoId) return;
    final from = category(fromId), into = category(intoId);
    if (from == null || into == null) return;
    final batch = <(String, Rec)>[];
    for (final t in txns.where((t) => t.categoryId == fromId)) {
      t.categoryId = intoId;
      batch.add((Col.txns, t));
    }
    for (final r in recurring.where((r) => r.categoryId == fromId)) {
      r.categoryId = intoId;
      batch.add((Col.recurring, r));
    }
    final intoHasDefault = budgets.any((b) => b.categoryId == intoId && b.month == null);
    for (final b in budgets.where((b) => b.categoryId == fromId)) {
      final clash = b.month == null
          ? intoHasDefault
          : budgets.any((x) => x.categoryId == intoId && x.month == b.month);
      if (clash) {
        // add the amounts together instead of losing one
        final target = budgets.firstWhere((x) => x.categoryId == intoId && x.month == b.month);
        if (!target.isPercent && !b.isPercent) {
          target.amount += b.amount;
          batch.add((Col.budgets, target));
        }
        b.deleted = true;
      } else {
        b.categoryId = intoId;
      }
      batch.add((Col.budgets, b));
    }
    // Keep the tree at most two levels deep.
    if (into.parentId == fromId) {
      into.parentId = from.parentId;
      batch.add((Col.categories, into));
    }
    final newParent = into.parentId ?? intoId;
    for (final c in categories.where((c) => c.parentId == fromId && c.id != intoId)) {
      c.parentId = newParent;
      batch.add((Col.categories, c));
    }
    from.mergedInto = intoId;
    from.deleted = true;
    batch.add((Col.categories, from));
    putAll(batch);
  }
}
