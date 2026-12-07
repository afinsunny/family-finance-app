import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../data/store.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../widgets/category_picker.dart';
import '../widgets/common.dart';

class RecurringEditScreen extends StatefulWidget {
  final Recurring? edit;
  const RecurringEditScreen({super.key, this.edit});
  @override
  State<RecurringEditScreen> createState() => _RecurringEditScreenState();
}

class _RecurringEditScreenState extends State<RecurringEditScreen> {
  final _name = TextEditingController();
  final _amt = TextEditingController();
  CatKind dir = CatKind.expense;
  String? cat, acc;
  int every = 1, day = 1;
  DateTime start = monthStart(DateTime.now());
  DateTime? end;
  bool active = true;

  @override
  void initState() {
    super.initState();
    final r = widget.edit;
    if (r != null) {
      _name.text = r.name;
      _amt.text = r.amount == 0 ? '' : '${r.amount ~/ 100}';
      dir = r.direction;
      cat = r.categoryId;
      acc = r.accountId;
      every = r.everyMonths;
      day = r.day;
      start = parseMonthKey(r.startMonth);
      end = r.endMonth == null ? null : parseMonthKey(r.endMonth!);
      active = r.active;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _amt.dispose();
    super.dispose();
  }

  Future<DateTime?> _pickMonth(DateTime initial) async {
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2015),
      lastDate: DateTime(2060),
      helpText: 'Pick any day in the month',
    );
    return d == null ? null : monthStart(d);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final c = s.category(cat);
    final amount = _amt.text.trim().isEmpty ? 0 : parseAmount(_amt.text);
    final valid = _name.text.trim().isNotEmpty && amount != null && cat != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.edit == null ? 'New recurring payment' : 'Edit recurring payment'),
        actions: [
          if (widget.edit != null)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final ok = await confirm(context, 'Delete "${widget.edit!.name}"?',
                    'Entries already marked paid stay in your history.', ok: 'Delete', danger: true);
                if (ok && context.mounted) {
                  s.remove(Col.recurring, widget.edit!.id);
                  Navigator.pop(context);
                }
              },
            ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        SegmentedButton<CatKind>(
          segments: const [
            ButtonSegment(value: CatKind.expense, label: Text('Payment')),
            ButtonSegment(value: CatKind.income, label: Text('Income')),
          ],
          selected: {dir},
          onSelectionChanged: (v) => setState(() {
            dir = v.first;
            if (s.category(cat)?.kind != dir) cat = null;
          }),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Name', hintText: 'e.g. Electricity bill', border: OutlineInputBorder()),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _amt,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
          decoration: const InputDecoration(
              labelText: 'Usual amount', prefixText: '₹ ', helperText: 'You can change it each time you mark it paid',
              border: OutlineInputBorder()),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CategoryAvatar(c),
          title: Text(c?.name ?? 'Choose category'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            final id = await pickCategory(context, kind: dir);
            if (id != null) setState(() => cat = id);
          },
        ),
        DropdownButtonFormField<String?>(
          initialValue: acc,
          decoration: InputDecoration(labelText: dir == CatKind.income ? 'Received into' : 'Paid from'),
          items: [
            const DropdownMenuItem(value: null, child: Text('Not set')),
            for (final a in s.accounts.where((a) => !a.archived)) DropdownMenuItem(value: a.id, child: Text(a.name)),
          ],
          onChanged: (v) => setState(() => acc = v),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          initialValue: every,
          decoration: const InputDecoration(labelText: 'How often'),
          items: const [
            DropdownMenuItem(value: 1, child: Text('Every month')),
            DropdownMenuItem(value: 2, child: Text('Every 2 months')),
            DropdownMenuItem(value: 3, child: Text('Every 3 months (quarterly)')),
            DropdownMenuItem(value: 6, child: Text('Every 6 months')),
            DropdownMenuItem(value: 12, child: Text('Every year')),
          ],
          onChanged: (v) => setState(() => every = v ?? 1),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          initialValue: day,
          decoration: const InputDecoration(labelText: 'Due on day'),
          items: [for (var d = 1; d <= 31; d++) DropdownMenuItem(value: d, child: Text('$d'))],
          onChanged: (v) => setState(() => day = v ?? 1),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('First due month'),
          subtitle: Text(fmtMonthFull(start)),
          trailing: const Icon(Icons.edit_calendar),
          onTap: () async {
            final m = await _pickMonth(start);
            if (m != null) setState(() => start = m);
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Last month (optional)'),
          subtitle: Text(end == null ? 'No end' : fmtMonthFull(end!)),
          trailing: end == null
              ? const Icon(Icons.edit_calendar)
              : IconButton(icon: const Icon(Icons.clear), onPressed: () => setState(() => end = null)),
          onTap: () async {
            final m = await _pickMonth(end ?? start);
            if (m != null) setState(() => end = m);
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Active'),
          value: active,
          onChanged: (v) => setState(() => active = v),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: !valid
              ? null
              : () {
                  if (end != null && end!.isBefore(start)) {
                    toast(context, 'Last month is before the first month');
                    return;
                  }
                  final r = widget.edit ??
                      Recurring(newId(), 0, 0, '', false, name: '', amount: 0, startMonth: monthKey(start));
                  r
                    ..name = _name.text.trim()
                    ..amount = amount
                    ..direction = dir
                    ..categoryId = cat
                    ..accountId = acc
                    ..everyMonths = every
                    ..day = day
                    ..startMonth = monthKey(start)
                    ..endMonth = end == null ? null : monthKey(end!)
                    ..active = active;
                  s.put(Col.recurring, r);
                  Navigator.pop(context);
                },
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          child: const Text('Save'),
        ),
      ]),
    );
  }
}
