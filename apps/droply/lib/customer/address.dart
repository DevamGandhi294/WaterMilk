import 'package:droply_core/droply_core.dart';

class AddressPage extends StatefulWidget {
  const AddressPage({super.key, required this.api, required this.me, required this.onSaved});
  final Api api;
  final Me me;
  final void Function(BuildContext context) onSaved;

  @override
  State<AddressPage> createState() => _AddressPageState();
}

class _AddressPageState extends State<AddressPage> {
  late final name = TextEditingController(text: widget.me.name), address = TextEditingController(text: widget.me.address);
  late double? lat = widget.me.lat, lng = widget.me.lng;

  @override
  void dispose() {
    name.dispose();
    address.dispose();
    super.dispose();
  }

  Future<void> locate() async {
    final at = await whereAmI();
    if (!mounted) return;
    if (at == null) return say(context, 'Location is not allowed. You can still save the address.');
    setState(() {
      lat = at.lat;
      lng = at.lng;
    });
  }

  Future<void> save() async {
    if (name.text.trim().isEmpty || address.text.trim().isEmpty) return say(context, 'Fill in your name and address.');
    await widget.api.put('/c/me', {'name': name.text.trim(), 'address': address.text.trim(), 'lat': lat, 'lng': lng});
    if (mounted) widget.onSaved(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Your home')),
    body: PageBody(padding: 24, gap: 18, children: [
      Text('Where should it come?', style: heading(28)),
      Field('Name', name, hint: 'Your name', caps: TextCapitalization.words, maxLength: 80),
      Field('House and street', address, hint: 'For example 12 Shanti Nagar', caps: TextCapitalization.words, maxLength: 200),
      ActionButton(lat == null ? 'Use my location' : 'Location added', locate, look: Look.soft, icon: lat == null ? Icons.place_outlined : Icons.check),
      Text('Press this when you are at home. It helps the vendor find you.', style: body(15, color: muted)),
      ActionButton('Save', save),
    ]),
  );
}
