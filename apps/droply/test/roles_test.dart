import 'package:droply/main.dart';
import 'package:droply_core/droply_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('the app asks who you are, and Back returns to the question', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(DroplyApp(customer: Api('customer'), vendor: Api('vendor'), delivery: Api('delivery')));
    await t.pumpAndSettle();
    await t.tap(find.text('Vendor'));
    await t.pumpAndSettle();
    expect(find.text('Log in as vendor'), findsOneWidget);
    await t.tap(find.byTooltip('Back'));
    await t.pumpAndSettle();
    await t.tap(find.text('Customer'));
    await t.pumpAndSettle();
    expect(find.text('Join your vendor'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString('role'), 'customer');
  });

  testWidgets('a customer who joined from a QR link comes back to their pages', (t) async {
    SharedPreferences.setMockInitialValues({'token_customer': 't'});
    final customer = Api('customer');
    await customer.load();
    await t.pumpWidget(DroplyApp(customer: customer, vendor: Api('vendor'), delivery: Api('delivery')));
    await t.pump();
    expect(find.text('Who are you?'), findsNothing);
    await t.pumpAndSettle();
  });
}
