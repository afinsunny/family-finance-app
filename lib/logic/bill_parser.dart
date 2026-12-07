import '../core/fuzzy.dart';
import '../models/models.dart';

/// What we could read from a bill.
class ParsedBill {
  String store;
  DateTime? date;
  int total; // paise; 0 if not found
  List<BillItem> items;
  ParsedBill({this.store = '', this.date, this.total = 0, List<BillItem>? items}) : items = items ?? [];
  int get itemsTotal => items.fold(0, (a, i) => a + i.amount);
}

final _amountRe = RegExp(r'(\d{1,3}(?:,\d{2,3})+|\d+)(?:\.(\d{1,2}))?(?!\d)');
const _skip = [
  'total', 'tax', 'gst', 'cgst', 'sgst', 'igst', 'cess', 'discount', 'round', 'change', 'cash', 'card', 'upi',
  'paid', 'balance', 'saving', 'qty', 'quantity', 'mrp', 'rate', 'amount', 'invoice', 'bill no', 'gstin',
  'phone', 'ph:', 'tel', 'date', 'time', 'cashier', 'thank', 'visit', 'items', 'tender', 'net', 'payable',
];
const _months = {
  'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
  'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
};

int? _toPaise(String whole, String? frac) {
  final w = int.tryParse(whole.replaceAll(',', ''));
  if (w == null) return null;
  final f = frac == null ? 0 : int.parse(frac.padRight(2, '0'));
  return w * 100 + f;
}

/// All amounts on a line, in paise. Only numbers with decimals count unless
/// [allowWhole] (bills nearly always print prices as 123.00).
List<int> _amounts(String line, {bool allowWhole = false}) {
  final out = <int>[];
  for (final m in _amountRe.allMatches(line)) {
    if (m.group(2) == null && !allowWhole) continue;
    final v = _toPaise(m.group(1)!, m.group(2));
    if (v != null) out.add(v);
  }
  return out;
}

DateTime? parseBillDate(String text) {
  final num = RegExp(r'\b(\d{1,2})[\-/.](\d{1,2})[\-/.](\d{2,4})\b').firstMatch(text);
  if (num != null) {
    final d = int.parse(num.group(1)!), mo = int.parse(num.group(2)!);
    var y = int.parse(num.group(3)!);
    if (y < 100) y += 2000;
    if (mo >= 1 && mo <= 12 && d >= 1 && d <= 31) return DateTime(y, mo, d);
  }
  final word = RegExp(r'\b(\d{1,2})[\s\-/]*([A-Za-z]{3})[a-z]*[\s\-/,]*(\d{2,4})\b').firstMatch(text);
  if (word != null) {
    final mo = _months[word.group(2)!.toLowerCase()];
    var y = int.parse(word.group(3)!);
    if (y < 100) y += 2000;
    if (mo != null) return DateTime(y, mo, int.parse(word.group(1)!));
  }
  return null;
}

/// Reads store, date, line items and total from OCR text (one line per row).
ParsedBill parseBillText(String text) {
  final lines = text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  final bill = ParsedBill(date: parseBillDate(text));
  for (final l in lines.take(5)) {
    final letters = l.replaceAll(RegExp(r'[^A-Za-z]'), '');
    final low = l.toLowerCase();
    if (letters.length >= 3 && !_skip.any(low.contains) && !low.contains('welcome')) {
      bill.store = l;
      break;
    }
  }
  // total: prefer "grand total" / "net amount" / "total", take the largest amount on it
  int best = 0, bestRank = 0;
  for (var i = 0; i < lines.length; i++) {
    final low = lines[i].toLowerCase();
    final rank = low.contains('grand total') || low.contains('net amount') || low.contains('amount payable') || low.contains('net payable')
        ? 3
        : (low.contains('total') && !low.contains('sub') && !low.contains('qty') && !low.contains('items') ? 2 : 0);
    if (rank == 0) continue;
    var a = _amounts(lines[i], allowWhole: true);
    if (a.isEmpty && i + 1 < lines.length) a = _amounts(lines[i + 1], allowWhole: true);
    if (a.isEmpty) continue;
    final v = a.reduce((x, y) => x > y ? x : y);
    if (rank > bestRank || (rank == bestRank && v > best)) {
      best = v;
      bestRank = rank;
    }
  }
  // items: text followed by a price at the end of the line
  final itemRe = RegExp(r'^(.*?[A-Za-z]{2,}.*?)\s+[^A-Za-z]*?(\d[\d,]*\.\d{1,2})\s*$');
  for (final l in lines) {
    final low = l.toLowerCase();
    if (_skip.any((k) => RegExp('\\b${RegExp.escape(k)}s?\\b').hasMatch(low))) continue;
    final m = itemRe.firstMatch(l);
    if (m == null) continue;
    final v = _amounts(m.group(2)!);
    if (v.isEmpty || v.first <= 0) continue;
    var name = m.group(1)!.replaceAll(RegExp(r'\s+\d+(\.\d+)?\s*(x|nos|kg|g|pcs|pc|ltr|l)?\s*$', caseSensitive: false), '');
    name = name.replaceAll(RegExp(r'^\d+[\s.)]+'), '').trim();
    if (name.length < 2) continue;
    bill.items.add(BillItem(name, v.first, null));
  }
  if (best == 0 && bill.items.isNotEmpty) best = bill.itemsTotal;
  bill.total = best;
  return bill;
}

