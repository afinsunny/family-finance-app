import '../models/models.dart';
import 'app_data.dart';
import 'seed.dart';

/// Brings older data up to [AppData.formatVersion] without touching anything
/// the user changed. Safe to run more than once, and safe on data that came
/// from the other phone.
AppData migrate(AppData d) {
  if (d.format < 2) {
    // v2: new categories (Card EMI, Card fees & charges) and collections for
    // cards, loans, lending, assets, bills. Only records that don't exist at
    // all are added, with the seed stamp, so they never override an edit.
    final seed = buildSeed();
    for (final col in [Col.categories, Col.people, Col.settings]) {
      final target = d.col(col);
      seed.col(col).forEach((id, rec) {
        target.putIfAbsent(id, () => Map<String, dynamic>.from(rec));
      });
    }
    for (final c in Col.all) {
      d.col(c);
    }
    d.format = 2;
  }
  return d;
}
