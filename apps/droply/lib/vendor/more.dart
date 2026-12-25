import 'package:droply_core/droply_core.dart';
import 'package:url_launcher/url_launcher.dart';

import '../roles.dart';
import 'qr.dart';
import 'register.dart';

class MoreTab extends StatelessWidget {
  const MoreTab({super.key, required this.api});
  final Api api;

  @override
  Widget build(BuildContext context) => Loader<Shop>(
    load: () async => Shop(await api.get('/v/me')),
    builder: (context, shop, reload) {
      Widget row(IconData icon, String title, String sub, Widget page) => Panel(
        onTap: () async {
          await open(context, page);
          await reload();
        },
        child: Row(children: [
          Icon(icon, color: blue, size: 28), const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: body(18, weight: FontWeight.w700)), Text(sub, style: body(15, color: muted))])),
          const Icon(Icons.chevron_right, color: muted),
        ]),
      );
      final total = shop.totalJars;
      return PageBody(padding: 16, children: [
        Text(shop.name, style: heading(28)),
        row(Icons.qr_code, 'My QR code', 'Code ${shop.code}', QrPage(shop: shop)),
        row(Icons.sell_outlined, 'Prices', [for (final k in shop.prices.kinds) '${productName(k)} ${rupees(shop.prices[k]!)}'].join(', '), PricesPage(api: api, shop: shop)),
        if (shop.prices.water)
          row(Icons.water_drop_outlined, 'My jars', total == null ? 'Write how many jars you own' : 'Total $total, at homes ${shop.jarsAtHomes}, at shop ${total - shop.jarsAtHomes}', JarsPage(api: api, shop: shop)),
        row(Icons.place_outlined, 'Area', shop.lat == null ? 'Not set: everyone with your code can order' : '${plain(shop.radiusKm)} km around your shop', AreaPage(api: api, shop: shop)),
        row(Icons.schedule, 'Time and immediate delivery', '${clock(shop.windowFrom)} to ${clock(shop.windowTo)}', TimePage(api: api, shop: shop)),
        row(Icons.currency_rupee, 'UPI for payments', shop.upiId ?? 'Not set: customers pay cash', UpiPage(api: api, shop: shop)),
        row(Icons.event_busy_outlined, 'Holidays', shop.holidays.isEmpty ? 'None coming' : shop.holidays.map(dayText).join(', '), HolidayPage(api: api)),
        ActionButton('Privacy', () async => launchUrl(Uri.parse('$webUrl/privacy.html')), look: Look.line),
        if (Roles.of(context) case final roles?) ActionButton('Open as customer', () => roles.open('customer'), look: Look.line),
        ActionButton('Log out', api.logout, look: Look.line),
        TextButton(
          onPressed: () => attempt(context, () async {
            if (await confirm(context, 'Delete your shop?', 'All deliveries stop and your code no longer works. This can\'t be undone. Customers can still see their old hisab.', 'Yes, delete')) await api.deleteAccount();
          }),
          child: Text('Delete my account', style: body(16, weight: FontWeight.w600, color: orange)),
        ),
      ]);
    },
  );
}

String plain(double n) => n == n.roundToDouble() ? '${n.round()}' : '$n';

/// Saves settings, says so, and goes back.
Future<void> saveSettings(BuildContext context, Api api, Json change) async {
  await api.patch('/v/settings', change);
  if (!context.mounted) return;
  say(context, 'Saved.');
  Navigator.pop(context);
}

class PricesPage extends StatefulWidget {
  const PricesPage({super.key, required this.api, required this.shop});
  final Api api;
  final Shop shop;

  @override
  State<PricesPage> createState() => _PricesPageState();
}

class _PricesPageState extends State<PricesPage> {
  late final prices = PriceFields(widget.shop.prices);
  late bool water = widget.shop.prices.water, milk = widget.shop.prices.milk;

  @override
  void dispose() {
    prices.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Prices')),
    body: PageBody(gap: 18, children: [
      SellsPicker(water: water, milk: milk, onChanged: (w, m) => setState(() {
        water = w;
        milk = m;
      })),
      ...prices.fields(water: water, milk: milk),
      Text('A new price starts today. Days already delivered keep the old price.', style: body(16, color: muted)),
      ActionButton('Save', () async {
        final p = prices.read(water: water, milk: milk);
        if (p == null) return say(context, 'Write your price in whole rupees.');
        await saveSettings(context, widget.api, {'prices': p});
      }),
    ]),
  );
}

class JarsPage extends StatefulWidget {
  const JarsPage({super.key, required this.api, required this.shop});
  final Api api;
  final Shop shop;

  @override
  State<JarsPage> createState() => _JarsPageState();
}

class _JarsPageState extends State<JarsPage> {
  late final total = TextEditingController(text: '${widget.shop.totalJars ?? ''}');

  @override
  void dispose() {
    total.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = int.tryParse(total.text), home = widget.shop.jarsAtHomes;
    return Scaffold(
      appBar: AppBar(title: const Text('My jars')),
      body: PageBody(gap: 18, children: [
        Field('Total jars you own', total, hint: 'For example 200', keyboard: TextInputType.number, maxLength: 6, onChanged: (_) => setState(() {})),
        SplitRow(Text('At customers\' homes', style: body(18)), Text('$home', style: heading(26))),
        SplitRow(Text('At your shop', style: body(18)), Text(n == null ? '-' : '${n - home}', style: heading(26))),
        Text('Homes are counted from the jars you deliver and the empty jars you take back.', style: body(16, color: muted)),
        ActionButton('Save', () async {
          if (n == null) return say(context, 'Write a number.');
          await saveSettings(context, widget.api, {'totalJars': n});
        }),
      ]),
    );
  }
}