/// Built-in keywords → category, used when nothing has been learned yet.
const keywordCategories = <String, List<String>>{
  'c_groc_fruitveg': ['onion', 'tomato', 'potato', 'banana', 'apple', 'carrot', 'beans', 'veg', 'fruit', 'orange',
    'grape', 'mango', 'cabbage', 'chilli', 'ginger', 'garlic', 'coriander', 'lemon', 'cucumber', 'brinjal', 'okra'],
  'c_groc_milk': ['milk', 'curd', 'egg', 'paneer', 'butter', 'ghee', 'cheese', 'yogurt', 'dahi'],
  'c_groc_meat': ['chicken', 'fish', 'mutton', 'beef', 'prawn', 'meat', 'sardine', 'pork'],
  'c_groc_snacks': ['biscuit', 'chips', 'chocolate', 'juice', 'cola', 'pepsi', 'coke', 'snack', 'namkeen', 'cookie',
    'cake', 'soft drink', 'tea', 'coffee', 'maggi', 'noodle', 'icecream', 'ice cream'],
  'c_groc_general': ['rice', 'atta', 'flour', 'dal', 'oil', 'sugar', 'salt', 'masala', 'spice', 'rava', 'sooji',
    'bread', 'wheat', 'gram', 'besan', 'jaggery', 'powder', 'pickle'],
  'c_house_items': ['soap', 'detergent', 'shampoo', 'toothpaste', 'brush', 'cleaner', 'tissue', 'harpic', 'vim',
    'surf', 'lizol', 'dettol', 'colin', 'phenyl', 'bucket', 'mop', 'bulb', 'battery', 'foil'],
  'c_health_medicines': ['tab', 'tablet', 'syrup', 'capsule', 'cap ', 'mg', 'ointment', 'pharma', 'medic', 'paracetamol',
    'dolo', 'cream', 'bandage'],
  'c_veh_fuel': ['petrol', 'diesel', 'fuel'],
  'c_shop_clothes': ['shirt', 'tshirt', 't-shirt', 'jeans', 'saree', 'kurta', 'dress', 'top', 'trouser', 'innerwear'],
  'c_food_outside': ['biryani', 'meals', 'parotta', 'shawarma', 'pizza', 'burger', 'dosa', 'idli', 'thali', 'fried rice'],
};

String _norm(String s) => normalizeName(s);

/// Picks a category for a bill line: learned rules first (exact name, then
/// a word match), then built-in keywords, then the store's usual category.
String? categorise(String item, List<CategoryRule> rules, {String? fallback}) {
  final n = _norm(item);
  if (n.isEmpty) return fallback;
  CategoryRule? exact;
  for (final r in rules) {
    if (_norm(r.text) == n && (exact == null || r.hits > exact.hits)) exact = r;
  }
  if (exact != null) return exact.categoryId;
  CategoryRule? partial;
  for (final r in rules) {
    final t = _norm(r.text);
    if (t.length >= 4 && (n.contains(t) || t.contains(n)) && (partial == null || r.hits > partial.hits)) partial = r;
  }
  if (partial != null) return partial.categoryId;
  final low = ' ${item.toLowerCase()} ';
  for (final e in keywordCategories.entries) {
    if (e.value.any(low.contains)) return e.key;
  }
  return fallback;
}

/// Store names hint at a default category.
String? storeCategory(String store) {
  final s = store.toLowerCase();
  if (RegExp(r'pharma|medical|medic|chemist|apollo|hospital|clinic').hasMatch(s)) return 'c_health_medicines';
  if (RegExp(r'petrol|fuel|hp |bharat petroleum|indian oil|ioc').hasMatch(s)) return 'c_veh_fuel';
  if (RegExp(r'hotel|restaurant|cafe|bakery|kitchen|biryani|food').hasMatch(s)) return 'c_food_outside';
  if (RegExp(r'textile|fashion|silks|trends|garment|max |lifestyle').hasMatch(s)) return 'c_shop_clothes';
  if (RegExp(r'super|mart|market|store|hyper|reliance|more|dmart|lulu|bazaar').hasMatch(s)) return 'c_groc_general';
  return null;
}
