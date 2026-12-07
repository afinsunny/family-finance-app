import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../logic/calc.dart';
import '../../models/models.dart';
import '../icons.dart';

class SectionCard extends StatelessWidget {
  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry padding;
  const SectionCard({super.key, this.title, this.trailing, required this.child,
      this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 16)});
  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: Padding(
        padding: padding,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                Expanded(child: Text(title!, style: Theme.of(context).textTheme.titleMedium)),
                ?trailing,
              ]),
            ),
          child,
        ]),
      ),
    );
  }
}

class CategoryAvatar extends StatelessWidget {
  final Category? category;
  final double size;
  const CategoryAvatar(this.category, {super.key, this.size = 36});
  @override
  Widget build(BuildContext context) {
    final color = Color(category?.color ?? 0xFF94A3B8);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color.withValues(alpha: 0.15), shape: BoxShape.circle),
      child: Icon(iconFor(category?.icon ?? 'category'), color: color, size: size * 0.55),
    );
  }
}

class Stat extends StatelessWidget {
  final String label;
  final int paise;
  final Color? color;
  const Stat(this.label, this.paise, {super.key, this.color});
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: t.labelMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      const SizedBox(height: 2),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(inr(paise), style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: color)),
      ),
    ]);
  }
}

class BudgetBar extends StatelessWidget {
  final int spent;
  final int? budget;
  const BudgetBar({super.key, required this.spent, required this.budget});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final b = budget ?? 0;
    final r = b <= 0 ? 0.0 : spent / b;
    final color = r > 1 ? cs.error : (r >= .85 ? const Color(0xFFF59E0B) : const Color(0xFF10B981));
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: LinearProgressIndicator(
        value: b <= 0 ? 0 : r.clamp(0, 1).toDouble(),
        minHeight: 8,
        color: color,
        backgroundColor: cs.surfaceContainerHighest,
      ),
    );
  }
}

class AlertTile extends StatelessWidget {
  final Alert alert;
  const AlertTile(this.alert, {super.key});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (icon, color) = switch (alert.level) {
      AlertLevel.bad => (Icons.error_outline, cs.error),
      AlertLevel.warn => (Icons.warning_amber_rounded, const Color(0xFFF59E0B)),
      AlertLevel.info => (Icons.info_outline, cs.primary),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(alert.title, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(alert.detail, style: Theme.of(context).textTheme.bodySmall),
          ]),
        ),
      ]),
    );
  }
}

class EmptyNote extends StatelessWidget {
  final String text;
  const EmptyNote(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: Text(text,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ),
      );
}

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 2)));
}

Future<bool> confirm(BuildContext context, String title, String body, {String ok = 'OK', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: Theme.of(c).colorScheme.error) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(ok),
        ),
      ],
    ),
  );
  return r == true;
}
