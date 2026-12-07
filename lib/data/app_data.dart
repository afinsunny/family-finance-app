import '../models/models.dart';

/// The whole data set as raw JSON records grouped by collection.
/// Raw JSON is the source of truth so that records or fields this version of
/// the app doesn't know about (added by a newer version on the other phone)
/// are kept and synced, never dropped.
class AppData {
  /// Bump when records need migrating (see migrate.dart).
  static const formatVersion = 2;

  /// Format of the data as loaded (before migration).
  int format;

  /// collection -> id -> record json
  final Map<String, Map<String, Json>> cols;

  /// Highest updatedAt seen (hybrid logical clock).
  int clock;

  AppData({Map<String, Map<String, Json>>? cols, this.clock = 0, this.format = formatVersion})
      : cols = cols ?? {};

  Map<String, Json> col(String name) => cols.putIfAbsent(name, () => {});

  factory AppData.fromJson(Json j) {
    final cols = <String, Map<String, Json>>{};
    final raw = j['collections'];
    if (raw is Map) {
      raw.forEach((name, list) {
        if (list is! List) return;
        final m = <String, Json>{};
        for (final r in list) {
          if (r is Map && r['id'] is String) {
            m[r['id'] as String] = Map<String, dynamic>.from(r);
          }
        }
        cols[name as String] = m;
      });
    }
    final clock = j['clock'] is int ? j['clock'] as int : 0;
    final format = j['format'] is int ? j['format'] as int : 1;
    final d = AppData(cols: cols, clock: clock, format: format);
    d.clock = d.maxUpdatedAt() > clock ? d.maxUpdatedAt() : clock;
    return d;
  }

  Json toJson() => {
        'app': 'family-finance',
        'format': format,
        'clock': clock,
        'collections': {
          for (final e in cols.entries) e.key: e.value.values.toList(),
        },
      };

  int maxUpdatedAt() {
    var m = 0;
    for (final c in cols.values) {
      for (final r in c.values) {
        final u = r['updatedAt'];
        if (u is int && u > m) m = u;
      }
    }
    return m;
  }

  AppData copy() => AppData(cols: {
        for (final e in cols.entries)
          e.key: {for (final r in e.value.entries) r.key: Map<String, dynamic>.from(r.value)}
      }, clock: clock, format: format);

  int get recordCount => cols.values.fold(0, (a, c) => a + c.length);
}

/// Hybrid clock: never goes backwards, always above anything seen.
int nextStamp(AppData d, [DateTime? now]) {
  final wall = (now ?? DateTime.now()).millisecondsSinceEpoch;
  final t = wall > d.clock ? wall : d.clock + 1;
  d.clock = t;
  return t;
}
