import 'package:droply_core/droply_core.dart';

import 'home.dart';

class OrderTab extends StatefulWidget {
  const OrderTab({super.key, required this.shell, required this.me, required this.account});
  final HomeShellState shell;
  final Me me;
  final Account account;

  @override
  State<OrderTab> createState() => _OrderTabState();
}

class _OrderTabState extends State<OrderTab> {
  final cart = <String, int>{};
  late bool immediate = widget.account.vendor.immediateOn;
  String key = newKey();
  Json? done;

  VendorCard get v => widget.account.vendor;
  bool get fast => immediate && v.immediateOn;
  int get total => cart.entries.fold(fast ? v.immediateFee : 0, (s, e) => s + v.prices.amount(e.key, e.value));

  // A changed cart is a different order, so it gets a new key.
  void change(void Function() f) => setState(() {
    f();
    key = newKey();
  });

  Future<void> order() async {
    final res = await widget.shell.widget.api.post('/c/accounts/${widget.account.id}/orders', {
      'key': key, 'immediate': fast, 'items': [for (final e in cart.entries) {'kind': e.key, 'qty': e.value}],
    });
    if (!mounted) return;
    setState(() => done = res);
    await widget.shell.reload();
  }

  @override
  Widget build(BuildContext context) {
    final d = done;
    if (d != null) {
      final due = d['dueBy'] as String?;
      return PageBody(children: [
        const SizedBox(height: 16),
        const Center(child: Icon(Icons.check_circle, color: blue, size: 96)),
        Text('Order confirmed', textAlign: TextAlign.center, style: heading(32)),
        Text(itemsText([for (final e in cart.entries) Item({'kind': e.key, 'qty': e.value})]), textAlign: TextAlign.center, style: body(19, weight: FontWeight.w700)),
        Text(due != null ? 'Coming by ${clockAt(due)}' : 'Coming ${relativeDay(d['date'] as String, widget.me.date)}, ${v.window}', textAlign: TextAlign.center, style: body(18)),
        Text('${rupees(d['total'] as int)} is added to your hisab when it is delivered.', textAlign: TextAlign.center, style: body(17, color: muted)),
        ActionButton('Go to home', () async => widget.shell.show(0)),
        ActionButton('Order something else', () async => change(() {
          cart.clear();
          done = null;
        }), look: Look.line),
      ]);
    }
    final a = widget.account, others = widget.me.active;
    return PageBody(padding: 16, children: [
      Text('Order now', style: heading(26)),
      if (others.length > 1) AccountPicker(accounts: others, selected: a.id, onPick: (id) => widget.shell.show(2, id)) else Text(v.name, style: body(17, color: muted)),
      if (!a.active)
        Text('You stopped this vendor. Join again with the QR code to order.', style: body(18))
      else if (v.paused)
        Panel(color: orangeTint, border: false, child: Text('${v.name} is not taking new orders right now.', style: body(17, weight: FontWeight.w600, color: orange)))
      else ...[
        for (final kind in v.prices.kinds)
          Row(children: [
            ProductPicture(kind, size: 72),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(productName(kind), style: body(18, weight: FontWeight.w700)),
              Text('${rupees(v.prices[kind]!)}${kind == 'milk' ? ' a litre' : ''}', style: body(16, color: muted)),
            ])),
            CountPicker(
              what: productName(kind), value: cart[kind] ?? 0, text: cart[kind] == null ? '0' : quantity(kind, cart[kind]!),
              onChanged: (n) => change(() => n == 0 ? cart.remove(kind) : cart[kind] = n),
            ),
          ]),
        if (v.immediateOn) ...[
          Text('When?', style: heading(24)),
          Row(spacing: 10, children: [
            Expanded(child: Choice.text('Immediate', sub: 'In 60 minutes, ${v.immediateFee == 0 ? 'free' : rupees(v.immediateFee)}', on: fast, onTap: () => change(() => immediate = true))),
            Expanded(child: Choice.text('Normal', sub: 'Next round, free', on: !fast, onTap: () => change(() => immediate = false))),
          ]),
        ],
        if (cart.isEmpty)
          Text('Add water or milk to order.', style: body(17, color: muted))
        else ...[
          SplitRow(Text('Total', style: body(19, weight: FontWeight.w700)), Text(rupees(total), style: heading(34))),
          ActionButton('Order now', order),
          Text('No payment now. It is added to your hisab.', textAlign: TextAlign.center, style: body(16, color: muted)),
        ],
      ],
    ]);
  }
}
