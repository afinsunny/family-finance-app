import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfx/pdfx.dart';

import '../../core/dates.dart';
import '../../core/format.dart';
import '../../core/fuzzy.dart';
import '../../data/store.dart';
import '../../logic/bill_parser.dart';
import '../../logic/claude_bill.dart';
import '../../models/models.dart';
import '../../sync/drive_sync.dart';
import '../scope.dart';
import '../widgets/category_picker.dart';
import '../widgets/common.dart';
import 'more.dart' show secure, claudeKeyName;

/// Asks camera / photo / PDF, reads the bill, then opens the review screen.
Future<void> startBillScan(BuildContext context) async {
  final src = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('Take a photo'), onTap: () => Navigator.pop(c, 'camera')),
        ListTile(leading: const Icon(Icons.photo_outlined), title: const Text('Choose a photo'), onTap: () => Navigator.pop(c, 'gallery')),
        ListTile(leading: const Icon(Icons.picture_as_pdf_outlined), title: const Text('PDF bill'), onTap: () => Navigator.pop(c, 'pdf')),
      ]),
    ),
  );
  if (src == null || !context.mounted) return;
  final s = StoreScope.read(context);
  Uint8List? bytes;
  String ext = 'jpg';
  Uint8List? pdfBytes;
  try {
    if (src == 'pdf') {
      final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);
      if (f == null) return;
      pdfBytes = await f.readAsBytes();
      final doc = await PdfDocument.openData(pdfBytes);
      final page = await doc.getPage(1);
      final scale = 2000 / page.width;
      final img = await page.render(width: page.width * scale, height: page.height * scale, format: PdfPageImageFormat.jpeg, backgroundColor: '#FFFFFF', quality: 85);
      await page.close();
      await doc.close();
      bytes = img?.bytes;
    } else {
      final x = await ImagePicker().pickImage(
          source: src == 'camera' ? ImageSource.camera : ImageSource.gallery, imageQuality: 80, maxWidth: 2200);
      if (x == null) return;
      bytes = await x.readAsBytes();
      if (x.name.toLowerCase().endsWith('.png')) ext = 'png';
    }
  } catch (e) {
    if (context.mounted) toast(context, 'Could not open the file: $e');
    return;
  }
  if (bytes == null || !context.mounted) return;
  final id = newId();
  final dir = await billsDir();
  final fileName = 'bill-$id.$ext';
  final file = File('${dir.path}/$fileName');
  await file.writeAsBytes(bytes);
  if (!context.mounted) return;

  // read it, with a small progress dialog
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => const AlertDialog(content: Row(children: [CircularProgressIndicator(), SizedBox(width: 16), Expanded(child: Text('Reading the bill…'))])),
  );
  ParsedBill? parsed;
  String? note;
  final key = await secure.read(key: claudeKeyName);
  if (key != null && key.isNotEmpty) {
    try {
      parsed = await readBillWithClaude(
        apiKey: key,
        imageBytes: pdfBytes ?? bytes,
        mediaType: pdfBytes != null ? 'application/pdf' : (ext == 'png' ? 'image/png' : 'image/jpeg'),
        categories: s.categories.where((c) => c.kind == CatKind.expense && !c.archived && c.mergedInto == null).toList(),
      );
    } catch (e) {
      note = '$e. Read on the phone instead.';
    }
  }
  if (parsed == null) {
    try {
      parsed = parseBillText(await ocrRows(file.path));
    } catch (e) {
      parsed = ParsedBill();
      note = 'Could not read text from this image. Add the items yourself.';
    }
  }
  // fill in categories: learned rules first, then keywords
  final fallback = storeCategory(parsed.store);
  for (final it in parsed.items) {
    it.categoryId ??= categorise(it.name, s.rules, fallback: fallback);
  }
  if (!context.mounted) return;
  Navigator.of(context).pop(); // progress dialog
  if (note != null) toast(context, note);
  await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => BillReviewScreen(id: id, parsed: parsed!, imageFile: fileName, imagePath: file.path)));
}

