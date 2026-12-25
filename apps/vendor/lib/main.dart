import 'package:droply_core/droply_core.dart';

import 'register.dart';
import 'shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final api = Api('vendor');
  await api.load();
  runApp(VendorApp(api: api));
}

class VendorApp extends StatefulWidget {
  const VendorApp({super.key, required this.api});
  final Api api;

  @override
  State<VendorApp> createState() => _VendorAppState();
}

class _VendorAppState extends State<VendorApp> {
  final nav = GlobalKey<NavigatorState>();

  void restart(Widget page) => nav.currentState?.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => page), (_) => false);

  @override
  void initState() {
    super.initState();
    widget.api.onLoggedOut = () => restart(WelcomePage(api: widget.api));
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Droply Vendor', navigatorKey: nav, theme: droplyTheme(), debugShowCheckedModeBanner: false,
    home: widget.api.loggedIn ? VendorGate(api: widget.api) : WelcomePage(api: widget.api),
  );
}

/// Shows registration until the shop has a name, prices and a code.
class VendorGate extends StatelessWidget {
  const VendorGate({super.key, required this.api});
  final Api api;

  @override
  Widget build(BuildContext context) => Material(
    child: Loader<Shop>(
      load: () async => Shop(await api.get('/v/me')),
      builder: (_, shop, reload) => shop.code.isEmpty ? RegisterPage(api: api, onDone: reload) : VendorShell(api: api, shop: shop),
    ),
  );
}

class WelcomePage extends StatelessWidget {
  const WelcomePage({super.key, required this.api});
  final Api api;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(children: [
      Container(
        width: double.infinity, color: blue,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
              const DroplyLogo(size: 48),
              Text('Droply for vendors', style: heading(32, Colors.white)),
              Text('Water and milk deliveries, hisab and money in one place.', style: body(17, color: Colors.white)),
            ]),
          ),
        ),
      ),
      Expanded(
        child: PageBody(padding: 24, children: [
          PhoneLogin(api: api, onDone: () => Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => VendorGate(api: api)), (_) => false)),
        ]),
      ),
    ]),
  );
}
