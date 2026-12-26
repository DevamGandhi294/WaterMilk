import 'package:droply_core/droply_core.dart';

import 'money.dart';
import 'qr.dart';
import 'register.dart';

extension type Customer(Json j) {
  int get id => j['id'] as int;
  bool get active => j['status'] == 'active';
  bool get noPhone => j['noPhone'] as bool;
  String get name => j['name'] as String? ?? 'New customer';
  String get address => j['address'] as String? ?? '';
  String? get phone => j['phone'] as String?;
  int get balance => j['balance'] as int;
  int? get personId => j['personId'] as int?;
  String? get person => j['person'] as String?;
  int get takenToday => j['takenToday'] as int? ?? 0;
  int get jars => j['jars'] as int;
  List<PlanLine> get plan => [for (final p in j['plan'] as List) PlanLine(p as Json)];
  Hisab get hisab => Hisab(j['hisab'] as Json);
}

class CustomersTab extends StatelessWidget {
  const CustomersTab({super.key, required this.api, required this.shop});
  final Api api;
  final Shop shop;

  @override
  Widget build(BuildContext context) => Loader<List<Customer>>(
    load: () async => [for (final c in (await api.get('/v/customers'))['customers'] as List) Customer(c as Json)],
    builder: (context, all, reload) => PageBody(padding: 16, children: [
      Text('Customers', style: heading(28)),
      ActionButton('Add customers with QR code', () async => open(context, QrPage(shop: shop)), icon: Icons.qr_code),
      if (all.isEmpty) Text('No customers yet. Show your QR code or tell them your code ${shop.code}.', style: body(17, color: muted)),
      for (final c in all)
        Panel(
          onTap: () async {
            await open(context, CustomerPage(api: api, shop: shop, id: c.id));
            await reload();
          },
          child: SplitRow(
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.name, style: body(18, weight: FontWeight.w700)),
              Text(c.active ? planText(c.plan) : 'Stopped', style: body(15, color: muted)),
            ]),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(rupees(c.balance.abs()), style: body(19, weight: FontWeight.w700, color: c.balance > 0 ? ink : green)),
              Text(c.balance > 0 ? 'to get' : c.balance < 0 ? 'advance' : 'clear', style: body(14, color: muted)),
            ]),
          ),
        ),
      ActionButton('Customer has no phone', () async {
        if (await open<bool>(context, NoPhonePage(api: api, prices: shop.prices)) == true) await reload();
      }, look: Look.line),
    ]),
  );
}

class CustomerPage extends StatefulWidget {
  const CustomerPage({super.key, required this.api, required this.shop, required this.id});
  final Api api;
  final Shop shop;
  final int id;

  @override
  State<CustomerPage> createState() => _CustomerPageState();
}

class _CustomerPageState extends State<CustomerPage> {
  final loader = GlobalKey<LoaderState<Customer>>();
  String? month, selected;

  void go(String m) {
    month = m;
    selected = null;
    loader.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Customer hisab')),
    body: Loader<Customer>(
      key: loader,
      load: () async => Customer(await widget.api.get('/v/customers/${widget.id}${month == null ? '' : '?month=$month'}')),
      builder: (context, c, reload) {
        final h = c.hisab, day = h.days.where((d) => d.date == selected).firstOrNull;
        return PageBody(padding: 16, children: [
          Text(c.name, style: heading(28)),
          Text([c.address, if (c.active) planText(c.plan) else 'Stopped', if (widget.shop.prices.water || c.jars > 0) 'Jars at home: ${c.jars}'].join('\n'), style: body(17, color: muted)),
          if (c.phone != null)
            Row(spacing: 10, children: [
              Expanded(child: ActionButton('Call', () async => call(c.phone!), look: Look.line, small: true, icon: Icons.call_outlined)),
              Expanded(child: ActionButton('Send hisab', () async => whatsApp(c.phone!, billText(widget.shop, c)), look: Look.line, small: true)),
            ]),
          if (c.jars + c.takenToday > 0)
            ActionButton('Take empty jars', () async {
              if (await sheet<bool>(context, [EmptyJarsSheet(api: widget.api, customer: c)]) == true) await reload();
            }, look: Look.soft),
          MonthPicker(month: h.month, last: widget.shop.date.substring(0, 7), onChanged: go),
          HisabCalendar(hisab: h, selected: selected, onTap: (d) => setState(() => selected = d.date)),
          if (day != null)
            Panel(color: tint, border: false, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(dayText(day.date), style: body(17, weight: FontWeight.w700)), Text(HisabCalendar.stateText(day), style: body(16, color: deep))])),
          HisabTotals(h),
          ActionButton('Got money', () async {
            if (await gotMoney(context, widget.api, c.id, c.name, c.balance)) await reload();
          }),
          if (c.noPhone && c.active)
            ActionButton('Change jars or days', () async {
              if (await open<bool>(context, NoPhonePage(api: widget.api, prices: widget.shop.prices, customer: c)) == true) await reload();
            }, look: Look.soft),
        ]);
      },
    ),
  );
}

