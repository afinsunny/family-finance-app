import '../models/models.dart';
import 'app_data.dart';

/// Decides which of two versions of the same record wins.
/// Newer updatedAt wins; on an exact tie the larger updatedBy string wins so
/// that both phones always pick the same one.
bool _incomingWins(Json local, Json incoming) {
  final lu = local['updatedAt'] is int ? local['updatedAt'] as int : 0;
  final iu = incoming['updatedAt'] is int ? incoming['updatedAt'] as int : 0;
  if (iu != lu) return iu > lu;
  final lb = '${local['updatedBy'] ?? ''}';
  final ib = '${incoming['updatedBy'] ?? ''}';
  if (ib != lb) return ib.compareTo(lb) > 0;
  // Same stamp, same author: prefer the deleted version so a delete sticks.
  return incoming['deleted'] == true && local['deleted'] != true;
}

class MergeResult {
  final AppData data;
  /// Number of records that were added or changed in [local] by the merge.
  final int changed;
  MergeResult(this.data, this.changed);
}

/// Pure record-level merge of [incoming] into a copy of [local].
/// Never drops a record that exists on only one side.
MergeResult mergeData(AppData local, AppData incoming) {
  final out = local.copy();
  var changed = 0;
  for (final ce in incoming.cols.entries) {
    final target = out.col(ce.key);
    for (final re in ce.value.entries) {
      final cur = target[re.key];
      if (cur == null || _incomingWins(cur, re.value)) {
        if (cur == null || !_sameJson(cur, re.value)) changed++;
        target[re.key] = Map<String, dynamic>.from(re.value);
      }
    }
  }
  if (incoming.clock > out.clock) out.clock = incoming.clock;
  final m = out.maxUpdatedAt();
  if (m > out.clock) out.clock = m;
  return MergeResult(out, changed);
}

bool _sameJson(Json a, Json b) {
  if (a.length != b.length) return false;
  for (final k in a.keys) {
    if (!b.containsKey(k)) return false;
    final x = a[k], y = b[k];
    if (x is Map || x is List || y is Map || y is List) {
      if (x.toString() != y.toString()) return false;
    } else if (x != y) {
      return false;
    }
  }
  return true;
}
