import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:droply_core/droply_core.dart';
import 'package:droply/vendor/customers.dart';
import 'package:droply/vendor/register.dart';
import 'package:droply/vendor/today.dart';

void main() {
  testWidgets('Done sends the delivery and the house moves to Finished', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Json? sent;
    final client = MockClient((r) async {
      if (r.url.path == '/v/mark') sent = jsonDecode(r.body) as Json;
      return http.Response(jsonEncode(r.url.path == '/v/mark' ? {'ok': true} : {
        'date': '2026-12-25', 'holiday': false,
        'stops': [
          {
            'accountId': 7, 'orderId': null, 'name': 'Asha', 'address': '12 Shanti Nagar', 'phone': '9876500002', 'lat': null, 'lng': null,
            'status': sent == null ? 'open' : 'delivered', 'empties': 1, 'items': [{'kind': 'jar_tap', 'qty': 2, 'price': 4000}],
          },
        ],
      }), 200);
    });
    await t.pumpWidget(MaterialApp(theme: droplyTheme(), home: Scaffold(body: TodayTab(api: Api('vendor', url: 'http://test', client: client), onShare: () {}))));
    await t.pumpAndSettle();
    expect(find.text('1 of 1'), findsOneWidget);
    await t.tap(find.text('Done'));
    await t.pumpAndSettle();
    expect(sent, {'accountId': 7, 'orderId': null, 'date': '2026-12-25', 'status': 'delivered', 'empties': 1});
    expect(find.text('Finished'), findsOneWidget);
    expect(find.textContaining('Empty jars back: 1'), findsOneWidget);
  });

  test('prices need a whole number for what is sold', () {
    final p = PriceFields();
    p.text['jar_tap']!.text = '40';
    expect(p.read(water: true, milk: false), {'jar_plain': null, 'jar_tap': 4000, 'milk': null});
    expect(p.read(water: true, milk: true), null);
    p.text['jar_tap']!.text = '40.5';
    expect(p.read(water: true, milk: false), null);
  });

  test('the WhatsApp hisab adds up', () {
    final text = billText(Shop(const {'name': 'Shiv Water'}), Customer(const {
      'name': 'Asha', 'status': 'active', 'noPhone': false,
      'hisab': {'month': '2026-12', 'previous': 5000, 'received': 10000, 'toPay': 7000, 'lines': [{'kind': 'jar_tap', 'qty': 3, 'price': 4000, 'amount': 12000}]},
    }));
    expect(text, contains('Left from before: ₹50'));
    expect(text, contains('3 jars with tap: ₹120'));
    expect(text, contains('To pay: ₹70'));
  });
}
