import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../scope.dart';
import '../widgets/common.dart';
import 'categories.dart';
import 'lock.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  Future<void> _rename(BuildContext context, Person p) async {
    final c = TextEditingController(text: p.name);
    final name = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Name'),
        content: TextField(controller: c, autofocus: true, textCapitalization: TextCapitalization.words),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (name == null || name.isEmpty || !context.mounted) return;
    p.name = name;
    StoreScope.read(context).put(Col.people, p);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final spouses = s.people.where((p) => p.role == 'me' || p.role == 'spouse').toList()
      ..sort((a, b) => a.role == 'me' ? -1 : 1);
    return ListView(padding: const EdgeInsets.only(bottom: 96), children: [
      SectionCard(
        title: 'This phone',
        child: Column(children: [
          Row(children: [
            const Text('Used by'),
            const SizedBox(width: 12),
            for (final p in spouses)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(p.name),
                  selected: s.me == p.id,
                  onSelected: (_) {
                    s.device.personId = p.id;
                    s.saveDevice();
                  },
                ),
              ),
          ]),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('App lock'),
            subtitle: const Text('Fingerprint or app PIN when opening'),
            value: s.device.lockEnabled,
            onChanged: (v) async {
              if (v) {
                final pin = await askNewPin(context);
                if (pin == null) return;
                await AppLock.setPin(pin);
              } else {
                await AppLock.setPin(null);
              }
              s.device.lockEnabled = v;
              await s.saveDevice();
            },
          ),
          if (s.device.lockEnabled)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Change PIN'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final pin = await askNewPin(context);
                if (pin != null) {
                  await AppLock.setPin(pin);
                  if (context.mounted) toast(context, 'PIN changed');
                }
              },
            ),
          DropdownButtonFormField<String>(
            initialValue: s.device.themeMode,
            decoration: const InputDecoration(labelText: 'Theme'),
            items: const [
              DropdownMenuItem(value: 'system', child: Text('Follow phone')),
              DropdownMenuItem(value: 'light', child: Text('Light')),
              DropdownMenuItem(value: 'dark', child: Text('Dark')),
            ],
            onChanged: (v) {
              s.device.themeMode = v ?? 'system';
              s.saveDevice();
            },
          ),
        ]),
      ),
      SectionCard(
        title: 'Family',
        child: Column(children: [
          for (final p in spouses)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.person_outline),
              title: Text(p.name),
              trailing: const Icon(Icons.edit_outlined, size: 20),
              onTap: () => _rename(context, p),
            ),
        ]),
      ),
      SectionCard(
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.category_outlined),
          title: const Text('Categories'),
          subtitle: const Text('Add, rename, icon & colour, merge, archive'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CategoriesScreen())),
        ),
      ),
      SectionCard(
        title: 'Sync',
        child: Text(
            'Google Drive sync between your two phones arrives in Phase 3. Until then data stays on this phone (${s.data.recordCount} records, ${s.device.pendingChanges} changes waiting to sync).'),
      ),
    ]);
  }
}
