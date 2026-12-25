import 'package:droply_core/droply_core.dart';

import 'register.dart';
import 'shell.dart';

/// Shows registration until the shop has a name, prices and a code.
class VendorGate extends StatelessWidget {
  const VendorGate({super.key, required this.api});
  final Api api;

  @override
  Widget build(BuildContext context) => Material(
    child: Loader<Shop>(
      load: () async => Shop(await api.get('/v/me')),
      builder: (_, shop, reload) => shop.code.isEmpty ? RegisterPage(api: api, onDone: reload) : VendorShell(api: api, shop: shop, onShopChanged: reload),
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
              Navigator.canPop(context)
                  ? IconButton(tooltip: 'Back', color: Colors.white, icon: const Icon(Icons.arrow_back), onPressed: () => Navigator.pop(context))
                  : const DroplyLogo(size: 48),
              Text('Log in as vendor', style: heading(32, Colors.white)),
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
