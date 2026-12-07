import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../logic/calc.dart';
import '../scope.dart';

/// Period + person filter shared by the dashboard and transactions screens.
class ViewFilter extends ChangeNotifier {
  DateRange range = DateRange.month(DateTime.now());
  PersonFilter person = const PersonFilter.both();

  void setRange(DateRange r) {
    range = r;
    notifyListeners();
  }

  void setPerson(PersonFilter p) {
    person = p;
    notifyListeners();
  }

  void step(int d) {
    if (range.isSingleMonth) {
      range = DateRange.month(addMonths(range.start, d));
    } else {
      final len = range.days;
      range = DateRange(range.start.add(Duration(days: len * d)), range.end.add(Duration(days: len * d)));
    }
    notifyListeners();
  }

  String get label => range.isSingleMonth
      ? fmtMonthFull(range.start)
      : '${fmtDate(range.start)} – ${fmtDate(range.end)}';
}

class FilterBar extends StatelessWidget {
  final ViewFilter filter;
  const FilterBar({super.key, required this.filter});

  Future<void> _choose(BuildContext context) async {
    final now = today();
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: const Text('This month'), onTap: () => Navigator.pop(c, 'this')),
          ListTile(title: const Text('Last month'), onTap: () => Navigator.pop(c, 'last')),
          ListTile(title: const Text('Last 3 months'), onTap: () => Navigator.pop(c, '3m')),
          ListTile(title: const Text('This financial year (Apr–Mar)'), onTap: () => Navigator.pop(c, 'fy')),
          ListTile(title: const Text('Custom range…'), onTap: () => Navigator.pop(c, 'custom')),
        ]),
      ),
    );
    if (!context.mounted || choice == null) return;
    switch (choice) {
      case 'this':
        filter.setRange(DateRange.month(now));
      case 'last':
        filter.setRange(DateRange.month(addMonths(now, -1)));
      case '3m':
        filter.setRange(DateRange(monthStart(addMonths(now, -2)), monthEnd(now)));
      case 'fy':
        final fy = now.month >= 4 ? now.year : now.year - 1;
        filter.setRange(DateRange(DateTime(fy, 4, 1), DateTime(fy + 1, 3, 31)));
      case 'custom':
        final r = await showDateRangePicker(
          context: context,
          firstDate: DateTime(2015),
          lastDate: DateTime(now.year + 5, 12, 31),
          initialDateRange: DateTimeRange(start: filter.range.start, end: filter.range.end),
        );
        if (r != null) filter.setRange(DateRange(r.start, r.end));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final spouses = s.people.where((p) => p.role == 'me' || p.role == 'spouse').toList()
      ..sort((a, b) => a.role == 'me' ? -1 : 1);
    return ListenableBuilder(
      listenable: filter,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
        child: Column(children: [
          Row(children: [
            IconButton(onPressed: () => filter.step(-1), icon: const Icon(Icons.chevron_left)),
            Expanded(
              child: TextButton(
                onPressed: () => _choose(context),
                child: Text(filter.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
              ),
            ),
            IconButton(onPressed: () => filter.step(1), icon: const Icon(Icons.chevron_right)),
          ]),
          SegmentedButton<String?>(
            showSelectedIcon: false,
            segments: [
              const ButtonSegment(value: null, label: Text('Both')),
              for (final p in spouses) ButtonSegment(value: p.id, label: Text(p.name)),
            ],
            selected: {filter.person.personId},
            onSelectionChanged: (v) =>
                filter.setPerson(v.first == null ? const PersonFilter.both() : PersonFilter.only(v.first)),
          ),
        ]),
      ),
    );
  }
}
