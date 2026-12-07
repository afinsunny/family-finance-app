import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:flutter/widgets.dart' show WidgetsBinding, WidgetsBindingObserver, AppLifecycleState;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:path_provider/path_provider.dart';

import '../data/app_data.dart';
import '../data/store.dart';
import '../logic/cards.dart';

enum SyncState { off, syncing, synced, pending, offline, error }

/// Folder (inside the app's documents folder) that holds bill photos.
Future<Directory> billsDir() async {
  final d = Directory('${(await getApplicationDocumentsDirectory()).path}/bills');
  if (!await d.exists()) await d.create(recursive: true);
  return d;
}

/// Syncs this phone with the other phone through Google Drive's hidden
/// app-data folder. Each phone writes its own file (`device-<id>.json`) and
/// merges every other phone's file record by record, so nothing is lost even
/// if both phones were offline and edited at the same time.
class SyncService extends ChangeNotifier with WidgetsBindingObserver {
  static SyncService? instance;
  final Store store;
  SyncService(this.store);

  static const _scopes = [drive.DriveApi.driveAppdataScope];

  SyncState state = SyncState.off;
  String? message;
  GoogleSignInAccount? _account;
  bool _initialised = false;
  bool _busy = false;
  bool _again = false;
  Timer? _timer, _debounce;
  final Map<String, String> _seen = {}; // fileId -> modifiedTime already merged

  bool get configured => (store.device.driveClientId ?? '').trim().isNotEmpty;

