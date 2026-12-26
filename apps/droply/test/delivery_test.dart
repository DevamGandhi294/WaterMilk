import 'dart:convert';

import 'package:droply/main.dart';
import 'package:droply_core/droply_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('a delivery person opens the link, logs in, sees the houses and marks one', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Json? sent;
    final delivery = Api('delivery', url: 'http://test', client: MockClient((r) async {
      if (r.url.path == '/d/mark') sent = jsonDecode(r.body) as Json;
      return http.Response(jsonEncode(switch (r.url.path) {
        '/auth/verify' => {'token': 't', 'isNew': false},
        '/d/me' => {'name': 'Raju', 'shop': 'Shiv Water', 'shopPhone': '9000000001'},
        '/d/day' => {
          'date': '2026-12-26', 'holiday': false,
          'stops': [{
            'accountId': 7, 'orderId': null, 'name': 'Asha', 'address': '12 Shanti Nagar', 'phone': null, 'lat': null, 'lng': null, 'dueBy': null,
            'status': sent == null ? 'open' : 'delivered', 'by': sent == null ? null : 'Raju', 'empties': 2, 'items': [{'kind': 'jar_tap', 'qty': 2}],
          }],
        },
        _ => {'ok': true},
      }), 200);
    }));
    await t.pumpWidget(DroplyApp(customer: Api('customer'), vendor: Api('vendor'), delivery: delivery, deliver: true));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '9000000010');
    await t.tap(find.text('Get code'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '123456');
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    expect(find.text('Shiv Water'), findsOneWidget);
    expect(find.textContaining('₹'), findsNothing);
    await t.tap(find.text('Done'));
    await t.pumpAndSettle();
    expect(sent, {'accountId': 7, 'orderId': null, 'date': '2026-12-26', 'status': 'delivered', 'empties': 2});
    expect(find.textContaining('By Raju'), findsOneWidget);
  });
}
