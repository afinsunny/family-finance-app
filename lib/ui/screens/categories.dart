import 'package:material_ui/material_ui.dart';

import '../../core/fuzzy.dart';
import '../../data/store.dart';
import '../../models/models.dart';
import '../icons.dart';
import '../scope.dart';
import '../widgets/category_picker.dart';
import '../widgets/common.dart';

class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});
  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  CatKind kind = CatKind.expense;
  bool showArchived = false;

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final all = s.categories.where((c) => c.kind == kind && (showArchived || !c.archived)).toList();
    final tops = all.where((c) => c.isTop).toList()..sort((a, b) => a.name.compareTo(b.name));
    final counts = <String, int>{};
    for (final t in s.txns) {
      final id = s.category(t.categoryId)?.id;
      if (id != null) counts[id] = (counts[id] ?? 0) + 1;
    }
    Widget tile(Category c, {bool sub = false}) => ListTile(
          contentPadding: EdgeInsets.only(left: sub ? 40 : 16, right: 8),
          leading: CategoryAvatar(c, size: sub ? 30 : 36),
          title: Text(c.name,
              style: TextStyle(color: c.archived ? Theme.of(context).disabledColor : null)),
          subtitle: Text('${counts[c.id] ?? 0} entries${c.archived ? ' · archived' : ''}'),
          trailing: const Icon(Icons.edit_outlined, size: 20),
          onTap: () => showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              showDragHandle: true,
              builder: (_) => CategoryEditSheet(edit: c)),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Categories'), actions: [
        IconButton(
          tooltip: showArchived ? 'Hide archived' : 'Show archived',
          icon: Icon(showArchived ? Icons.inventory_2 : Icons.inventory_2_outlined),
          onPressed: () => setState(() => showArchived = !showArchived),
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            showDragHandle: true,
            builder: (_) => CategoryEditSheet(kind: kind)),
        icon: const Icon(Icons.add),
        label: const Text('New category'),
      ),
      body: ListView(padding: const EdgeInsets.only(bottom: 96), children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: SegmentedButton<CatKind>(
            segments: const [
              ButtonSegment(value: CatKind.expense, label: Text('Expense')),
              ButtonSegment(value: CatKind.income, label: Text('Income')),
            ],
            selected: {kind},
            onSelectionChanged: (v) => setState(() => kind = v.first),
          ),
        ),
        for (final t in tops) ...[
          tile(t),
          for (final c in (all.where((c) => c.parentId == t.id).toList()..sort((a, b) => a.name.compareTo(b.name))))
            tile(c, sub: true),
        ],
      ]),
    );
  }
}

class CategoryEditSheet extends StatefulWidget {
  final Category? edit;
  final CatKind kind;
  const CategoryEditSheet({super.key, this.edit, this.kind = CatKind.expense});
  @override
  State<CategoryEditSheet> createState() => _CategoryEditSheetState();
}

class _CategoryEditSheetState extends State<CategoryEditSheet> {
  final _name = TextEditingController();
  String icon = 'category';
  int color = kColors.first;
  String? parentId;
  bool archived = false;

  @override
  void initState() {
    super.initState();
    final c = widget.edit;
    if (c != null) {
      _name.text = c.name;
      icon = c.icon;
      color = c.color;
      parentId = c.parentId;
      archived = c.archived;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  CatKind get kind => widget.edit?.kind ?? widget.kind;

  Future<void> _merge() async {
    final s = StoreScope.read(context);
    final c = widget.edit!;
    final target = await pickCategory(context, kind: kind, title: 'Merge "${c.name}" into…');
    if (target == null || target == c.id || !mounted) return;
    final into = s.category(target)!;
    final n = s.txns.where((t) => t.categoryId == c.id).length;
    final ok = await confirm(context, 'Merge into "${into.name}"?',
        '$n entries, budgets, recurring payments and subcategories of "${c.name}" move to "${into.name}". "${c.name}" is then removed.',
        ok: 'Merge');
    if (!ok || !mounted) return;
    s.mergeCategory(c.id, target);
    Navigator.pop(context);
    toast(context, 'Merged into ${into.name}');
  }

  void _save() {
    final s = StoreScope.read(context);
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final others = s.categories.where((x) => x.kind == kind && x.id != widget.edit?.id);
    final same = others.where((x) => normalizeName(x.name) == normalizeName(name));
    if (same.isNotEmpty) {
      toast(context, '"${same.first.name}" already exists. Use Merge to combine them.');
      return;
    }
    if (widget.edit == null) {
      final dup = findDuplicate(others.toList(), name);
      if (dup != null) {
        confirm(context, 'Similar category exists', '"${dup.name}" looks like the same thing. Create "$name" anyway?',
                ok: 'Create anyway')
            .then((ok) {
          if (ok && mounted) _write(name);
        });
        return;
      }
    }
    _write(name);
  }

  void _write(String name) {
    final s = StoreScope.read(context);
    final c = widget.edit ?? Category(newId(), 0, 0, '', false, name: name, kind: kind);
    final hasSubs = s.categories.any((x) => x.parentId == c.id);
    c
      ..name = name
      ..icon = icon
      ..color = color
      ..parentId = hasSubs ? null : parentId
      ..archived = archived;
    s.put(Col.categories, c);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final c = widget.edit;
    final hasSubs = c != null && s.categories.any((x) => x.parentId == c.id);
    final tops = s.categories
        .where((x) => x.isTop && x.kind == kind && x.id != c?.id && !x.archived)
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(c == null ? 'New category' : 'Edit category', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Name', border: OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          if (!hasSubs)
            DropdownButtonFormField<String?>(
              initialValue: tops.any((t) => t.id == parentId) ? parentId : null,
              decoration: const InputDecoration(labelText: 'Put it under'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Nothing (main category)')),
                for (final t in tops) DropdownMenuItem(value: t.id, child: Text(t.name)),
              ],
              onChanged: (v) => setState(() => parentId = v),
            )
          else
            const Text('This category has subcategories, so it stays a main category.'),
          const SizedBox(height: 12),
          Text('Colour', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in kColors)
              GestureDetector(
                onTap: () => setState(() => color = k),
                child: CircleAvatar(
                  radius: 16,
                  backgroundColor: Color(k),
                  child: color == k ? const Icon(Icons.check, color: Colors.white, size: 18) : null,
                ),
              ),
          ]),
          const SizedBox(height: 12),
          Text('Icon', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 6),
          Wrap(spacing: 4, runSpacing: 4, children: [
            for (final e in kIcons.entries)
              IconButton(
                isSelected: icon == e.key,
                style: IconButton.styleFrom(
                    backgroundColor: icon == e.key ? Color(color).withValues(alpha: 0.2) : null),
                icon: Icon(e.value, color: icon == e.key ? Color(color) : null),
                onPressed: () => setState(() => icon = e.key),
              ),
          ]),
          if (c != null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Archived'),
              subtitle: const Text('Hidden from pickers; past entries stay in reports'),
              value: archived,
              onChanged: (v) => setState(() => archived = v),
            ),
          const SizedBox(height: 8),
          Row(children: [
            if (c != null) OutlinedButton.icon(onPressed: _merge, icon: const Icon(Icons.merge), label: const Text('Merge…')),
            const Spacer(),
            FilledButton(onPressed: _name.text.trim().isEmpty ? null : _save, child: const Text('Save')),
          ]),
        ]),
      ),
    );
  }
}