class AreaPage extends StatefulWidget {
  const AreaPage({super.key, required this.api, required this.shop});
  final Api api;
  final Shop shop;

  @override
  State<AreaPage> createState() => _AreaPageState();
}

class _AreaPageState extends State<AreaPage> {
  late double? lat = widget.shop.lat, lng = widget.shop.lng;
  late int km = widget.shop.radiusKm.round().clamp(1, 50);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Area')),
    body: PageBody(gap: 18, children: [
      Text('Where do you deliver?', style: heading(26)),
      ActionButton(lat == null ? 'Set my shop\'s place' : 'Shop\'s place is set. Set again', () async {
        final at = await whereAmI();
        if (!context.mounted) return;
        if (at == null) return say(context, 'Allow location for Droply and try again.');
        setState(() {
          lat = at.lat;
          lng = at.lng;
        });
      }, look: Look.soft, icon: lat == null ? Icons.place_outlined : Icons.check),
      Text('Press this when you are at your shop.', style: body(16, color: muted)),
      SplitRow(Text('How far you go', style: body(18, weight: FontWeight.w600)), CountPicker(text: '$km km', what: 'distance', value: km, min: 1, max: 50, onChanged: (n) => setState(() => km = n))),
      Text('New customers near you can find your shop in Droply.', style: body(16, color: muted)),
      ActionButton('Save', () async {
        if (lat == null) return say(context, 'Set your shop\'s place first.');
        await saveSettings(context, widget.api, {'lat': lat, 'lng': lng, 'radiusKm': km});
      }),
    ]),
  );
}

class TimePage extends StatefulWidget {
  const TimePage({super.key, required this.api, required this.shop});
  final Api api;
  final Shop shop;

  @override
  State<TimePage> createState() => _TimePageState();
}

class _TimePageState extends State<TimePage> {
  late String from = widget.shop.windowFrom, to = widget.shop.windowTo, cutoff = widget.shop.cutoff;
  late bool immediate = widget.shop.immediateOn;
  late final fee = TextEditingController(text: plainRupees(widget.shop.immediateFee));

  @override
  void dispose() {
    fee.dispose();
    super.dispose();
  }

  Widget time(String label, String value, void Function(String) set) => SplitRow(
    Text(label, style: body(18)),
    ActionButton(clock(value), () async {
      final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.parse(value.substring(0, 2)), minute: int.parse(value.substring(3, 5))));
      if (t != null && mounted) setState(() => set('${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}'));
    }, look: Look.line, small: true),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Delivery time')),
    body: PageBody(gap: 18, children: [
      time('Start', from, (v) => from = v),
      time('Finish', to, (v) => to = v),
      time('Changes for today close at', cutoff, (v) => cutoff = v),
      Text('After this time, a customer\'s skip or change counts from tomorrow.', style: body(16, color: muted)),
      const Divider(),
      SplitRow(Text('Immediate delivery in 60 minutes, 7 AM to 9 PM', style: body(18)), Switch(value: immediate, onChanged: (v) => setState(() => immediate = v))),
      if (immediate) Field('Extra charge in ₹ (0 for free)', fee, keyboard: TextInputType.number, maxLength: 4),
      ActionButton('Save', () async {
        final extra = int.tryParse(fee.text.trim());
        if (immediate && (extra == null || extra > 1000)) return say(context, 'Write a charge from 0 to 1000.');
        if (from.compareTo(to) >= 0) return say(context, 'Finish must be after start.');
        await saveSettings(context, widget.api, {'windowFrom': from, 'windowTo': to, 'cutoff': cutoff, 'immediateOn': immediate, if (immediate) 'immediateFee': extra! * 100});
      }),
    ]),
  );
}

class UpiPage extends StatefulWidget {
  const UpiPage({super.key, required this.api, required this.shop});
  final Api api;
  final Shop shop;

  @override
  State<UpiPage> createState() => _UpiPageState();
}

class _UpiPageState extends State<UpiPage> {
  late final upi = TextEditingController(text: widget.shop.upiId);

  @override
  void dispose() {
    upi.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('UPI for payments')),
    body: PageBody(gap: 18, children: [
      Field('Your UPI ID', upi, hint: 'For example shivwater@okaxis', keyboard: TextInputType.emailAddress, maxLength: 80),
      Text('Customers pay straight to this ID. Check it carefully. Leave it empty for cash only.', style: body(16, color: muted)),
      ActionButton('Save', () async {
        final t = upi.text.trim();
        if (t.isNotEmpty && !RegExp(r'^[\w.\-]{2,}@[a-zA-Z]{2,}$').hasMatch(t)) return say(context, 'A UPI ID looks like name@bank.');
        await saveSettings(context, widget.api, {'upiId': t.isEmpty ? null : t});
      }),
    ]),
  );
}

class HolidayPage extends StatelessWidget {
  const HolidayPage({super.key, required this.api});
  final Api api;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Holidays')),
    body: Loader<Shop>(
      load: () async => Shop(await api.get('/v/me')),
      builder: (context, shop, reload) => PageBody(children: [
        Text('On a holiday nothing goes out and nobody is charged.', style: body(17, color: muted)),
        for (final d in shop.holidays)
          Panel(child: SplitRow(Text(dayText(d), style: body(18, weight: FontWeight.w700)), ActionButton('Remove', () async {
            await api.post('/v/holidays', {'date': d, 'on': false});
            await reload();
          }, look: Look.line, small: true))),
        ActionButton('Add a holiday', () async {
          final now = DateTime.parse(shop.date);
          final d = await showDatePicker(context: context, initialDate: now, firstDate: now, lastDate: now.add(const Duration(days: 365)));
          if (d == null) return;
          await api.post('/v/holidays', {'date': isoDay(d), 'on': true});
          await reload();
        }, icon: Icons.add),
      ]),
    ),
  );
}
