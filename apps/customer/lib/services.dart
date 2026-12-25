import 'package:novito_core/novito_core.dart';

import 'address.dart';
import 'home.dart';
import 'join.dart';

class ServicesTab extends StatefulWidget {
  const ServicesTab({super.key, required this.shell, required this.me});
  final HomeShellState shell;
  final Me me;

  @override
  State<ServicesTab> createState() => _ServicesTabState();
}

class _ServicesTabState extends State<ServicesTab> {
  late String kind = widget.me.active.any((a) => a.vendor.prices.water) ? 'milk' : 'water';
  final found = <String, Json>{};
  Api get api => widget.shell.widget.api;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final k = kind;
    await attempt(context, () async {
      final r = await api.get('/c/vendors?kind=$k');
      if (mounted) setState(() => found[k] = r);
    });
  }

  Future<void> addLocation() async {
    await open(context, AddressPage(api: api, me: widget.me, onSaved: Navigator.pop));
    await widget.shell.reload();
    await load();
  }

  @override
  Widget build(BuildContext context) {
    final r = found[kind];
    final vendors = [for (final v in (r?['vendors'] as List? ?? const [])) VendorCard(v as Json)];
    return PageBody(padding: 16, children: [
      Text('What do you need?', style: heading(26)),
      Row(spacing: 10, children: [
        for (final (k, name) in const [('water', 'Water'), ('milk', 'Milk')])
          Expanded(
            child: Choice(
              on: kind == k,
              onTap: () {
                setState(() => kind = k);
                load();
              },
              child: Column(children: [ProductPicture(k == 'milk' ? 'milk' : 'jar_tap', size: 84), Text(name, style: body(19, weight: FontWeight.w700))]),
            ),
          ),
      ]),
      if (r == null)
        const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
      else if (r['needLocation'] == true) ...[
        Text('Add your location to see vendors near you.', style: body(17)),
        ActionButton('Add my location', addLocation, icon: Icons.place_outlined),
      ] else if (vendors.isEmpty)
        Text('No vendor near you yet.', style: body(18, weight: FontWeight.w600))
      else
        for (final v in vendors)
          Panel(
            child: SplitRow(
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(v.name, style: body(18, weight: FontWeight.w700)),
                Text('${v.window}, ${v.km} km', style: body(15, color: muted)),
                Text([for (final k in v.prices.kinds) if ((k == 'milk') == (kind == 'milk')) '${productName(k)} ${rupees(v.prices[k]!)}'].join('\n'), style: body(16, weight: FontWeight.w600, color: deep)),
              ]),
              v.accountId != null
                  ? ActionButton('See hisab', () async => widget.shell.show(1, v.accountId), look: Look.soft, small: true)
                  : ActionButton('Join', () => goOn(context, api, joinCode: v.code), small: true),
            ),
          ),
      ActionButton('Scan a vendor\'s QR code', () async => open(context, JoinPage(api: api)), look: Look.line, icon: Icons.qr_code_scanner),
    ]);
  }
}