/// Runs ML Kit OCR and rebuilds the bill's rows: text pieces at the same
/// height are joined left to right, so "Rice 5kg ..... 320.00" stays together.
Future<String> ocrRows(String path) async {
  final rec = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final r = await rec.processImage(InputImage.fromFilePath(path));
    final lines = [for (final b in r.blocks) ...b.lines]..sort((a, b) => a.boundingBox.center.dy.compareTo(b.boundingBox.center.dy));
    final rows = <List<TextLine>>[];
    for (final l in lines) {
      final last = rows.isEmpty ? null : rows.last;
      if (last != null) {
        final ref = last.first.boundingBox;
        if ((l.boundingBox.center.dy - ref.center.dy).abs() < ref.height * 0.6) {
          last.add(l);
          continue;
        }
      }
      rows.add([l]);
    }
    return rows.map((r) {
      r.sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left));
      return r.map((l) => l.text).join('  ');
    }).join('\n');
  } finally {
    await rec.close();
  }
}

class BillReviewScreen extends StatefulWidget {
  final String id;
  final ParsedBill parsed;
  final String imageFile, imagePath;
  const BillReviewScreen({super.key, required this.id, required this.parsed, required this.imageFile, required this.imagePath});
  @override
  State<BillReviewScreen> createState() => _BillReviewScreenState();
}

