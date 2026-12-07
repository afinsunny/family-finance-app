import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../data/store.dart';
import '../../logic/wealth.dart';
import '../../models/models.dart';
import '../scope.dart';
import '../widgets/common.dart';
import '../widgets/summary_cards.dart';

const assetTypes = {
  'fd': 'Fixed deposit',
  'rd': 'Recurring deposit',
  'gold': 'Gold',
  'property': 'Property',
  'vehicle': 'Vehicle',
  'chit': 'Chit fund',
  'ulip': 'ULIP / insurance',
  'other': 'Other',
};
const invTypes = {'equity': 'Equity fund', 'hybrid': 'Hybrid fund', 'debt': 'Debt fund'};

class WealthScreen extends StatelessWidget {
  const WealthScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final assets = s.assets..sort((a, b) => b.value.compareTo(a.value));
    final invs = s.investments..sort((a, b) => b.currentValue.compareTo(a.currentValue));
    final aTotal = assets.fold<int>(0, (x, a) => x + a.value);
    final iTotal = invs.fold<int>(0, (x, i) => x + i.currentValue);
    final proj = projection(s);
    return Scaffold(
      appBar: AppBar(title: const Text('Assets & investments'), actions: [
        IconButton(
            tooltip: 'Return rates', icon: const Icon(Icons.tune), onPressed: () => showRatesDialog(context)),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Add'),
        onPressed: () async {
          final kind = await showModalBottomSheet<String>(
              context: context,
              builder: (c) => SafeArea(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      ListTile(
                          leading: const Icon(Icons.savings_outlined),
                          title: const Text('Asset (FD, RD, gold, chit…)'),
                          onTap: () => Navigator.pop(c, 'a')),
                      ListTile(
                          leading: const Icon(Icons.trending_up),
                          title: const Text('Mutual fund / SIP'),
                          onTap: () => Navigator.pop(c, 'i')),
                    ]),
                  ));
          if (!context.mounted || kind == null) return;
          if (kind == 'a') {
            showAssetSheet(context);
          } else {
            showInvestmentSheet(context);
          }
        },
      ),
      body: ListView(padding: const EdgeInsets.only(bottom: 96), children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(child: SummaryCard(label: 'Assets', amount: aTotal, color: remainingColor, icon: Icons.account_balance)),
            const SizedBox(width: 8),
            Expanded(child: SummaryCard(label: 'Investments', amount: iTotal, color: incomeColor, icon: Icons.trending_up)),
          ]),
        ),
        SectionCard(
          title: 'Next 20 years (estimate)',
          child: proj.last.value == 0
              ? const Text('Add investments, SIPs or FDs/RDs with a rate to see a projection.')
              : _ProjectionChart(points: proj),
        ),
        SectionCard(
          title: 'Mutual funds & SIPs',
          child: invs.isEmpty
              ? const Text('None yet.')
              : Column(children: [
                  for (final i in invs)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(i.name),
                      subtitle: Text([
                        invTypes[i.type] ?? i.type,
                        if (i.sip > 0) 'SIP ${inr(i.sip)} on ${i.sipDay}',
                        if (i.invested > 0) 'put in ${inr(i.invested)}',
                      ].join(' · ')),
                      trailing: Text(inr(i.currentValue), style: const TextStyle(fontWeight: FontWeight.w600)),
                      onTap: () => showInvestmentSheet(context, edit: i),
                    ),
                ]),
        ),
        SectionCard(
          title: 'Assets',
          child: assets.isEmpty
              ? const Text('None yet.')
              : Column(children: [
                  for (final a in assets)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(a.name),
                      subtitle: Text([
                        assetTypes[a.type] ?? a.type,
                        if (a.rate > 0) '${a.rate}%',
                        if (a.monthly > 0) '${inr(a.monthly)}/month',
                        if (a.maturity != null) 'matures ${fmtDate(parseDayKey(a.maturity!))}',
                      ].join(' · ')),
                      trailing: Text(inr(a.value), style: const TextStyle(fontWeight: FontWeight.w600)),
                      onTap: () => showAssetSheet(context, edit: a),
                    ),
                ]),
        ),
      ]),
    );
  }
}

class _ProjectionChart extends StatelessWidget {
  final List<ProjectionPoint> points;
  const _ProjectionChart({required this.points});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final maxV = points.last.value.toDouble();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: 180,
        child: LineChart(LineChartData(
          minY: 0,
          maxY: maxV * 1.1,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: const AxisTitles(),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: 5,
                getTitlesWidget: (v, m) => Text('${v.toInt()}y', style: const TextStyle(fontSize: 11)),
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => cs.inverseSurface,
              getTooltipItems: (spots) => [
                for (final sp in spots)
                  LineTooltipItem(
                    '${sp.barIndex == 0 ? 'Value' : 'Put in'} ${inrCompact((sp.y).round())}',
                    TextStyle(color: cs.onInverseSurface, fontSize: 12),
                  ),
              ],
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: [for (final p in points) FlSpot(p.year.toDouble(), p.value.toDouble())],
              color: incomeColor,
              barWidth: 3,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(show: true, color: incomeColor.withValues(alpha: 0.12)),
            ),
            LineChartBarData(
              spots: [for (final p in points) FlSpot(p.year.toDouble(), p.invested.toDouble())],
              color: cs.outline,
              barWidth: 2,
              dashArray: [4, 4],
              dotData: const FlDotData(show: false),
            ),
          ],
        )),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final y in [5, 10, 15, 20])
          if (y < points.length)
            Chip(label: Text('$y yrs: ${inrCompact(points[y].value)}')),
      ]),
      const SizedBox(height: 4),
      Text(
        'Estimate only. Assumes SIPs continue and returns of equity ${context.store.settings.returnEquity}%, '
        'hybrid ${context.store.settings.returnHybrid}%, debt ${context.store.settings.returnDebt}% a year. '
        'Dashed line is the money put in.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ]);
  }
}

