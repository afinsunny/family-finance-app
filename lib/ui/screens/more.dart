import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../data/backup.dart';
import '../../models/models.dart';
import '../../sync/drive_sync.dart';
import '../scope.dart';
import '../widgets/common.dart';
import 'categories.dart';
import 'lock.dart';
import 'wealth_screen.dart';

const secure = FlutterSecureStorage();
const claudeKeyName = 'claude_api_key';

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
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, runSpacing: 4, children: [
            const Padding(padding: EdgeInsets.only(right: 12), child: Text('Used by')),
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
      const SyncCard(),
      SectionCard(
        title: 'Settings',
        child: Column(children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.trending_up),
            title: const Text('Expected returns'),
            subtitle: Text('Equity ${s.settings.returnEquity}% · Hybrid ${s.settings.returnHybrid}% · Debt ${s.settings.returnDebt}%'),
            onTap: () => showRatesDialog(context),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.auto_awesome_outlined),
            title: const Text('Claude API key (optional)'),
            subtitle: const Text('Reads bills more accurately. Without it the phone reads them offline.'),
            onTap: () => _claudeKey(context),
          ),
        ]),
      ),
      SectionCard(
        title: 'Backup',
        child: Column(children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.upload_file),
            title: const Text('Export backup'),
            subtitle: const Text('Everything, as a JSON file you can keep in Drive or WhatsApp'),
            onTap: () => _shareText(context, 'family-finance-backup-${dayKey(today())}.json', exportBackupJson(s)),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.table_chart_outlined),
            title: const Text('Export entries as CSV'),
            subtitle: const Text('Opens in Excel or Google Sheets'),
            onTap: () => _shareText(context, 'family-finance-entries-${dayKey(today())}.csv', exportCsv(s)),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.download),
            title: const Text('Import backup'),
            subtitle: const Text('From this app (merged, nothing deleted) or the old budget page'),
            onTap: () => _import(context),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.cleaning_services_outlined),
            title: const Text('History cleanup'),
            subtitle: const Text('Export, then remove old entries to keep the app fast'),
            onTap: () => _cleanup(context),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.all(16),
        child: Text('${s.data.recordCount} records on this phone', style: Theme.of(context).textTheme.bodySmall),
      ),
    ]);
  }

  Future<void> _claudeKey(BuildContext context) async {
    final c = TextEditingController(text: await secure.read(key: claudeKeyName) ?? '');
    if (!context.mounted) return;
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Claude API key'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Optional. Get one at console.anthropic.com. It is stored only on this phone, and each scan costs a little.'),
          const SizedBox(height: 12),
          TextField(controller: c, obscureText: true, decoration: const InputDecoration(labelText: 'sk-ant-…', border: OutlineInputBorder())),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, ''), child: const Text('Remove')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (v == null) return;
    if (v.isEmpty) {
      await secure.delete(key: claudeKeyName);
    } else {
      await secure.write(key: claudeKeyName, value: v);
    }
    if (context.mounted) toast(context, v.isEmpty ? 'Key removed' : 'Key saved');
  }

  Future<void> _import(BuildContext context) async {
    final s = StoreScope.read(context);
    final f = await FilePicker.pickFile(type: FileType.any);
    if (f == null || !context.mounted) return;
    try {
      final msg = importBackup(s, utf8.decode(await f.readAsBytes(), allowMalformed: true));
      if (context.mounted) toast(context, msg);
    } on FormatException catch (e) {
      if (context.mounted) toast(context, e.message);
    }
  }

  Future<void> _cleanup(BuildContext context) async {
    final s = StoreScope.read(context);
    final years = await showDialog<int>(
      context: context,
      builder: (d) => SimpleDialog(title: const Text('Remove entries older than'), children: [
        for (final y in [1, 2, 3])
          SimpleDialogOption(onPressed: () => Navigator.pop(d, y), child: Text('$y year${y > 1 ? 's' : ''}')),
      ]),
    );
    if (years == null || !context.mounted) return;
    final now = today();
    final cutoff = DateTime(now.year - years, now.month, 1);
    final n = s.txns.where((t) => parseDayKey(t.date).isBefore(cutoff)).length;
    final st = s.settings..lastCleanupReminder = dayKey(now);
    s.put(Col.settings, st);
    if (n == 0) {
      toast(context, 'Nothing older than ${fmtDate(cutoff)}.');
      return;
    }
    await _shareText(context, 'family-finance-before-${dayKey(cutoff)}.json', exportBackupJson(s));
    if (!context.mounted) return;
    final ok = await confirm(context, 'Remove $n old entries?',
        'A full backup was just exported. Entries before ${fmtDate(cutoff)} are removed on both phones. Balances stay the same.',
        ok: 'Remove', danger: true);
    if (!ok) return;
    final removed = cleanupBefore(s, cutoff);
    if (context.mounted) toast(context, 'Removed $removed entries');
  }

  Future<void> _shareText(BuildContext context, String name, String text) async {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/$name');
    await f.writeAsString(text);
    await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], subject: name));
  }
}

