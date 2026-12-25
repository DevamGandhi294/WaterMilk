import 'package:novito_core/novito_core.dart';

/// The vendor's own shop, as the server answers it.
extension type Shop(Json j) {
  String get name => j['name'] as String? ?? '';
  String get code => j['code'] as String? ?? '';
  String get phone => j['phone'] as String? ?? '';
  String? get address => j['address'] as String?;
  double? get lat => (j['lat'] as num?)?.toDouble();
  double? get lng => (j['lng'] as num?)?.toDouble();
  double get radiusKm => (j['radiusKm'] as num).toDouble();
  String get windowFrom => j['windowFrom'] as String;
  String get windowTo => j['windowTo'] as String;
  String get cutoff => j['cutoff'] as String;
  bool get immediateOn => j['immediateOn'] as bool;
  int get immediateFee => j['immediateFee'] as int;
  String? get upiId => j['upiId'] as String?;
  bool get paused => j['paused'] as bool;
  Prices get prices => Prices(j['prices'] as Json);
  List<String> get holidays => (j['holidays'] as List).cast<String>();
  String get date => j['date'] as String;
  int? get totalJars => j['totalJars'] as int?;
  int get jarsAtHomes => j['jarsAtHomes'] as int;
}

/// Price boxes for what the vendor sells. An empty box means not sold.
class PriceFields {
  PriceFields([Prices? p]) {
    for (final e in text.entries) {
      final now = p?[e.key];
      if (now != null) e.value.text = plainRupees(now);
    }
  }
  final text = {for (final k in ['jar_plain', 'jar_tap', 'milk']) k: TextEditingController()};

  void dispose() {
    for (final t in text.values) {
      t.dispose();
    }
  }

  List<Widget> fields({required bool water, required bool milk}) => [
    if (water) ...[_field('jar_plain', 'Jar without tap, price in ₹', '30'), _field('jar_tap', 'Jar with tap, price in ₹', '40')],
    if (milk) _field('milk', 'Milk, price for 1 litre in ₹', '60'),
  ];

  Widget _field(String kind, String label, String example) => Row(crossAxisAlignment: CrossAxisAlignment.end, spacing: 12, children: [
    ProductPicture(kind, size: 64),
    Expanded(child: Field(label, text[kind]!, hint: 'For example $example', keyboard: TextInputType.number, maxLength: 5)),
  ]);

  /// Null when a price is not a whole number of rupees, or when there is none.
  Json? read({required bool water, required bool milk}) {
    final out = <String, int?>{};
    for (final e in text.entries) {
      final t = e.value.text.trim(), sold = e.key == 'milk' ? milk : water;
      if (!sold || t.isEmpty) {
        out[e.key] = null;
        continue;
      }
      final n = int.tryParse(t);
      if (n == null || n < 1 || n > 10000) return null;
      out[e.key] = n * 100;
    }
    final missing = (water && out['jar_plain'] == null && out['jar_tap'] == null) || (milk && out['milk'] == null);
    return missing || !(water || milk) ? null : out;
  }
}

class SellsPicker extends StatelessWidget {
  const SellsPicker({super.key, required this.water, required this.milk, required this.onChanged});
  final bool water, milk;
  final void Function(bool water, bool milk) onChanged;

  @override
  Widget build(BuildContext context) => Row(spacing: 10, children: [
    for (final (name, w, m) in const [('Water', true, false), ('Milk', false, true), ('Both', true, true)])
      Expanded(child: Choice.text(name, on: water == w && milk == m, onTap: () => onChanged(w, m))),
  ]);
}

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key, required this.api, required this.onDone});
  final Api api;
  final Future<void> Function() onDone;

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final name = TextEditingController(), prices = PriceFields();
  bool water = false, milk = false;

  @override
  void dispose() {
    name.dispose();
    prices.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (name.text.trim().isEmpty) return say(context, 'Write your shop name.');
    if (!water && !milk) return say(context, 'Choose water, milk or both.');
    final p = prices.read(water: water, milk: milk);
    if (p == null) return say(context, 'Write your price in whole rupees.');
    await widget.api.post('/v/register', {'name': name.text.trim(), 'prices': p});
    await widget.onDone();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: PageBody(padding: 24, gap: 18, children: [
      Text('Your shop', style: heading(30)),
      Field('Shop name', name, hint: 'For example Shiv Water', caps: TextCapitalization.words, maxLength: 60),
      Text('What do you deliver?', style: heading(22)),
      SellsPicker(water: water, milk: milk, onChanged: (w, m) => setState(() {
        water = w;
        milk = m;
      })),
      ...prices.fields(water: water, milk: milk),
      if (water) Text('If you have only one type of jar, leave the other empty.', style: body(15, color: muted)),
      ActionButton('Create my shop', save),
    ])),
  );
}
