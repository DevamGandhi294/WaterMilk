import 'dart:convert';

import 'package:droply/customer/home.dart';
import 'package:droply_core/droply_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('no plan, at night: Yes asks how much and orders for tomorrow, No takes it back', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Json? order;
    final client = MockClient((r) async {
      if (r.method == 'POST') order = jsonDecode(r.body) as Json;
      if (r.method == 'DELETE') order = null;
      return http.Response(jsonEncode({
        'name': 'Asha', 'phone': '9876500002', 'address': '12 Shanti Nagar', 'pincode': '380015', 'lat': null, 'lng': null, 'date': '2026-12-25',
        'accounts': [
          {
            'id': 7, 'status': 'active', 'balance': 0, 'next': null, 'today': null, 'plan': [], 'tomorrow': {'date': '2026-12-26', 'state': 'none', 'items': []},
            'vendor': {
              'name': 'Shiv Water', 'code': 'SHIV24', 'windowFrom': '09:00', 'windowTo': '12:00', 'immediateOn': false, 'immediateFee': 2000, 'paused': false,
              'phone': '9876500001', 'prices': {'jar_tap': 4000},
            },
            'orders': [if (order != null) {'id': 5, 'date': '2026-12-26', 'immediate': false, 'dueBy': null, 'fee': 0, 'status': 'open', 'items': order!['items']}],
          },
        ],
      }), 200);
    });
    await t.pumpWidget(MaterialApp(theme: droplyTheme(), home: HomeShell(api: Api('customer', url: 'http://test', client: client))));
    await t.pumpAndSettle();
    expect(find.text('Order'), findsNothing);
    await t.tap(find.text('Yes'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('More Jar with tap'));
    await t.pumpAndSettle();
    await t.tap(find.text('Bring it tomorrow'));
    await t.pumpAndSettle();
    expect(order!['tomorrow'], true);
    expect(order!['items'], [{'kind': 'jar_tap', 'qty': 1}]);
    expect(find.text('Coming: 1 jar with tap'), findsOneWidget);
    await t.tap(find.text('No'));
    await t.pumpAndSettle();
    expect(order, null);
    expect(find.text('Nothing comes tomorrow.'), findsOneWidget);
  });
}
