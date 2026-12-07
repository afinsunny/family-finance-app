import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import '../logic/calc.dart';

class StoreScope extends InheritedNotifier<Store> {
  const StoreScope({super.key, required Store store, required super.child}) : super(notifier: store);

  static Store watch(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;
  static Store read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}

extension StoreContext on BuildContext {
  Store get store => StoreScope.watch(this);
  Store get storeRead => StoreScope.read(this);
  Calc get calc => Calc(StoreScope.watch(this));
}