class SyncCard extends StatefulWidget {
  const SyncCard({super.key});
  @override
  State<SyncCard> createState() => _SyncCardState();
}

class _SyncCardState extends State<SyncCard> {
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final sync = SyncService.instance;
    if (sync == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        final d = s.device;
        final last = d.lastSyncAt == null ? 'never' : fmtDateTime(DateTime.fromMillisecondsSinceEpoch(d.lastSyncAt!));
        return SectionCard(
          title: 'Sync between phones',
          trailing: const SyncChip(),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!d.syncOn) ...[
              const Text('Sign in with the shared Google account on both phones. Data is kept in a hidden app folder in Google Drive.'),
              const SizedBox(height: 8),
              TextFormField(
                initialValue: d.driveClientId,
                decoration: const InputDecoration(labelText: 'Web client ID (from Google Cloud)', border: OutlineInputBorder()),
                onChanged: (v) {
                  d.driveClientId = v.trim();
                  s.saveDevice();
                },
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: busy
                    ? null
                    : () async {
                        setState(() => busy = true);
                        final err = await sync.signIn();
                        if (!mounted) return;
                        setState(() => busy = false);
                        toast(this.context, err ?? 'Signed in. Syncing…');
                      },
                icon: const Icon(Icons.login),
                label: const Text('Sign in with Google'),
              ),
            ] else ...[
              Text('${d.syncEmail ?? 'Signed in'} · last sync $last'),
              if (d.pendingChanges > 0) Text('${d.pendingChanges} changes waiting to upload'),
              if (sync.message != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(sync.message!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: sync.state == SyncState.syncing ? null : () => sync.sync(force: true),
                    icon: const Icon(Icons.sync),
                    label: const Text('Sync now'),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(onPressed: () => sync.signOut(), child: const Text('Sign out')),
              ]),
            ],
          ]),
        );
      },
    );
  }
}

/// Small status chip: Synced / Pending / Offline. Tap to sync now.
class SyncChip extends StatelessWidget {
  const SyncChip({super.key});
  @override
  Widget build(BuildContext context) {
    final sync = SyncService.instance;
    if (sync == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final (label, icon, color) = switch (sync.state) {
          SyncState.off => ('Not synced', Icons.cloud_off_outlined, cs.outline),
          SyncState.syncing => ('Syncing', Icons.sync, cs.primary),
          SyncState.synced => ('Synced', Icons.cloud_done_outlined, const Color(0xFF16A34A)),
          SyncState.pending => ('Pending', Icons.cloud_upload_outlined, const Color(0xFFEA580C)),
          SyncState.offline => ('Offline', Icons.cloud_off_outlined, cs.outline),
          SyncState.error => ('Sync issue', Icons.error_outline, cs.error),
        };
        return ActionChip(
          avatar: Icon(icon, size: 16, color: color),
          label: Text(label, style: TextStyle(color: color, fontSize: 12)),
          visualDensity: VisualDensity.compact,
          onPressed: () {
            if (sync.state == SyncState.off) {
              toast(context, 'Set up sync under More');
            } else {
              sync.sync(force: true);
            }
          },
        );
      },
    );
  }
}
