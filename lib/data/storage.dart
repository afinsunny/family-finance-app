import 'dart:convert';
import 'dart:io';

/// Atomic JSON file storage: write to a temp file, flush, then rename.
class JsonFile {
  final File file;
  JsonFile(this.file);

  Future<Map<String, dynamic>?> read() async {
    for (final f in [file, File('${file.path}.bak')]) {
      try {
        if (await f.exists()) {
          final txt = await f.readAsString();
          if (txt.trim().isEmpty) continue;
          final v = jsonDecode(txt);
          if (v is Map<String, dynamic>) return v;
        }
      } catch (_) {
        // corrupt file: fall through to the backup copy
      }
    }
    return null;
  }

  Future<void>? _pending;
  Map<String, dynamic>? _queued;

  /// Writes are serialised; if several come in quickly only the latest is written.
  Future<void> write(Map<String, dynamic> json) {
    _queued = json;
    _pending ??= _drain();
    return _pending!;
  }

  Future<void> _drain() async {
    try {
      while (_queued != null) {
        final j = _queued!;
        _queued = null;
        await file.parent.create(recursive: true);
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsString(jsonEncode(j), flush: true);
        if (await file.exists()) {
          try {
            await file.copy('${file.path}.bak');
          } catch (_) {}
        }
        await tmp.rename(file.path);
      }
    } finally {
      _pending = null;
    }
  }
}