class _BillReviewScreenState extends State<BillReviewScreen> {
  late final _store = TextEditingController(text: widget.parsed.store);
  late DateTime date = widget.parsed.date != null && !widget.parsed.date!.isAfter(today()) ? widget.parsed.date! : today();
  late List<BillItem> items = widget.parsed.items;
  late final Map<String, String?> suggested = {for (final i in items) i.name: i.categoryId};
  String? acc;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (acc != null) return;
    final s = StoreScope.read(context);
    final cards = s.accounts.where((a) => a.type == AccountType.card && !a.archived);
    acc = cards.isNotEmpty ? cards.first.id : s.accounts.where((a) => !a.archived).firstOrNull?.id;
  }

  @override
  void dispose() {
    _store.dispose();
    super.dispose();
  }

  int get itemsTotal => items.fold(0, (a, i) => a + i.amount);

  Map<String?, List<BillItem>> get groups {
    final m = <String?, List<BillItem>>{};
    for (final i in items) {
      (m[i.categoryId] ??= []).add(i);
    }
    return m;
  }

  Future<void> _editItem([BillItem? it]) async {
    final s = StoreScope.read(context);
    final name = TextEditingController(text: it?.name ?? '');
    final amt = TextEditingController(text: it == null ? '' : (it.amount / 100).toStringAsFixed(2));
    String? cat = it?.categoryId;
    final res = await showDialog<String>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: Text(it == null ? 'Add item' : 'Edit item'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Item')),
            TextField(
              controller: amt,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              decoration: const InputDecoration(labelText: 'Amount', prefixText: '₹ '),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CategoryAvatar(s.category(cat)),
              title: Text(s.category(cat)?.name ?? 'Choose category'),
              onTap: () async {
                final c = await pickCategory(d);
                if (c != null) set(() => cat = c);
              },
            ),
          ]),
          actions: [
            if (it != null) TextButton(onPressed: () => Navigator.pop(d, 'delete'), child: const Text('Remove')),
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(d, 'save'), child: const Text('OK')),
          ],
        ),
      ),
    );
    setState(() {
      if (res == 'delete' && it != null) items.remove(it);
      if (res == 'save') {
        final p = parseAmount(amt.text);
        if (p != null && p > 0 && name.text.trim().isNotEmpty) {
          if (it == null) {
            items.add(BillItem(name.text.trim(), p, cat));
          } else {
            it
              ..name = name.text.trim()
              ..amount = p
              ..categoryId = cat;
          }
        }
      }
    });
    name.dispose();
    amt.dispose();
  }

  Future<void> _moveGroup(String? from) async {
    final c = await pickCategory(context, title: 'Move these items to');
    if (c == null) return;
    setState(() {
      for (final i in items.where((i) => i.categoryId == from)) {
        i.categoryId = c; // joins the group if it already exists
      }
    });
  }

  void _approve() {
    final s = StoreScope.read(context);
    if (items.any((i) => i.categoryId == null)) {
      toast(context, 'Choose a category for every group first');
      return;
    }
    final storeName = _store.text.trim().isEmpty ? 'Bill' : _store.text.trim();
    final bill = Bill(widget.id, 0, 0, '', false,
        store: storeName,
        date: dayKey(date),
        total: itemsTotal,
        imageFile: widget.imageFile,
        items: items);
    final batch = <(String, Rec)>[(Col.bills, bill)];
    var n = 0;
    groups.forEach((cat, list) {
      n++;
      batch.add((
        Col.txns,
        Txn('${widget.id}_$n', 0, 0, '', false,
            type: TxnType.expense,
            amount: list.fold(0, (a, i) => a + i.amount),
            date: dayKey(date),
            categoryId: cat,
            accountId: acc,
            enteredBy: s.me,
            note: list.length == 1 ? '$storeName: ${list.first.name}' : '$storeName (${list.length} items)',
            billId: widget.id),
      ));
    });
    // learn: remember the category of every item for next time
    final rules = {for (final r in s.rules) r.id: r};
    for (final i in items) {
      final key = normalizeName(i.name);
      if (key.length < 3) continue;
      final rid = 'r_${key.replaceAll(RegExp(r'[^a-z0-9]+'), '_')}';
      final old = rules[rid];
      final changed = suggested[i.name] != i.categoryId;
      if (old == null) {
        batch.add((Col.rules, CategoryRule(rid, 0, 0, '', false, text: i.name, categoryId: i.categoryId!)));
      } else if (old.categoryId != i.categoryId || changed) {
        old
          ..categoryId = i.categoryId!
          ..hits = old.hits + 1;
        batch.add((Col.rules, old));
      }
    }
    s.putAll(batch);
    toast(context, 'Saved ${inr(itemsTotal)} in $n ${n == 1 ? 'entry' : 'entries'}');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final cs = Theme.of(context).colorScheme;
    final total = widget.parsed.total;
    final diff = total - itemsTotal;
    final g = groups.entries.toList()..sort((a, b) => b.value.fold<int>(0, (x, i) => x + i.amount).compareTo(a.value.fold<int>(0, (x, i) => x + i.amount)));
    return Scaffold(
      appBar: AppBar(title: const Text('Check the bill'), actions: [
        IconButton(
          tooltip: 'See photo',
          icon: const Icon(Icons.image_outlined),
          onPressed: () => showDialog(
              context: context,
              builder: (_) => Dialog(child: InteractiveViewer(child: Image.file(File(widget.imagePath))))),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton.icon(
            onPressed: items.isEmpty ? null : _approve,
            icon: const Icon(Icons.check),
            label: Text('Approve ${inr(itemsTotal)}'),
          ),
        ),
      ),
      body: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: Row(children: [
            Expanded(child: TextField(controller: _store, decoration: const InputDecoration(labelText: 'Shop', border: OutlineInputBorder()))),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () async {
                final d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2020), lastDate: today());
                if (d != null) setState(() => date = d);
              },
              child: Text(fmtDate(date)),
            ),
          ]),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(children: [
            for (final a in s.accounts.where((a) => !a.archived))
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(a.type == AccountType.card && a.last4.isNotEmpty ? '${a.name} ··${a.last4}' : a.name),
                  selected: acc == a.id,
                  onSelected: (_) => setState(() => acc = a.id),
                ),
              ),
          ]),
        ),
        if (total > 0 && diff != 0)
          Card(
            color: cs.tertiaryContainer,
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text('Items add up to ${inr(itemsTotal)}, bill total is ${inr(total)}'),
              subtitle: diff > 0 ? const Text('Tap to add the difference as one item') : const Text('Check for a missed discount or a wrong amount'),
              onTap: diff > 0
                  ? () => setState(() => items.add(BillItem('Other items', diff, g.isEmpty ? null : g.first.key)))
                  : null,
            ),
          ),
        if (items.isEmpty) const EmptyNote('No items found. Add them below, or one line for the whole bill.'),
        for (final e in g)
          SectionCard(
            title: null,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              InkWell(
                onTap: () => _moveGroup(e.key),
                child: Row(children: [
                  CategoryAvatar(s.category(e.key), size: 30),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(s.category(e.key)?.name ?? 'Choose category',
                        style: TextStyle(fontWeight: FontWeight.w700, color: e.key == null ? cs.error : null)),
                  ),
                  Text(inr(e.value.fold(0, (a, i) => a + i.amount)), style: const TextStyle(fontWeight: FontWeight.w700)),
                  const Icon(Icons.edit_outlined, size: 18),
                ]),
              ),
              const Divider(),
              for (final it in e.value)
                InkWell(
                  onTap: () => _editItem(it),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      Expanded(child: Text(it.name, maxLines: 2, overflow: TextOverflow.ellipsis)),
                      Text(inr(it.amount)),
                    ]),
                  ),
                ),
            ]),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: OutlinedButton.icon(onPressed: () => _editItem(), icon: const Icon(Icons.add), label: const Text('Add item')),
        ),
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('Tap a category to move all its items (they join that group). Tap an item to edit or remove it. '
              'The app remembers your choices for next time.'),
        ),
      ]),
    );
  }
}