Future<void> showRatesDialog(BuildContext context) async {
  final s = StoreScope.read(context);
  final st = s.settings;
  final c = [
    TextEditingController(text: '${st.returnEquity}'),
    TextEditingController(text: '${st.returnHybrid}'),
    TextEditingController(text: '${st.returnDebt}'),
  ];
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Expected return a year'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        for (final (i, l) in [(0, 'Equity %'), (1, 'Hybrid %'), (2, 'Debt %')])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
              controller: c[i],
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: l, border: const OutlineInputBorder()),
            ),
          ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Save')),
      ],
    ),
  );
  if (ok == true) {
    double p(TextEditingController t, double f) => (double.tryParse(t.text.trim()) ?? f).clamp(0, 40).toDouble();
    st.returnEquity = p(c[0], st.returnEquity);
    st.returnHybrid = p(c[1], st.returnHybrid);
    st.returnDebt = p(c[2], st.returnDebt);
    s.put(Col.settings, st);
  }
  for (final t in c) {
    t.dispose();
  }
}

// ---------------- sheets ----------------
InputDecoration _dec(String l, {String? hint, String? prefix}) =>
    InputDecoration(labelText: l, hintText: hint, prefixText: prefix, border: const OutlineInputBorder());

final _num = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))];

Future<void> showAssetSheet(BuildContext context, {Asset? edit}) => showModalBottomSheet(
    context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => _AssetSheet(edit: edit));

Future<void> showInvestmentSheet(BuildContext context, {Investment? edit}) => showModalBottomSheet(
    context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => _InvSheet(edit: edit));

String _rs(int p) => p == 0 ? '' : '${p ~/ 100}';

class _AssetSheet extends StatefulWidget {
  final Asset? edit;
  const _AssetSheet({this.edit});
  @override
  State<_AssetSheet> createState() => _AssetSheetState();
}

class _AssetSheetState extends State<_AssetSheet> {
  late final _name = TextEditingController(text: widget.edit?.name ?? '');
  late final _value = TextEditingController(text: _rs(widget.edit?.value ?? 0));
  late final _rate = TextEditingController(text: (widget.edit?.rate ?? 0) == 0 ? '' : '${widget.edit!.rate}');
  late final _monthly = TextEditingController(text: _rs(widget.edit?.monthly ?? 0));
  late final _note = TextEditingController(text: widget.edit?.note ?? '');
  late String type = widget.edit?.type ?? 'fd';
  late String? owner = widget.edit?.ownerId;
  late DateTime? maturity = widget.edit?.maturity == null ? null : parseDayKey(widget.edit!.maturity!);

