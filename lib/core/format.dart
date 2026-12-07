import 'package:intl/intl.dart';

/// Money is stored as whole paise (int) everywhere so totals never drift.
int rupeesToPaise(num rupees) => (rupees * 100).round();
double paiseToRupees(int paise) => paise / 100;

final NumberFormat _inr0 =
    NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
final NumberFormat _inr2 =
    NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);
final NumberFormat _plain = NumberFormat.decimalPattern('en_IN');

/// ₹1,00,000 style. Shows paise only when they are not zero.
String inr(int paise, {bool showPaise = false}) {
  final neg = paise < 0;
  final abs = paise.abs();
  final s = (showPaise || abs % 100 != 0)
      ? _inr2.format(abs / 100)
      : _inr0.format(abs ~/ 100);
  return neg ? '-$s' : s;
}

/// Compact form for charts: ₹1.2L, ₹45k.
String inrCompact(int paise) {
  final r = paise.abs() / 100;
  final sign = paise < 0 ? '-' : '';
  if (r >= 10000000) return '$sign₹${(r / 10000000).toStringAsFixed(1)}Cr';
  if (r >= 100000) return '$sign₹${(r / 100000).toStringAsFixed(1)}L';
  if (r >= 1000) return '$sign₹${(r / 1000).round()}k';
  return '$sign₹${r.round()}';
}

String plainNumber(num n) => _plain.format(n);

final DateFormat _dmy = DateFormat('dd-MMM-yyyy');
final DateFormat _my = DateFormat('MMM yyyy');
final DateFormat _dm = DateFormat('dd MMM');
final DateFormat _monthFull = DateFormat('MMMM yyyy');

String fmtDate(DateTime d) => _dmy.format(d);
String fmtMonth(DateTime d) => _my.format(d);
String fmtMonthFull(DateTime d) => _monthFull.format(d);
String fmtDayMonth(DateTime d) => _dm.format(d);

/// Parses a typed amount like "1,00,000.50" into paise. Returns null when invalid.
int? parseAmount(String text) {
  final t = text.replaceAll(',', '').replaceAll('₹', '').trim();
  if (t.isEmpty) return null;
  final v = double.tryParse(t);
  if (v == null || v.isNaN || v.isInfinite || v < 0) return null;
  if (v > 1e11) return null; // sanity cap: ₹1,000 crore
  return rupeesToPaise(v);
}

/// e.g. 07-Dec-2026 3:05 PM
String fmtDateTime(DateTime d) => '${fmtDate(d)} ${DateFormat('h:mm a').format(d)}';
