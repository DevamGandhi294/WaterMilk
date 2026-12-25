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
  late final name = TextEditingController(text: widget.me.name), address = TextEditingController(text: widget.me.address), pin = TextEditingController(text: widget.me.pincode);
  late Place? place = switch ((widget.me.lat, widget.me.lng)) {(final lat?, final lng?) => (lat: lat, lng: lng), _ => null};

  @override
  void dispose() {
    name.dispose();
    address.dispose();
    pin.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (name.text.trim().isEmpty || address.text.trim().isEmpty) return say(context, 'Fill in your name and address.');
    if (!RegExp(r'^[1-9]\d{5}$').hasMatch(pin.text.trim())) return say(context, 'Enter your 6-digit PIN code.');
    await widget.api.put('/c/me', {'name': name.text.trim(), 'address': address.text.trim(), 'pincode': pin.text.trim(), 'lat': place?.lat, 'lng': place?.lng});
    if (mounted) widget.onSaved(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Your home')),
    body: PageBody(padding: 24, gap: 18, children: [
      Text('Where should it come?', style: heading(28)),
      Field('Name', name, hint: 'Your name', caps: TextCapitalization.words, maxLength: 80),
      Field('House and street', address, hint: 'For example 12 Shanti Nagar', caps: TextCapitalization.words, maxLength: 200),
      Field('PIN code', pin, hint: 'For example 380015', keyboard: TextInputType.number, maxLength: 6, autofill: const [AutofillHints.postalCode]),
      PlacePicker(button: 'Use my location', place: place, onChanged: (p) => setState(() => place = p)),
      ActionButton('Save', save),
    ]),
  );
}
