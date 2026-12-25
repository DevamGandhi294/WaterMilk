import 'package:droply_core/droply_core.dart';

/// "Need it tomorrow?" for one vendor. The marked button always shows what will really happen.
class TomorrowPanel extends StatelessWidget {
  const TomorrowPanel({super.key, required this.api, required this.a, required this.many, required this.onChanged});
  final Api api;
  final Account a;

  /// More than one vendor, so the vendor's name is shown too.
  final bool many;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final t = a.tomorrow;
    final extra = a.orders.where((o) => o.status == 'open' && !o.immediate && o.date == t.date).toList();
    final planned = t.state == 'coming';
    final yes = planned || extra.isNotEmpty;
    final coming = [if (planned) ...t.items, for (final o in extra) ...o.items];

    Future<void> run(Future<void> Function() change) => attempt(context, () async {
      await change();
      await onChanged();
    });

    Future<void> ask() async {
      if (await sheet<bool>(context, [_TomorrowSheet(api: api, a: a)]) == true) await onChanged();
    }

    Future<void> sayYes() async {
      if (yes) return;
      if (t.state == 'skipped') return run(() => api.post('/c/accounts/${a.id}/skip', {'date': t.date, 'on': false}));
      await ask();
    }

    Future<void> sayNo() async {
      if (!yes) return;
      await run(() async {
        for (final o in extra) {
          await api.delete('/c/orders/${o.id}');
        }
        if (planned) await api.post('/c/accounts/${a.id}/skip', {'date': t.date, 'on': true});
      });
    }

    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
        Text('Need it tomorrow?', style: heading(23)),
        Text([if (many) a.vendor.name, dayText(t.date)].join(', '), style: body(15, color: muted)),
        if (t.state == 'holiday')
          Tag.warn('${a.vendor.name} is closed tomorrow')
        else ...[
          Row(spacing: 10, children: [
            Expanded(child: Choice.text('Yes', on: yes, onTap: sayYes)),
            Expanded(child: Choice.text('No', on: !yes, onTap: sayNo)),
          ]),
          if (yes)
            SplitRow(
              Text('Coming: ${itemsText(coming)}', style: body(16, weight: FontWeight.w600, color: deep)),
              TextButton(onPressed: ask, child: Text('Add more', style: body(16, weight: FontWeight.w700, color: blue))),
            )
          else
            Text(t.state == 'skipped' ? 'Nothing comes tomorrow, and nothing is charged.' : 'Nothing comes tomorrow.', style: body(16, color: muted)),
        ],
      ]),
    );
  }
}

class _TomorrowSheet extends StatefulWidget {
  const _TomorrowSheet({required this.api, required this.a});
  final Api api;
  final Account a;

  @override
  State<_TomorrowSheet> createState() => _TomorrowSheetState();
}

class _TomorrowSheetState extends State<_TomorrowSheet> {
  final cart = <String, int>{};
  String key = newKey();
  VendorCard get v => widget.a.vendor;

  Future<void> save() async {
    if (cart.isEmpty) return say(context, 'Add water or milk first.');
    await widget.api.post('/c/accounts/${widget.a.id}/orders', {
      'key': key, 'immediate': false, 'tomorrow': true, 'items': [for (final e in cart.entries) {'kind': e.key, 'qty': e.value}],
    });
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [
    Text('How much for tomorrow?', style: heading(25)),
    for (final kind in v.prices.kinds) ProductCount(kind: kind, price: v.prices[kind]!, qty: cart[kind] ?? 0, onChanged: (n) => setState(() {
      n == 0 ? cart.remove(kind) : cart[kind] = n;
      key = newKey();
    })),
    if (cart.isNotEmpty) SplitRow(Text('Total', style: body(18, weight: FontWeight.w700)), Text(rupees(cart.entries.fold(0, (s, e) => s + v.prices.amount(e.key, e.value))), style: heading(28))),
    ActionButton('Bring it tomorrow', save),
    Text('Delivery ${v.window}. No payment now, it is added to your hisab.', textAlign: TextAlign.center, style: body(15, color: muted)),
  ]);
}

/// One product with its price and a count.
class ProductCount extends StatelessWidget {
  const ProductCount({super.key, required this.kind, required this.price, required this.qty, required this.onChanged});
  final String kind;
  final int price, qty;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(children: [
    ProductPicture(kind, size: 72),
    const SizedBox(width: 10),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(productName(kind), style: body(18, weight: FontWeight.w700)),
      Text('${rupees(price)}${kind == 'milk' ? ' a litre' : ''}', style: body(16, color: muted)),
    ])),
    CountPicker(what: productName(kind), value: qty, text: qty == 0 ? '0' : quantity(kind, qty), onChanged: onChanged),
  ]);
}
