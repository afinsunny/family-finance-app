import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/models.dart';
import 'bill_parser.dart';

/// Optional: reads a bill photo with Claude (needs the user's own API key).
/// Raw HTTP because there is no official Dart SDK.
Future<ParsedBill> readBillWithClaude({
  required String apiKey,
  required List<int> imageBytes,
  required String mediaType, // image/jpeg | image/png | application/pdf
  required List<Category> categories,
}) async {
  final catList = categories.map((c) => '${c.id}: ${c.name}').join('\n');
  final isPdf = mediaType == 'application/pdf';
  final body = {
    'model': 'claude-opus-5-5',
    'max_tokens': 8000,
    'output_config': {'effort': 'low'},
    'fallbacks': 'default',
    'messages': [
      {
        'role': 'user',
        'content': [
          {
            'type': isPdf ? 'document' : 'image',
            'source': {'type': 'base64', 'media_type': mediaType, 'data': base64Encode(imageBytes)},
          },
          {
            'type': 'text',
            'text': 'This is a shopping bill from India. Read it and reply with only a JSON object, no other text:\n'
                '{"store": string, "date": "yyyy-MM-dd" or null, "total": number in rupees, '
                '"items": [{"name": string, "amount": number in rupees (line total after item discount), "categoryId": string}]}\n'
                'Leave out tax, discount and total lines from items. Pick each categoryId from this list '
                '(prefer the most specific):\n$catList',
          },
        ],
      },
    ],
  };
  final res = await http
      .post(
        Uri.parse('https://api.anthropic.com/v1/messages'),
        headers: {
          'x-api-key': apiKey,
          'anthropic-version': '2026-10-21',
          'anthropic-beta': 'server-side-fallback-2026-07-01',
          'content-type': 'application/json',
        },
        body: jsonEncode(body),
      )
      .timeout(const Duration(seconds: 120));
  if (res.statusCode != 200) {
    String msg = 'HTTP ${res.statusCode}';
    try {
      msg = (jsonDecode(res.body)['error']?['message'] as String?) ?? msg;
    } catch (_) {}
    throw Exception('Claude could not read the bill: $msg');
  }
  final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
  if (j['stop_reason'] == 'refusal') throw Exception('Claude declined to read this bill.');
  final text = (j['content'] as List).where((b) => b['type'] == 'text').map((b) => b['text'] as String).join();
  final start = text.indexOf('{'), end = text.lastIndexOf('}');
  if (start < 0 || end <= start) throw Exception('Claude reply was not understood.');
  final o = jsonDecode(text.substring(start, end + 1)) as Map<String, dynamic>;
  int p(Object? v) => ((v is num ? v : num.tryParse('$v') ?? 0) * 100).round();
  final ids = {for (final c in categories) c.id};
  DateTime? date;
  try {
    if (o['date'] is String) date = DateTime.parse(o['date'] as String);
  } catch (_) {}
  return ParsedBill(
    store: '${o['store'] ?? ''}',
    date: date,
    total: p(o['total']),
    items: [
      for (final it in (o['items'] as List? ?? const []))
        if (it is Map && p(it['amount']) > 0)
          BillItem('${it['name'] ?? ''}', p(it['amount']), ids.contains(it['categoryId']) ? it['categoryId'] as String : null),
    ],
  );
}