  @override
  void dispose() {
    for (final c in [_name, _value, _rate, _monthly, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final value = parseAmount(_value.text);
    final valid = _name.text.trim().isNotEmpty && value != null;
    final hasRate = const {'fd', 'rd', 'chit', 'ulip', 'other'}.contains(type);
    final hasMonthly = const {'rd', 'chit', 'ulip'}.contains(type);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.edit == null ? 'Add asset' : 'Edit asset', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final e in assetTypes.entries)
              ChoiceChip(label: Text(e.value), selected: type == e.key, onSelected: (_) => setState(() => type = e.key)),
          ]),
          const SizedBox(height: 12),
          TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: _dec('Name', hint: 'e.g. SBI FD'),
              onChanged: (_) => setState(() {})),
          const SizedBox(height: 12),
          TextField(
              controller: _value,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: _num,
              decoration: _dec('Current value', prefix: '₹ '),
              onChanged: (_) => setState(() {})),
          if (hasRate || hasMonthly) const SizedBox(height: 12),
          if (hasRate || hasMonthly)
            Row(children: [
              if (hasRate)
                Expanded(
                    child: TextField(
                        controller: _rate,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: _dec('Interest % a year'))),
              if (hasRate && hasMonthly) const SizedBox(width: 8),
              if (hasMonthly)
                Expanded(
                    child: TextField(
                        controller: _monthly,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: _num,
                        decoration: _dec('Monthly', prefix: '₹ '))),
            ]),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event),
            title: Text(maturity == null ? 'Maturity date (optional)' : 'Matures ${fmtDate(maturity!)}'),
            trailing: maturity == null
                ? null
                : IconButton(icon: const Icon(Icons.clear), onPressed: () => setState(() => maturity = null)),
            onTap: () async {
              final d = await showDatePicker(
                  context: context,
                  initialDate: maturity ?? today(),
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2080));
              if (d != null) setState(() => maturity = d);
            },
          ),
          Wrap(spacing: 6, children: [
            ChoiceChip(label: const Text('Joint'), selected: owner == null, onSelected: (_) => setState(() => owner = null)),
            for (final p in s.people.where((p) => p.role == 'me' || p.role == 'spouse'))
              ChoiceChip(label: Text(p.name), selected: owner == p.id, onSelected: (_) => setState(() => owner = p.id)),
          ]),
          const SizedBox(height: 12),
          TextField(controller: _note, decoration: _dec('Note (optional)')),
          const SizedBox(height: 16),
          Row(children: [
            if (widget.edit != null)
              TextButton.icon(
                icon: const Icon(Icons.delete_outline),
                label: const Text('Delete'),
                onPressed: () async {
                  if (await confirm(context, 'Delete ${widget.edit!.name}?', 'This removes it on both phones.', ok: 'Delete', danger: true)) {
                    s.remove(Col.assets, widget.edit!.id);
                    if (context.mounted) Navigator.pop(context);
                  }
                },
              ),
            const Spacer(),
            FilledButton(
              onPressed: !valid
                  ? null
                  : () {
                      final a = widget.edit ?? Asset(newId(), 0, 0, '', false, name: '');
                      a
                        ..name = _name.text.trim()
                        ..type = type
                        ..value = value
                        ..rate = hasRate ? (double.tryParse(_rate.text.trim()) ?? 0) : 0
                        ..monthly = hasMonthly ? (parseAmount(_monthly.text) ?? 0) : 0
                        ..maturity = maturity == null ? null : dayKey(maturity!)
                        ..ownerId = owner
                        ..note = _note.text.trim();
                      s.put(Col.assets, a);
                      Navigator.pop(context);
                    },
              child: const Text('Save'),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _InvSheet extends StatefulWidget {
  final Investment? edit;
  const _InvSheet({this.edit});
  @override
  State<_InvSheet> createState() => _InvSheetState();
}

class _InvSheetState extends State<_InvSheet> {
  late final _name = TextEditingController(text: widget.edit?.name ?? '');
  late final _invested = TextEditingController(text: _rs(widget.edit?.invested ?? 0));
  late final _value = TextEditingController(text: _rs(widget.edit?.currentValue ?? 0));
  late final _sip = TextEditingController(text: _rs(widget.edit?.sip ?? 0));
  late final _day = TextEditingController(text: '${widget.edit?.sipDay ?? 5}');
  late String type = widget.edit?.type ?? 'equity';

  @override
  void dispose() {
    for (final c in [_name, _invested, _value, _sip, _day]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final value = parseAmount(_value.text);
    final valid = _name.text.trim().isNotEmpty && value != null;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.edit == null ? 'Add fund' : 'Edit fund', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Wrap(spacing: 6, children: [
            for (final e in invTypes.entries)
              ChoiceChip(label: Text(e.value), selected: type == e.key, onSelected: (_) => setState(() => type = e.key)),
          ]),
          const SizedBox(height: 12),
          TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: _dec('Fund name'),
              onChanged: (_) => setState(() {})),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
                child: TextField(
                    controller: _value,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: _num,
                    decoration: _dec('Current value', prefix: '₹ '),
                    onChanged: (_) => setState(() {}))),
            const SizedBox(width: 8),
            Expanded(
                child: TextField(
                    controller: _invested,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: _num,
                    decoration: _dec('Put in so far', prefix: '₹ '))),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
                flex: 2,
                child: TextField(
                    controller: _sip,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: _num,
                    decoration: _dec('Monthly SIP', prefix: '₹ '))),
            const SizedBox(width: 8),
            Expanded(
                child: TextField(
                    controller: _day,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: _dec('SIP day'))),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            if (widget.edit != null)
              TextButton.icon(
                icon: const Icon(Icons.delete_outline),
                label: const Text('Delete'),
                onPressed: () async {
                  if (await confirm(context, 'Delete ${widget.edit!.name}?', 'This removes it on both phones.', ok: 'Delete', danger: true)) {
                    s.remove(Col.investments, widget.edit!.id);
                    if (context.mounted) Navigator.pop(context);
                  }
                },
              ),
            const Spacer(),
            FilledButton(
              onPressed: !valid
                  ? null
                  : () {
                      final i = widget.edit ?? Investment(newId(), 0, 0, '', false, name: '');
                      i
                        ..name = _name.text.trim()
                        ..type = type
                        ..currentValue = value
                        ..invested = parseAmount(_invested.text) ?? 0
                        ..sip = parseAmount(_sip.text) ?? 0
                        ..sipDay = (int.tryParse(_day.text) ?? 5).clamp(1, 28);
                      s.put(Col.investments, i);
                      Navigator.pop(context);
                    },
              child: const Text('Save'),
            ),
          ]),
        ]),
      ),
    );
  }
}
