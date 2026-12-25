import 'package:flutter_web_plugins/url_strategy.dart' if (dart.library.io) 'no_web.dart';
import 'package:novito_core/novito_core.dart';

import 'home.dart';
import 'join.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();
  final api = Api('customer');
  await api.load();
  runApp(CustomerApp(api: api, code: vendorCode(Uri.base.queryParameters['v'] ?? '')));
}

class CustomerApp extends StatefulWidget {
  const CustomerApp({super.key, required this.api, this.code});
  final Api api;

  /// The vendor code from a scanned QR code that opened the website.
  final String? code;

  @override
  State<CustomerApp> createState() => _CustomerAppState();
}

class _CustomerAppState extends State<CustomerApp> {
  final nav = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    widget.api.onLoggedOut = () => nav.currentState?.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => JoinPage(api: widget.api)), (_) => false);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Novito', navigatorKey: nav, theme: novitoTheme(), debugShowCheckedModeBanner: false,
    // One start page only: the default would also put the plain "/" page behind a "/?v=CODE" link.
    onGenerateInitialRoutes: (_) => [MaterialPageRoute(builder: _start)],
    onGenerateRoute: (_) => MaterialPageRoute(builder: _start),
  );

  Widget _start(BuildContext _) => widget.api.loggedIn && widget.code == null ? HomeShell(api: widget.api) : JoinPage(api: widget.api, code: widget.code);
}
