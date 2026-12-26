import 'package:droply_core/droply_core.dart';
import 'package:flutter_web_plugins/url_strategy.dart' if (dart.library.io) 'no_web.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'customer/home.dart';
import 'customer/join.dart';
import 'delivery/day.dart';
import 'login_page.dart';
import 'roles.dart';
import 'vendor/welcome.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();
  final customer = Api('customer'), vendor = Api('vendor'), delivery = Api('delivery');
  await Future.wait([customer.load(), vendor.load(), delivery.load()]);
  final role = (await SharedPreferences.getInstance()).getString('role');
  final link = Uri.base.queryParameters;
  runApp(DroplyApp(customer: customer, vendor: vendor, delivery: delivery, role: role, code: vendorCode(link['v'] ?? ''), deliver: link.containsKey('deliver')));
}

/// One app for customers, vendors and delivery people, on the website and on Android.
class DroplyApp extends StatefulWidget {
  const DroplyApp({super.key, required this.customer, required this.vendor, required this.delivery, this.role, this.code, this.deliver = false});
  final Api customer, vendor, delivery;

  /// How the app was last used: "customer", "vendor" or "delivery".
  final String? role;

  /// The vendor code from a scanned QR code that opened the website.
  final String? code;

  /// Opened from the link that a vendor sends to a delivery person.
  final bool deliver;

  @override
  State<DroplyApp> createState() => _DroplyAppState();
}

class _DroplyAppState extends State<DroplyApp> {
  final nav = GlobalKey<NavigatorState>();
  late final apis = {'customer': widget.customer, 'vendor': widget.vendor, 'delivery': widget.delivery};

  @override
  void initState() {
    super.initState();
    for (final api in apis.values) {
      api.onLoggedOut = () => nav.currentState?.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const ChoosePage()), (_) => false);
    }
  }

  Widget _page(String role) {
    final api = apis[role]!;
    return switch (role) {
      'vendor' => api.loggedIn ? VendorGate(api: api) : StaffLoginPage(api: api, title: 'Log in as vendor', sub: 'Water and milk deliveries, hisab and money in one place.', home: (_) => VendorGate(api: api)),
      'delivery' => api.loggedIn ? DeliveryPage(api: api) : StaffLoginPage(api: api, title: 'Log in to deliver', sub: 'Use the number your vendor added.', home: (_) => DeliveryPage(api: api)),
      _ => api.loggedIn ? HomeShell(api: api) : JoinPage(api: api),
    };
  }

  Widget _start() {
    if (widget.deliver) return _page('delivery');
    if (widget.code != null) return JoinPage(api: widget.customer, code: widget.code);
    // Someone who joined from a QR link never chose a role, so whoever is logged in counts too.
    final loggedIn = [for (final MapEntry(:key, :value) in apis.entries) if (value.loggedIn) key];
    if (loggedIn.isEmpty) return const ChoosePage();
    return _page(loggedIn.contains(widget.role) ? widget.role! : loggedIn.first);
  }

  Future<void> _open(String role) async {
    await (await SharedPreferences.getInstance()).setString('role', role);
    final loggedIn = apis[role]!.loggedIn;
    // Before login the choice stays behind the page, so Back returns to it.
    await nav.currentState?.pushAndRemoveUntil(MaterialPageRoute<void>(builder: (_) => _page(role)), (r) => !loggedIn && r.isFirst);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Droply', navigatorKey: nav, theme: droplyTheme(), debugShowCheckedModeBanner: false,
    builder: (_, child) => Roles(open: _open, child: child!),
    // One start page only: the default would also put the plain "/" page behind a "/?v=CODE" link.
    onGenerateInitialRoutes: (_) => [MaterialPageRoute(builder: (_) => _start())],
    onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => _start()),
  );
}
