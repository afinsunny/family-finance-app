import 'package:family_finance/core/dates.dart';
import 'package:family_finance/core/format.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('en_IN'));

  test('Indian grouping', () {
    expect(inr(10000000), '₹1,00,000');
    expect(inr(123456789), '₹12,34,567.89');
    expect(inr(-50000), '-₹500');
    expect(inr(0), '₹0');
  });

  test('dates are dd-MMM-yyyy', () {
    expect(fmtDate(DateTime(2026, 12, 7)), '07-Dec-2026');
  });

  test('parseAmount rejects junk and accepts commas', () {
    expect(parseAmount('1,00,000'), 10000000);
    expect(parseAmount('12.5'), 1250);
    expect(parseAmount(''), isNull);
    expect(parseAmount('abc'), isNull);
    expect(parseAmount('-5'), isNull);
  });

  test('month arithmetic clamps day', () {
    expect(addMonths(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 28));
    expect(monthsBetween(DateTime(2026, 12), DateTime(2027, 2)), 2);
    expect(DateRange.month(DateTime(2026, 12, 5)).previous(), DateRange.month(DateTime(2026, 11)));
  });
}
