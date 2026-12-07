import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'data/store.dart';
import 'logic/notifications.dart';
import 'sync/drive_sync.dart';
import 'ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('en_IN');
  final store = await Store.open();
  final sync = SyncService(store);
  SyncService.instance = sync;
  runApp(FamilyFinanceApp(store: store));
  sync.start();
  Reminders.start(store);
}
