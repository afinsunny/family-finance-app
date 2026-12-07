import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

const _pinKey = 'app_pin';
const _secure = FlutterSecureStorage();

class AppLock {
  static Future<String?> getPin() async {
    try {
      return await _secure.read(key: _pinKey);
    } catch (_) {
      return null;
    }
  }

  static Future<void> setPin(String? pin) async {
    if (pin == null) {
      await _secure.delete(key: _pinKey);
    } else {
      await _secure.write(key: _pinKey, value: pin);
    }
  }

  static Future<bool> biometric() async {
    try {
      final auth = LocalAuthentication();
      if (!await auth.isDeviceSupported()) return false;
      return await auth.authenticate(
          localizedReason: 'Unlock Family Finance', persistAcrossBackgrounding: true);
    } catch (_) {
      return false;
    }
  }
}

class LockScreen extends StatefulWidget {
  final VoidCallback onUnlocked;
  const LockScreen({super.key, required this.onUnlocked});
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _pin = TextEditingController();
  String? error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bio());
  }

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _bio() async {
    if (await AppLock.biometric()) widget.onUnlocked();
  }

  Future<void> _check() async {
    final p = await AppLock.getPin();
    if (p == null || p == _pin.text) {
      widget.onUnlocked();
    } else {
      setState(() {
        error = 'Wrong PIN';
        _pin.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.lock_outline, size: 56, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 16),
              Text('Family Finance is locked', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 24),
              SizedBox(
                width: 220,
                child: TextField(
                  controller: _pin,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  maxLength: 8,
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(labelText: 'App PIN', errorText: error, border: const OutlineInputBorder()),
                  onSubmitted: (_) => _check(),
                ),
              ),
              FilledButton(onPressed: _check, child: const Text('Unlock')),
              const SizedBox(height: 12),
              TextButton.icon(onPressed: _bio, icon: const Icon(Icons.fingerprint), label: const Text('Use fingerprint')),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Asks for a new PIN twice. Returns it, or null if cancelled.
Future<String?> askNewPin(BuildContext context) async {
  final a = TextEditingController(), b = TextEditingController();
  String? err;
  final r = await showDialog<String>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setS) => AlertDialog(
        title: const Text('Set app PIN'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              controller: a,
              obscureText: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              maxLength: 8,
              decoration: const InputDecoration(labelText: 'PIN (4–8 digits)')),
          TextField(
              controller: b,
              obscureText: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              maxLength: 8,
              decoration: InputDecoration(labelText: 'Repeat PIN', errorText: err)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (a.text.length < 4) {
                setS(() => err = 'Use at least 4 digits');
              } else if (a.text != b.text) {
                setS(() => err = 'PINs do not match');
              } else {
                Navigator.pop(c, a.text);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  return r;
}
