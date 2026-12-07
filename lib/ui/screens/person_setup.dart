import 'package:material_ui/material_ui.dart';

import '../scope.dart';

/// First launch on a phone: who uses it?
class PersonSetupScreen extends StatelessWidget {
  const PersonSetupScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final people = s.people.where((p) => p.role == 'me' || p.role == 'spouse').toList()
      ..sort((a, b) => a.role == 'me' ? -1 : 1);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Spacer(),
            Icon(Icons.family_restroom, size: 64, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 16),
            Text('Who uses this phone?',
                textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            const Text('Entries you add here are tagged with this name. You can change it later in More.',
                textAlign: TextAlign.center),
            const SizedBox(height: 32),
            for (final p in people)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: FilledButton.tonal(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                  onPressed: () {
                    s.device.personId = p.id;
                    s.saveDevice();
                  },
                  child: Text(p.name, style: const TextStyle(fontSize: 18)),
                ),
              ),
            const Spacer(),
          ]),
        ),
      ),
    );
  }
}