  void start() {
    WidgetsBinding.instance.addObserver(this);
    store.addListener(_onStore);
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => sync());
    syncCardEmis(store);
    _refreshState();
    if (store.device.syncOn) sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    store.removeListener(_onStore);
    _timer?.cancel();
    _debounce?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) sync();
    if (state == AppLifecycleState.paused && store.device.pendingChanges > 0) sync();
  }

  void _onStore() {
    if (_busy) return;
    _refreshState();
    if (store.device.pendingChanges > 0 && store.device.syncOn) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(seconds: 4), sync);
    }
  }

  void _refreshState() {
    if (_busy) return;
    final next = !store.device.syncOn
        ? SyncState.off
        : (state == SyncState.offline || state == SyncState.error)
            ? state
            : (store.device.pendingChanges > 0 ? SyncState.pending : SyncState.synced);
    if (next != state) {
      state = next;
      notifyListeners();
    }
  }

  Future<void> _init() async {
    if (_initialised) return;
    await GoogleSignIn.instance.initialize(serverClientId: store.device.driveClientId!.trim());
    _initialised = true;
  }

  /// Interactive sign in from the settings screen.
  Future<String?> signIn() async {
    if (!configured) return 'Paste the Web client ID first.';
    try {
      await _init();
      _account = await GoogleSignIn.instance.authenticate();
      await _account!.authorizationClient.authorizeScopes(_scopes);
      store.device
        ..syncOn = true
        ..syncEmail = _account!.email;
      await store.saveDevice();
      await sync(force: true);
      return state == SyncState.error ? message : null;
    } on GoogleSignInException catch (e) {
      return e.code == GoogleSignInExceptionCode.canceled ? 'Sign in cancelled.' : 'Sign in failed: ${e.description ?? e.code.name}';
    } catch (e) {
      return 'Sign in failed: $e';
    }
  }

  Future<void> signOut() async {
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    _account = null;
    store.device
      ..syncOn = false
      ..syncEmail = null;
    await store.saveDevice();
    state = SyncState.off;
    notifyListeners();
  }

  Future<drive.DriveApi?> _api({bool interactive = false}) async {
    await _init();
    _account ??= await GoogleSignIn.instance.attemptLightweightAuthentication();
    final acc = _account;
    if (acc == null) {
      message = 'Signed out. Open More › Sync and sign in again.';
      return null;
    }
    var authz = await acc.authorizationClient.authorizationForScopes(_scopes);
    if (authz == null && interactive) authz = await acc.authorizationClient.authorizeScopes(_scopes);
    if (authz == null) {
      message = 'Drive permission needed. Tap Sign in again.';
      return null;
    }
    return drive.DriveApi(authz.authClient(scopes: _scopes));
  }

  /// Runs one full sync. Safe to call often; overlapping calls are coalesced.
  Future<void> sync({bool force = false}) async {
    if (!store.device.syncOn || !configured) return;
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    _debounce?.cancel();
    state = SyncState.syncing;
    notifyListeners();
    try {
      final api = await _api(interactive: force);
      if (api == null) {
        state = SyncState.error;
      } else {
        await _run(api, force);
        state = store.device.pendingChanges > 0 ? SyncState.pending : SyncState.synced;
        message = null;
      }
    } on SocketException {
      state = SyncState.offline;
      message = 'No internet. Changes are saved on this phone and will sync later.';
    } on TimeoutException {
      state = SyncState.offline;
      message = 'Network timed out.';
    } catch (e) {
      final txt = '$e';
      final offline = txt.contains('SocketException') || txt.contains('ClientException') || txt.contains('Failed host lookup');
      state = offline ? SyncState.offline : SyncState.error;
      message = offline ? 'No internet. Will try again.' : 'Sync problem: ${txt.length > 160 ? txt.substring(0, 160) : txt}';
    } finally {
      _busy = false;
      notifyListeners();
    }
    if (_again) {
      _again = false;
      unawaited(sync());
    }
  }

  String get _myName => 'device-${store.device.deviceId}.json';

  Future<List<drive.File>> _list(drive.DriveApi api, String prefix) async {
    final out = <drive.File>[];
    String? page;
    do {
      final r = await api.files.list(
        spaces: 'appDataFolder',
        q: "name contains '$prefix' and trashed = false",
        $fields: 'nextPageToken, files(id, name, modifiedTime, size)',
        pageSize: 200,
        pageToken: page,
      );
      out.addAll(r.files ?? const []);
      page = r.nextPageToken;
    } while (page != null);
    return out;
  }

  Future<List<int>> _download(drive.DriveApi api, String id) async {
    final media = await api.files.get(id, downloadOptions: drive.DownloadOptions.fullMedia) as drive.Media;
    final bytes = <int>[];
    await for (final chunk in media.stream) {
      bytes.addAll(chunk);
    }
    return bytes;
  }

  Future<void> _upload(drive.DriveApi api, String name, List<int> bytes, String? existingId, String mime) async {
    final media = drive.Media(Stream.value(bytes), bytes.length, contentType: mime);
    if (existingId == null) {
      await api.files.create(drive.File(name: name, parents: ['appDataFolder']), uploadMedia: media);
    } else {
      await api.files.update(drive.File(), existingId, uploadMedia: media);
    }
  }

  Future<void> _run(drive.DriveApi api, bool force) async {
    final files = await _list(api, 'device-');
    String? mine;
    for (final f in files) {
      if (f.name == _myName) {
        mine = f.id;
        continue;
      }
      final stamp = f.modifiedTime?.toIso8601String() ?? '';
      if (!force && _seen[f.id!] == stamp) continue;
      final raw = utf8.decode(await _download(api, f.id!));
      final json = jsonDecode(raw);
      if (json is Map<String, dynamic>) {
        store.mergeIncoming(AppData.fromJson(json));
      }
      _seen[f.id!] = stamp;
    }
    syncCardEmis(store);

    final pendingBefore = store.device.pendingChanges;
    if (pendingBefore > 0 || mine == null || force) {
      final bytes = utf8.encode(jsonEncode(store.data.toJson()));
      await _upload(api, _myName, bytes, mine, 'application/json');
    }
    await _syncBills(api);
    store.device
      ..pendingChanges = (store.device.pendingChanges - pendingBefore).clamp(0, 1 << 30)
      ..lastSyncAt = DateTime.now().millisecondsSinceEpoch;
    await store.saveDevice();
  }

  /// Bill photos: upload ones this phone has, download ones the other phone took.
  Future<void> _syncBills(drive.DriveApi api) async {
    final wanted = {for (final b in store.bills) if (b.imageFile != null) b.imageFile!};
    if (wanted.isEmpty) return;
    final dir = await billsDir();
    final remote = {for (final f in await _list(api, 'bill-')) f.name!: f.id!};
    for (final name in wanted) {
      final local = File('${dir.path}/$name');
      final has = await local.exists();
      if (has && !remote.containsKey(name)) {
        await _upload(api, name, await local.readAsBytes(), null, 'image/jpeg');
      } else if (!has && remote.containsKey(name)) {
        await local.writeAsBytes(await _download(api, remote[name]!));
      }
    }
  }
}