/// Empty jars taken back without a delivery.
class EmptyJarsSheet extends StatefulWidget {
  const EmptyJarsSheet({super.key, required this.api, required this.customer});
  final Api api;
  final Customer customer;

  @override
  State<EmptyJarsSheet> createState() => _EmptyJarsSheetState();
}

class _EmptyJarsSheetState extends State<EmptyJarsSheet> {
  late int taken = widget.customer.takenToday;

  @override
  Widget build(BuildContext context) {
    final all = widget.customer.jars + widget.customer.takenToday;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [
      Text('Empty jars from ${widget.customer.name}', style: heading(26)),
      SplitRow(Text('Taken back today, without a delivery', style: body(17)), CountPicker(text: '$taken', what: 'empty jars', value: taken, max: all, width: 44, onChanged: (n) => setState(() => taken = n))),
      SplitRow(Text('Left at their home', style: body(17)), SizedBox(width: 140, child: Text('${all - taken}', textAlign: TextAlign.center, style: heading(24)))),
      ActionButton('Save', () async {
        await widget.api.put('/v/customers/${widget.customer.id}/empties', {'qty': taken});
        if (context.mounted) Navigator.pop(context, true);
      }),
    ]);
  }
}

/// The month's hisab as a WhatsApp message.
String billText(Shop shop, Customer c) {
  final h = c.hisab;
  return [
    '${shop.name}: hisab for ${monthText(h.month)}', c.name,
    if (h.previous != 0) '${h.previous > 0 ? 'Left from before' : 'Advance from before'}: ${rupees(h.previous.abs())}',
    for (final l in h.lines) '${l.text}: ${rupees(l.amount)}',
    if (h.received != 0) 'Paid: ${rupees(h.received)}',
    h.toPay < 0 ? 'Advance: ${rupees(-h.toPay)}' : 'To pay: ${rupees(h.toPay)}',
    if (c.active && !c.noPhone) 'See every day: $webUrl',
  ].join('\n');
}

/// Adds a customer who has no phone, or changes what they get.
class NoPhonePage extends StatefulWidget {
  const NoPhonePage({super.key, required this.api, required this.prices, this.customer});
  final Api api;
  final Prices prices;
  final Customer? customer;

  @override
  State<NoPhonePage> createState() => _NoPhonePageState();
}

class _NoPhonePageState extends State<NoPhonePage> {
  final name = TextEditingController(), address = TextEditingController();
  late final lines = {for (final p in widget.customer?.plan ?? const <PlanLine>[]) if (widget.prices[p.kind] != null) p.kind: p};

  @override
  void dispose() {
    name.dispose();
    address.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (lines.values.any((l) => l.freq == 'weekdays' && l.weekdays == 0)) return say(context, 'Tap at least one day.');
    final items = lines.values.toList(), c = widget.customer;
    if (c != null) {
      await widget.api.put('/v/customers/${c.id}/plan', {'items': items});
    } else {
      if (name.text.trim().isEmpty || address.text.trim().isEmpty) return say(context, 'Write the name and address.');
      await widget.api.post('/v/customers', {'name': name.text.trim(), 'address': address.text.trim(), 'items': items});
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.customer?.name ?? 'Customer has no phone')),
    body: PageBody(children: [
      if (widget.customer == null) ...[
        Text('Only for customers who can\'t use a phone. Everyone else joins with your QR code.', style: body(16, color: muted)),
        Field('Name', name, caps: TextCapitalization.words, maxLength: 80),
        Field('House and street', address, caps: TextCapitalization.words, maxLength: 200),
      ],
      Text('What should go, and when?', style: heading(23)),
      for (final kind in widget.prices.kinds)
        PlanCard(kind: kind, price: widget.prices[kind]!, line: lines[kind], onChanged: (l) => setState(() => l == null ? lines.remove(kind) : lines[kind] = l)),
      ActionButton('Save', save),
    ]),
  );
}
