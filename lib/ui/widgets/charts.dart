import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../logic/calc.dart';
import '../scope.dart';
import 'summary_cards.dart';

/// Jan–Dec income vs expenses for one year. Tap a month to open it.
class YearBars extends StatelessWidget {
  final int year;
  final PersonFilter person;
  final ValueChanged<DateTime> onMonth;
  const YearBars({super.key, required this.year, required this.person, required this.onMonth});

  @override
  Widget build(BuildContext context) {
    final calc = context.calc;
    final cs = Theme.of(context).colorScheme;
    final inc = <int>[], exp = <int>[];
    for (var m = 1; m <= 12; m++) {
      final r = DateRange.month(DateTime(year, m));
      inc.add(calc.incomeTotal(r, person));
      exp.add(calc.expenseTotal(r, person));
    }
    final maxV = [...inc, ...exp].fold<int>(0, math.max);
    if (maxV == 0) {
      return const SizedBox(height: 60, child: Center(child: Text('No entries in this year yet.')));
    }
    const months = 'JFMAMJJASOND';
    return Column(children: [
      SizedBox(
        height: 190,
        child: BarChart(
          BarChartData(
            maxY: maxV * 1.15,
            alignment: BarChartAlignment.spaceAround,
            gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                getDrawingHorizontalLine: (_) => FlLine(color: cs.outlineVariant.withValues(alpha: .4), strokeWidth: 1)),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 44,
                  getTitlesWidget: (v, meta) => v == meta.max
                      ? const SizedBox.shrink()
                      : Text(inrCompact((v).round()), style: const TextStyle(fontSize: 10)),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  getTitlesWidget: (v, meta) => Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(months[v.toInt()], style: const TextStyle(fontSize: 11)),
                  ),
                ),
              ),
            ),
            barTouchData: BarTouchData(
              touchTooltipData: BarTouchTooltipData(
                getTooltipColor: (_) => cs.inverseSurface,
                getTooltipItem: (g, gi, rod, ri) => BarTooltipItem(
                  '${ri == 0 ? 'In' : 'Out'} ${inr(rod.toY.round())}',
                  TextStyle(color: cs.onInverseSurface, fontSize: 11),
                ),
              ),
              touchCallback: (e, r) {
                if (e is FlTapUpEvent && r?.spot != null) onMonth(DateTime(year, r!.spot!.touchedBarGroupIndex + 1));
              },
            ),
            barGroups: [
              for (var i = 0; i < 12; i++)
                BarChartGroupData(x: i, barsSpace: 2, barRods: [
                  BarChartRodData(toY: inc[i].toDouble(), color: incomeColor, width: 7, borderRadius: BorderRadius.circular(2)),
                  BarChartRodData(toY: exp[i].toDouble(), color: spentColor, width: 7, borderRadius: BorderRadius.circular(2)),
                ]),
            ],
          ),
          duration: const Duration(milliseconds: 400),
        ),
      ),
      const SizedBox(height: 6),
      const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        _Legend(incomeColor, 'Income'),
        SizedBox(width: 16),
        _Legend(spentColor, 'Expenses'),
        SizedBox(width: 16),
        Text('Tap a month to open it', style: TextStyle(fontSize: 11)),
      ]),
    ]);
  }
}

class _Legend extends StatelessWidget {
  final Color c;
  final String t;
  const _Legend(this.c, this.t);
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 4),
        Text(t, style: const TextStyle(fontSize: 11)),
      ]);
}

/// Donut of spending by category. Tap a slice to open that category.
class CategoryDonut extends StatefulWidget {
  final List<MapEntry<String, int>> ranked;
  final ValueChanged<String> onCategory;
  const CategoryDonut({super.key, required this.ranked, required this.onCategory});
  @override
  State<CategoryDonut> createState() => _CategoryDonutState();
}

class _CategoryDonutState extends State<CategoryDonut> {
  int touched = -1;
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final ranked = widget.ranked;
    final total = ranked.fold<int>(0, (a, e) => a + e.value);
    final shown = ranked.take(8).toList();
    final rest = ranked.skip(8).fold<int>(0, (a, e) => a + e.value);
    final label = touched >= 0 && touched < shown.length
        ? (s.category(shown[touched].key)?.name ?? 'Other')
        : 'Total';
    final value = touched >= 0 && touched < shown.length ? shown[touched].value : total;
    return SizedBox(
      height: 210,
      child: Stack(alignment: Alignment.center, children: [
        PieChart(
          PieChartData(
            sectionsSpace: 2,
            centerSpaceRadius: 62,
            pieTouchData: PieTouchData(touchCallback: (e, r) {
              final i = r?.touchedSection?.touchedSectionIndex ?? -1;
              if (e is FlTapUpEvent && i >= 0 && i < shown.length) {
                widget.onCategory(shown[i].key);
              }
              if (e.isInterestedForInteractions) {
                if (i != touched) setState(() => touched = i);
              } else if (touched != -1) {
                setState(() => touched = -1);
              }
            }),
            sections: [
              for (var i = 0; i < shown.length; i++)
                PieChartSectionData(
                  value: shown[i].value.toDouble(),
                  color: Color(s.category(shown[i].key)?.color ?? 0xFF94A3B8),
                  radius: i == touched ? 38 : 30,
                  showTitle: false,
                ),
              if (rest > 0)
                PieChartSectionData(value: rest.toDouble(), color: Colors.grey, radius: 30, showTitle: false),
            ],
          ),
          duration: const Duration(milliseconds: 350),
        ),
        SizedBox(
          width: 110,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall),
            FittedBox(fit: BoxFit.scaleDown, child: Text(inr(value), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
            if (total > 0 && label != 'Total')
              Text('${(value / total * 100).toStringAsFixed(0)}%', style: Theme.of(context).textTheme.labelSmall),
          ]),
        ),
      ]),
    );
  }
}
