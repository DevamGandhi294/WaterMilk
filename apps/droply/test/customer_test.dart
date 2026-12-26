import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:droply_core/droply_core.dart';
import 'package:droply/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

const prices = {'jar_plain': 3000, 'jar_tap': 4000, 'milk': 6000};
const vendor = {
  'id': 1, 'name': 'Shiv Water', 'code': 'SHIV24', 'address': null, 'windowFrom': '09:00', 'windowTo': '12:00', 'cutoff': '08:30',
  'immediateOn': true, 'immediateFee': 2000, 'upiId': null, 'paused': false, 'prices': prices,
};

void main() {
  testWidgets('a scanned link asks to join before login, then the plan is saved', (t) async {
    t.view.physicalSize = const Size(390, 1200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    var named = false;
    Json? plan;
    final client = MockClient((r) async {
      final body = r.body.isEmpty ? null : jsonDecode(r.body) as Json;
      Object? answer;
      switch ('${r.method} ${r.url.path}') {
        case 'GET /public/vendors/SHIV24':
          answer = vendor;
        case 'POST /auth/verify':
          answer = {'token': 't', 'isNew': true};
        case 'POST /c/join':
          answer = {'accountId': 7};
        case 'PUT /c/me':
          named = true;
        case 'PUT /c/accounts/7/plan':
          plan = body;
          answer = {'from': '2026-12-26'};
        case 'GET /c/me':
          answer = {
            'name': named ? 'Asha' : null, 'phone': '9876500002', 'address': named ? '12 Shanti Nagar' : null, 'pincode': null, 'lat': null, 'lng': null, 'date': '2026-12-25',
            'accounts': [
              {'id': 7, 'status': 'active', 'balance': 20000, 'next': '2026-12-26', 'today': null, 'tomorrow': {'date': '2026-12-26', 'state': plan == null ? 'none' : 'coming', 'items': [if (plan != null) {'kind': 'jar_tap', 'qty': 1}]}, 'vendor': {...vendor, 'phone': '9876500001'}, 'plan': plan?['items'] ?? [], 'orders': []},
            ],
          };
      }
      return http.Response(jsonEncode(answer ?? {'ok': true}), 200, headers: {'content-type': 'application/json; charset=utf-8'});
    });
    await t.pumpWidget(DroplyApp(customer: Api('customer', url: 'http://test', client: client), vendor: Api('vendor'), delivery: Api('delivery'), code: 'SHIV24'));
    await t.pumpAndSettle();
    expect(find.text('Shiv Water'), findsOneWidget);
    await t.tap(find.text('Yes, join'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '+91 98765 00002');
    await t.tap(find.text('Get code'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '123456');
    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'Asha');
    await t.enterText(find.byType(TextField).at(1), '12 Shanti Nagar');
    await t.enterText(find.byType(TextField).last, '380015');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('More Jar with tap'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(plan, {'items': [{'kind': 'jar_tap', 'qty': 1, 'freq': 'daily', 'weekdays': 0}]});
    expect(find.text('Coming tomorrow'), findsOneWidget);
    expect(find.text('₹200'), findsNWidgets(2));
    expect(find.text('Need it tomorrow?'), findsOneWidget);
    expect(find.text('Coming: 1 jar with tap'), findsOneWidget);
    expect(find.text('Order'), findsOneWidget);
  });
}
