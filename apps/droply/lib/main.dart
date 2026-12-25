import 'package:droply_core/droply_core.dart';
import 'package:flutter_web_plugins/url_strategy.dart' if (dart.library.io) 'no_web.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'customer/home.dart';
import 'customer/join.dart';
import 'roles.dart';
import 'vendor/welcome.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();
  final customer = Api('customer'), vendor = Api('vendor');
  await Future.wait([customer.load(), vendor.load()]);
  final role = (await SharedPreferences.getInstance()).getString('role');
  runApp(DroplyApp(customer: customer, vendor: vendor, role: role, code: vendorCode(Uri.base.queryParameters['v'] ?? '')));
}

/// One app for customers and vendors, on the website and on Android.
class DroplyApp extends StatefulWidget {
  const DroplyApp({super.key, required this.customer, required this.vendor, this.role, this.code});
  final Api customer, vendor;

  /// How the app was last used: "customer" or "vendor".
  final String? role;

  /// The vendor code from a scanned QR code that opened the website.
  final String? code;

  @override
  State<DroplyApp> createState() => _DroplyAppState();
}

class _DroplyAppState extends State<DroplyApp> {
  final nav = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    for (final api in [widget.customer, widget.vendor]) {
      api.onLoggedOut = () => nav.currentState?.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const ChoosePage()), (_) => false);
    }
  }

  Widget _page(String role) => role == 'vendor'
      ? (widget.vendor.loggedIn ? VendorGate(api: widget.vendor) : WelcomePage(api: widget.vendor))
      : (widget.customer.loggedIn ? HomeShell(api: widget.customer) : JoinPage(api: widget.customer));

  Widget _start() {
    if (widget.code != null) return JoinPage(api: widget.customer, code: widget.code);
    // Someone who joined from a QR link never chose a role, so whoever is logged in counts too.
    final loggedIn = [if (widget.customer.loggedIn) 'customer', if (widget.vendor.loggedIn) 'vendor'];
    if (loggedIn.isEmpty) return const ChoosePage();
    return _page(loggedIn.contains(widget.role) ? widget.role! : loggedIn.first);
  }

  Future<void> _open(String role) async {
    await (await SharedPreferences.getInstance()).setString('role', role);
    final loggedIn = (role == 'vendor' ? widget.vendor : widget.customer).loggedIn;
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
