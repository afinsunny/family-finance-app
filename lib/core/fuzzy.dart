/// Small fuzzy-matching helpers for category names (no package needed).
String normalizeName(String s) {
  var t = s.toLowerCase().replaceAll('&', ' and ');
  t = t.replaceAll(RegExp(r'[^a-z0-9 ]'), ' ');
  t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
  // crude singularisation so "Vegetable" ~ "Vegetables"
  return t
      .split(' ')
      .map((w) => w.length > 3 && w.endsWith('es') && !w.endsWith('ses')
          ? w.substring(0, w.length - 2)
          : (w.length > 3 && w.endsWith('s') && !w.endsWith('ss')
              ? w.substring(0, w.length - 1)
              : w))
      .join(' ');
}

int levenshtein(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  var cur = List<int>.filled(b.length + 1, 0);
  for (var i = 1; i <= a.length; i++) {
    cur[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      cur[j] = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost]
          .reduce((x, y) => x < y ? x : y);
    }
    final t = prev;
    prev = cur;
    cur = t;
  }
  return prev[b.length];
}

/// 0..1 similarity between two names after normalising.
double nameSimilarity(String a, String b) {
  final x = normalizeName(a), y = normalizeName(b);
  if (x.isEmpty || y.isEmpty) return 0;
  if (x == y) return 1;
  if (x.replaceAll(' ', '') == y.replaceAll(' ', '')) return 0.98;
  final shorter = x.length <= y.length ? x : y;
  final longer = x.length <= y.length ? y : x;
  // "veg" inside "fruits and vegetables" -> strong but not exact
  if (shorter.length >= 3 && longer.contains(shorter)) {
    return 0.75 + 0.2 * shorter.length / longer.length;
  }
  final d = levenshtein(x, y);
  final lev = 1 - d / longer.length;
  final tx = x.split(' ').toSet(), ty = y.split(' ').toSet();
  final jac = tx.intersection(ty).length / tx.union(ty).length;
  return lev > jac ? lev : jac;
}

/// Is [typed] close enough to [existing] that we should suggest it instead of
/// creating a duplicate?
bool looksLikeDuplicate(String typed, String existing) =>
    nameSimilarity(typed, existing) >= 0.8;
