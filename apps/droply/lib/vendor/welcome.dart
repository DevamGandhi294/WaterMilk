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
