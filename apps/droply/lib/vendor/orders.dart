import 'package:droply_core/droply_core.dart';

extension type VendorOrder(Json j) implements OrderView {
  String get name => j['name'] as String? ?? 'Customer';
  String get address => j['address'] as String? ?? '';
  String? get phone => j['phone'] as String?;
}

class OrdersTab extends StatelessWidget {
  const OrdersTab({super.key, required this.api, required this.onChanged});
  final Api api;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) => Loader<(List<VendorOrder>, bool, String)>(
    load: () async {
      final (orders, me) = await (api.get('/v/orders'), api.get('/v/me')).wait;
      return ([for (final o in orders['orders'] as List) VendorOrder(o as Json)], me['paused'] as bool, me['date'] as String);
    },
    builder: (context, data, reload) {
      final (orders, paused, today) = data;
      return PageBody(padding: 16, children: [
        Text('Orders', style: heading(28)),
        Panel(
          color: paused ? orangeTint : Colors.white,
          child: SplitRow(
            Text(paused ? 'New orders are paused' : 'Orders in your area are accepted by themselves', style: body(16, weight: FontWeight.w600)),
            ActionButton(paused ? 'Start' : 'Pause', () async {
              await api.patch('/v/settings', {'paused': !paused});
              await reload();
            }, small: true, look: paused ? Look.main : Look.line),
          ),
        ),
        if (orders.isEmpty) Text('No orders now. Extra orders from your customers come here.', style: body(17, color: muted)),
        for (final o in orders)
          Panel(
            key: ValueKey(o.id),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
              SplitRow(
                Text(o.name, style: body(19, weight: FontWeight.w700)),
                switch (o.status) {
                  'delivered' => const Tag.good('Done'),
                  'missed' => const Tag.warn('Missed'),
                  'cancelled' => const Tag.warn('Can\'t deliver'),
                  _ => o.dueBy != null ? Tag.warn('By ${clockAt(o.dueBy!)}') : Tag(relativeDay(o.date, today)),
                },
              ),
              Text(o.address, style: body(16, color: muted)),
              SplitRow(Text(itemsText(o.items), style: body(18, weight: FontWeight.w700, color: deep)), Text(rupees(o.total), style: body(18, weight: FontWeight.w700))),
              if (o.status == 'open') ...[
                ActionButton('Done', () async {
                  await api.post('/v/mark', {'accountId': o.j['accountId'], 'orderId': o.id, 'date': o.date, 'status': 'delivered'});
                  await reload();
                  await onChanged();
                }, icon: Icons.check),
                Row(spacing: 8, children: [
                  if (o.phone != null) ...[
                    Expanded(child: ActionButton('Call', () async => call(o.phone!), look: Look.line, small: true)),
                    Expanded(child: ActionButton('WhatsApp', () async => whatsApp(o.phone!, 'Hello ${o.name}, about your order: ${itemsText(o.items)}.'), look: Look.line, small: true)),
                  ],
                ]),
                TextButton(
                  onPressed: () => attempt(context, () async {
                    if (!await confirm(context, 'Can\'t deliver?', 'The order is closed and nothing is charged. Call ${o.name} if you can.', 'Close the order')) return;
                    await api.post('/v/orders/${o.id}/cancel');
                    await reload();
                    await onChanged();
                  }),
                  child: Text('Can\'t deliver', style: body(16, weight: FontWeight.w600, color: orange)),
                ),
              ],
            ]),
          ),
      ]);
    },
  );
}
