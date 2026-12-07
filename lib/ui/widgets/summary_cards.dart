import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';

const incomeColor = Color(0xFF10B981);
const spentColor = Color(0xFFF97316);
const remainingColor = Color(0xFF3B82F6);

/// A label, a large amount that shrinks to fit (never overlaps), and a trend.
class SummaryCard extends StatelessWidget {
  final String label;
  final int amount;
  final int? previous; // for the trend; null = no trend
  final Color color;
  final IconData icon;
  final bool higherIsGood;
  final VoidCallback? onTap;
  const SummaryCard(
      {super.key,
      required this.label,
      required this.amount,
      required this.color,
      required this.icon,
      this.previous,
      this.higherIsGood = true,
      this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    String? trend;
    Color? trendColor;
    final p = previous;
    if (p != null) {
      if (p == 0) {
        trend = amount == 0 ? 'Same as last month' : 'No data last month';
      } else {
        final pct = ((amount - p) / p.abs() * 100).round();
        final up = pct >= 0;
        trend = '${up ? '▲' : '▼'} ${pct.abs()}% vs last month';
        final good = up == higherIsGood;
        trendColor = pct == 0 ? cs.onSurfaceVariant : (good ? incomeColor : cs.error);
      }
    }
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(border: Border(left: BorderSide(color: color, width: 4))),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(label,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: t.labelLarge?.copyWith(color: cs.onSurfaceVariant)),
              ),
              if (onTap != null) Icon(Icons.chevron_right, size: 18, color: cs.onSurfaceVariant),
            ]),
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(inr(amount),
                    maxLines: 1, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700, color: color)),
              ),
            ),
            if (trend != null) ...[
              const SizedBox(height: 2),
              Text(trend,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodySmall?.copyWith(color: trendColor ?? cs.onSurfaceVariant)),
            ],
          ]),
        ),
      ),
    );
  }
}
