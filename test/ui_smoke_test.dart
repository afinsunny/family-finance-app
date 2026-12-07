import 'package:family_finance/data/store.dart';
import 'package:family_finance/ui/app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('every tab renders on a small phone without overflow', (tester) async {
    await initializeDateFormatting('en_IN');
    final orig = FlutterError.onError;
    FlutterError.onError = (d) {
      FlutterError.dumpErrorToConsole(d, forceReport: true);
      orig?.call(d);
    };
    addTearDown(() => FlutterError.onError = orig);
    tester.view.physicalSize = const Size(640, 1136);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final store = Store.memory();
    
    await tester.pumpWidget(FamilyFinanceApp(store: store));
    await tester.pumpAndSettle();
    // the once-a-day sheet: must fit, then close it
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    for (final label in ['Entries', 'Plan', 'Money', 'More', 'Home']) {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }
    // Plan segments
    await tester.tap(find.text('Plan').last);
    await tester.pumpAndSettle();
    for (final seg in ['Recurring', 'Cash flow', 'Events', 'Budgets']) {
      await tester.tap(find.text(seg).first);
      await tester.pumpAndSettle();
    }
    // Money sub-screens
    for (final item in ['Credit card', 'Money lent', 'Loans', 'Assets & investments']) {
      await tester.tap(find.text('Money').last);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text(item).first, 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text(item).first);
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });
}
