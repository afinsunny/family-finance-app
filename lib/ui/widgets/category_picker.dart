import 'package:material_ui/material_ui.dart';

import '../../core/fuzzy.dart';
import '../../data/store.dart';
import '../../logic/calc.dart';
import '../../models/models.dart';
import '../icons.dart';
import '../scope.dart';
import 'common.dart';

/// Opens the searchable category picker. Returns the chosen category id.
Future<String?> pickCategory(BuildContext context, {CatKind kind = CatKind.expense, String? title}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _CategoryPicker(kind: kind, title: title),
  );
}

/// Scores categories against a query. Exposed for tests.
List<(Category, double)> searchCategories(List<Category> cats, String query) {
  final q = query.trim();
  if (q.isEmpty) return [];
  final nq = normalizeName(q);
  final out = <(Category, double)>[];
  for (final c in cats) {
    final n = normalizeName(c.name);
    double score;
    if (n == nq) {
      score = 1;
    } else if (n.startsWith(nq)) {
      score = 0.95;
    } else if (n.split(' ').any((w) => w.startsWith(nq))) {
      score = 0.9;
    } else if (n.contains(nq)) {
      score = 0.85;
    } else {
      score = nameSimilarity(q, c.name);
    }
    if (score >= 0.55) out.add((c, score));
  }
  out.sort((a, b) => b.$2.compareTo(a.$2));
  return out;
}

/// The closest existing category that looks like a duplicate of [name], if any.
Category? findDuplicate(List<Category> cats, String name) {
  Category? best;
  var bestScore = 0.0;
  for (final c in cats) {
    final s = nameSimilarity(name, c.name);
    if (s > bestScore) {
      bestScore = s;
      best = c;
    }
  }
  return bestScore >= 0.8 ? best : null;
}

class _CategoryPicker extends StatefulWidget {
  final CatKind kind;
  final String? title;
  const _CategoryPicker({required this.kind, this.title});
  @override
  State<_CategoryPicker> createState() => _CategoryPickerState();
}

class _CategoryPickerState extends State<_CategoryPicker> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    final calc = Calc(store);
    final all = store.categories.where((c) => c.kind == widget.kind && !c.archived).toList();
    final query = _q.text.trim();
    final results = searchCategories(all, query);
    final exact = results.isNotEmpty && results.first.$2 >= 1;
    final dup = (!exact && query.isNotEmpty) ? findDuplicate(all, query) : null;

    Widget tile(Category c, {bool indent = false}) {
      final parent = c.parentId == null ? null : store.category(c.parentId);
      return ListTile(
        contentPadding: EdgeInsets.only(left: indent ? 40 : 16, right: 16),
        leading: CategoryAvatar(c, size: indent ? 30 : 36),
        title: Text(c.name),
        subtitle: (query.isNotEmpty && parent != null) ? Text(parent.name) : null,
        onTap: () => Navigator.pop(context, c.id),
      );
    }

    final children = <Widget>[
      ListTile(
        leading: const CircleAvatar(child: Icon(Icons.add)),
        title: Text(query.isEmpty ? '+ New category' : '+ New category "$query"'),
        onTap: () async {
          final id = await createCategoryFlow(context, query, widget.kind);
          if (id != null && context.mounted) Navigator.pop(context, id);
        },
      ),
    ];
    if (query.isEmpty) {
      final recent = calc.recentCategories(widget.kind);
      if (recent.isNotEmpty) {
        children.add(const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 4), child: Text('Recent', style: TextStyle(fontWeight: FontWeight.w600))));
        children.add(Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(spacing: 8, runSpacing: 4, children: [
            for (final c in recent)
              ActionChip(
                avatar: Icon(iconFor(c.icon), size: 18, color: Color(c.color)),
                label: Text(c.name),
                onPressed: () => Navigator.pop(context, c.id),
              ),
          ]),
        ));
        children.add(const Divider(height: 24));
      }
      final tops = all.where((c) => c.isTop).toList()..sort((a, b) => a.name.compareTo(b.name));
      for (final t in tops) {
        children.add(tile(t));
        final subs = all.where((c) => c.parentId == t.id).toList()..sort((a, b) => a.name.compareTo(b.name));
        for (final s in subs) {
          children.add(tile(s, indent: true));
        }
      }
    } else {
      if (dup != null) {
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text('Did you mean "${dup.name}"?',
              style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600)),
        ));
        children.add(tile(dup));
        children.add(const Divider());
      }
      for (final (c, _) in results) {
        if (c.id == dup?.id) continue;
        children.add(tile(c));
      }
    }

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            controller: _q,
            autofocus: false,
            decoration: InputDecoration(
              hintText: widget.title ?? 'Search or type a new category',
              prefixIcon: const Icon(Icons.search),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
        Expanded(child: ListView(controller: scroll, children: children)),
      ]),
    );
  }
}

/// One small dialog: type a name (similar existing ones are offered instead),
/// optionally choose a main category, Create. Returns the new or chosen id.
Future<String?> createCategoryFlow(BuildContext context, String name, CatKind kind) async {
  final store = StoreScope.read(context);
  final all = store.categories.where((c) => c.kind == kind && !c.archived).toList();
  final tops = all.where((c) => c.isTop).toList()..sort((a, b) => a.name.compareTo(b.name));
  final ctl = TextEditingController(text: name.trim());
  String? parentId;
  final result = await showDialog<String>(
    context: context,
    builder: (c) => StatefulBuilder(builder: (c, setS) {
      final typed = ctl.text.trim();
      final dup = typed.isEmpty ? null : findDuplicate(all, typed);
      final exact = dup != null && normalizeName(dup.name) == normalizeName(typed);
      return AlertDialog(
        title: const Text('New category'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            controller: ctl,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Name', border: OutlineInputBorder()),
            onChanged: (_) => setS(() {}),
          ),
          if (dup != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ActionChip(
                avatar: Icon(iconFor(dup.icon), size: 16, color: Color(dup.color)),
                label: Text(exact ? '"${dup.name}" exists, use it' : 'Use "${dup.name}" instead'),
                onPressed: () => Navigator.pop(c, dup.id),
              ),
            ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String?>(
            initialValue: parentId,
            decoration: const InputDecoration(labelText: 'Under (optional)'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Nothing (main category)')),
              for (final t in tops) DropdownMenuItem(value: t.id, child: Text(t.name)),
            ],
            onChanged: (v) => setS(() => parentId = v),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(
            onPressed: typed.isEmpty || exact
                ? null
                : () {
                    final parent = store.category(parentId);
                    final cat = Category(newId(), 0, 0, '', false,
                        name: typed,
                        parentId: parentId,
                        kind: kind,
                        icon: parent?.icon ?? 'category',
                        color: parent?.color ?? kColors[store.categories.length % kColors.length]);
                    store.put(Col.categories, cat);
                    Navigator.pop(c, cat.id);
                  },
            child: const Text('Create'),
          ),
        ],
      );
    }),
  );
  return result;
}
