import 'package:droply_core/droply_core.dart';

import 'customers.dart';

extension type Person(Json j) {
  int get id => j['id'] as int;
  String get name => j['name'] as String;
  String get phone => j['phone'] as String;
  int get customers => j['customers'] as int;
  int get doneToday => j['doneToday'] as int;
}

/// The people who deliver for the shop.
class PeoplePage extends StatelessWidget {
  const PeoplePage({super.key, required this.api, required this.shopName});
  final Api api;
  final String shopName;

  Future<void> sendLink(String name, String phone) =>
      whatsApp(phone, 'Hello $name, open this link to see your deliveries for $shopName. Log in with this number.\n$deliveryLink');

  Future<void> remove(BuildContext context, Person p) async {
    if (await confirm(context, 'Remove ${p.name}?', '${p.name} can no longer see your deliveries.', 'Yes, remove')) await api.delete('/v/people/${p.id}');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: page,
    appBar: AppBar(title: const Text('Delivery people')),
    body: Loader<List<Person>>(
      load: () async => [for (final p in (await api.get('/v/people'))['people'] as List) Person(p as Json)],
      builder: (context, people, reload) => PageBody(padding: 16, children: [
        Text('They see only the deliveries. Never prices, hisab or money.', style: body(17, color: muted)),
        for (final p in people)
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
              Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.name, style: body(20, weight: FontWeight.w700)),
                  Text('${p.phone}\nDone today: ${p.doneToday}', style: body(16, color: muted)),
                ])),
                IconButton(tooltip: 'Remove ${p.name}', color: orange, icon: const Icon(Icons.delete_outline, size: 28), onPressed: () => attempt(context, () async {
                  await remove(context, p);
                  await reload();
                })),
              ]),
              Row(spacing: 10, children: [
                Expanded(child: ActionButton('Customers: ${p.customers}', () async {
                  await open(context, PersonCustomersPage(api: api, person: p));
                  await reload();
                }, look: Look.soft, small: true)),
                Expanded(child: ActionButton('Send link', () => sendLink(p.name, p.phone), look: Look.line, small: true)),
              ]),
            ]),
          ),
        ActionButton('Add delivery person', () async {
          final added = await open<({String name, String phone})>(context, AddPersonPage(api: api));
          if (added == null) return;
          await reload();
          if (!context.mounted) return;
          await sheet<void>(context, [
            Text('${added.name} is added', style: heading(26)),
            Text('Send the link on WhatsApp. ${added.name} logs in with ${added.phone}.', style: body(17)),
            ActionButton('Send link', () => sendLink(added.name, added.phone)),
          ]);
        }, icon: Icons.add),
      ]),
    ),
  );
}

class AddPersonPage extends StatefulWidget {
  const AddPersonPage({super.key, required this.api});
  final Api api;

  @override
  State<AddPersonPage> createState() => _AddPersonPageState();
}

class _AddPersonPageState extends State<AddPersonPage> {
  final name = TextEditingController(), phone = TextEditingController();

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Add delivery person')),
    body: PageBody(gap: 18, children: [
      Field('Name', name, caps: TextCapitalization.words, maxLength: 60),
      Field('Mobile number', phone, hint: '10-digit number', keyboard: TextInputType.phone, maxLength: 20),
      ActionButton('Add', () async {
        final n = name.text.trim(), ten = mobile(phone.text);
        if (n.isEmpty) return say(context, 'Write the name.');
        if (ten == null) return say(context, 'Enter a 10-digit mobile number.');
        await widget.api.post('/v/people', {'name': n, 'phone': ten});
        if (context.mounted) Navigator.pop(context, (name: n, phone: ten));
      }),
    ]),
  );
}

/// Chooses which customers one person delivers to.
class PersonCustomersPage extends StatelessWidget {
  const PersonCustomersPage({super.key, required this.api, required this.person});
  final Api api;
  final Person person;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: page,
    appBar: AppBar(title: Text('${person.name}\'s customers')),
    body: Loader<List<Customer>>(
      load: () async => [for (final c in (await api.get('/v/customers'))['customers'] as List) if (Customer(c as Json).active) Customer(c)],
      builder: (context, all, reload) => PageBody(padding: 16, children: [
        Text('Tap the customers ${person.name} delivers to. Customers you give to nobody are seen by everyone.', style: body(17, color: muted)),
        if (all.isEmpty) Text('No customers yet.', style: body(17)),
        for (final c in all)
          Choice(
            on: c.personId == person.id,
            onTap: () => attempt(context, () async {
              await api.put('/v/customers/${c.id}/person', {'personId': c.personId == person.id ? null : person.id});
              await reload();
            }),
            child: Row(children: [
              Icon(c.personId == person.id ? Icons.check_circle : Icons.circle_outlined, color: blue, size: 28), const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.name, style: body(18, weight: FontWeight.w700)),
                if (c.address.isNotEmpty) Text(c.address, style: body(15, color: muted)),
                if (c.person != null && c.personId != person.id) Text('Now with ${c.person}', style: body(15, color: orange)),
              ])),
            ]),
          ),
      ]),
    ),
  );
}
