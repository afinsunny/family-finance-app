import 'dart:convert';

import '../core/dates.dart';
import '../core/fuzzy.dart';
import '../logic/calc.dart';
import '../models/models.dart';
import 'app_data.dart';
import 'seed.dart';
import 'store.dart';

/// Full backup: the same JSON the app stores, so nothing is lost.
String exportBackupJson(Store s) => const JsonEncoder.withIndent(' ').convert({
      'app': 'family-finance',
      'exportedAt': DateTime.now().toIso8601String(),
      ...s.data.toJson(),
    });

String _csvCell(Object? v) {
  final t = '${v ?? ''}';
  return t.contains(RegExp(r'[",\n]')) ? '"${t.replaceAll('"', '""')}"' : t;
}

/// Entries as a spreadsheet-friendly CSV (amounts in rupees).
String exportCsv(Store s, {DateTime? before}) {
  final rows = <List<Object?>>[
    ['Date', 'Type', 'Category', 'Parent category', 'Account', 'To account', 'Entered by', 'Amount', 'Note'],
  ];
  final list = s.txns.where((t) => before == null || parseDayKey(t.date).isBefore(before)).toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  for (final t in list) {
    final c = s.category(t.categoryId);
    final parent = c?.parentId == null ? null : s.category(c!.parentId);
    rows.add([
      t.date,
      t.type.name,
      c?.name,
      parent?.name,
      s.account(t.accountId)?.name,
      s.account(t.toAccountId)?.name,
      s.personName(t.enteredBy),
      (t.amount / 100).toStringAsFixed(2),
      t.note,
    ]);
  }
  return rows.map((r) => r.map(_csvCell).join(',')).join('\n');
}

/// Imports a backup file. A backup from this app is MERGED (newest edit of
/// each record wins), so importing never deletes anything. A backup from the
/// old family-budget.html page brings in its daily expense entries.
/// Returns a short message for the user.
String importBackup(Store s, String text) {
  final Object? j;
  try {
    j = jsonDecode(text);
  } catch (_) {
    throw const FormatException('This is not a backup file.');
  }
  if (j is! Map<String, dynamic>) throw const FormatException('This is not a backup file.');
  if (j['collections'] is Map) {
    final n = s.mergeIncoming(AppData.fromJson(j));
    return n == 0 ? 'Backup checked: nothing new.' : 'Backup merged: $n records added or updated.';
  }
  if (j['months'] is Map) return _importLegacy(s, j);
  throw const FormatException('This is not a backup file.');
}

String _importLegacy(Store s, Map<String, dynamic> j) {
  final months = (j['months'] as Map).cast<String, dynamic>();
  final cats = s.categories.where((c) => c.kind == CatKind.expense && c.mergedInto == null).toList();
  final created = <String, Category>{};
  final batch = <(String, Rec)>[];
  var count = 0, skipped = 0;

  String catFor(String name) {
    final n = name.trim().isEmpty ? 'Other' : name.trim();
    for (final c in [...cats, ...created.values]) {
      if (normalizeName(c.name) == normalizeName(n)) return c.id;
    }
    for (final c in [...cats, ...created.values]) {
      if (looksLikeDuplicate(n, c.name)) return c.id;
    }
    final c = Category('c_old_${normalizeName(n).replaceAll(RegExp(r'[^a-z0-9]+'), '_')}', 0, 0, '', false,
        name: n, icon: 'category');
    created[c.id] = c;
    batch.add((Col.categories, c));
    return c.id;
  }

  String personFor(Object? mem) {
    final m = '${mem ?? ''}'.toLowerCase();
    if (m.contains('wife') || m.contains('neethu')) return pNeethu;
    for (final p in s.people) {
      if (p.name.toLowerCase() == m) return p.id;
    }
    return pAfin;
  }

  for (final me in months.entries) {
    final m = me.value;
    if (m is! Map) continue;
    final names = <String, String>{};
    for (final it in (m['items'] as List? ?? const [])) {
      if (it is! Map) continue;
      names['${it['id']}'] = '${it['name'] ?? ''}';
      for (final sub in (it['subs'] as List? ?? const [])) {
        if (sub is Map) names['${sub['id']}'] = '${sub['name'] ?? ''}';
      }
    }
    for (final t in (m['tx'] as List? ?? const [])) {
      if (t is! Map) continue;
      final amt = ((t['amt'] as num?) ?? 0) * 100;
      final d = '${t['d'] ?? ''}';
      DateTime? date;
      try {
        date = parseDayKey(d.length >= 10 ? d.substring(0, 10) : d);
      } catch (_) {}
      if (amt <= 0 || date == null) {
        skipped++;
        continue;
      }
      final id = 'old_${t['id'] ?? '${me.key}_$count'}';
      if (s.data.col(Col.txns).containsKey(id)) {
        skipped++;
        continue;
      }
      batch.add((
        Col.txns,
        Txn(id, 0, 0, '', false,
            type: TxnType.expense,
            amount: amt.round(),
            date: dayKey(date),
            categoryId: catFor(names['${t['cat']}'] ?? 'Other'),
            accountId: accCard,
            enteredBy: personFor(t['mem']),
            note: '${t['note'] ?? ''}'),
      ));
      count++;
    }
  }
  if (batch.isNotEmpty) s.putAll(batch);
  return 'Imported $count entries from the old planner (on the credit card)'
      '${created.isEmpty ? '' : ', ${created.length} new categories'}'
      '${skipped > 0 ? ', $skipped skipped' : ''}.';
}

/// Removes entries dated before [cutoff] to keep the app fast. Account
/// opening balances move to [cutoff] so every balance stays exactly the same.
/// Entries linked to loans, money lent, card EMIs or recurring payments are
/// kept because other screens rely on them.
int cleanupBefore(Store s, DateTime cutoff, {DateTime? now}) {
  final calc = Calc(s, now);
  final c0 = dayOnly(cutoff);
  final dayBefore = c0.subtract(const Duration(days: 1));
  final batch = <(String, Rec)>[];
  for (final a in s.accounts) {
    if (!parseDayKey(a.openingDate).isBefore(c0)) continue;
    a.openingBalance = calc.balance(a, asOf: dayBefore);
    a.openingDate = dayKey(c0);
    batch.add((Col.accounts, a));
  }
  final old = s.txns
      .where((t) =>
          parseDayKey(t.date).isBefore(c0) &&
          t.lendingId == null &&
          t.loanId == null &&
          t.cardEmiId == null &&
          t.recurringId == null)
      .map((t) => t.id)
      .toList();
  if (batch.isNotEmpty) s.putAll(batch);
  s.removeMany(Col.txns, old);
  return old.length;
}
