import 'package:droply_core/droply_core.dart';
import 'package:url_launcher/url_launcher.dart';

import '../roles.dart';
import 'address.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key, required this.api, required this.me});
  final Api api;
  final Me me;

  Future<void> remove(BuildContext context) async {
    if (!await confirm(context, 'Delete your account?', 'Your name, number and address are removed, and deliveries stop. This can\'t be undone. Your vendors keep the old amounts, without your name.', 'Yes, delete')) return;
    await api.deleteAccount();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('My account')),
    body: PageBody(children: [
      Text(me.name ?? '', style: heading(28)),
      Text('${me.address ?? 'No address yet'}\n${me.j['phone']}', style: body(18)),
      ActionButton('Change name or address', () async {
        await open(context, AddressPage(api: api, me: me, onSaved: (c) => Navigator.of(c)..pop()..pop()));
      }, look: Look.soft),
      ActionButton('Privacy', () async => launchUrl(Uri.parse('$webUrl/privacy.html')), look: Look.line),
      if (Roles.of(context) case final roles?) ActionButton('Open as vendor', () => roles.open('vendor'), look: Look.line),
      ActionButton('Log out', api.logout, look: Look.line),
      const SizedBox(height: 20),
      TextButton(onPressed: () => attempt(context, () => remove(context)), child: Text('Delete my account', style: body(16, weight: FontWeight.w600, color: orange))),
    ]),
  );
}
