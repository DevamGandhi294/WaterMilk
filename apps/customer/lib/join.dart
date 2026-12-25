import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:novito_core/novito_core.dart';

import 'address.dart';
import 'home.dart';
import 'plan.dart';

/// Moves on to the first thing that is still missing: address, then what and when, then home.
Future<void> goOn(BuildContext context, Api api, {String? joinCode}) async {
  int? joined;
  if (joinCode != null) {
    joined = (await api.post('/c/join', {'code': joinCode}))['accountId'] as int;
    // Drops "?v=CODE" from the address bar, so a refresh opens the home page.
    if (kIsWeb) await SystemNavigator.routeInformationUpdated(uri: Uri(path: '/'), replace: true);
  }
  final me = Me(await api.get('/c/me'));
  if (!context.mounted) return;
  void replace(Widget page) => Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => page), (_) => false);
  final account = me.accounts.where((a) => a.id == joined).firstOrNull;
  void next(BuildContext c) {
    final to = account != null && account.plan.isEmpty ? PlanPage(api: api, account: account, first: true) : HomeShell(api: api, tab: me.active.isEmpty ? 3 : 0);
    Navigator.pushAndRemoveUntil(c, MaterialPageRoute(builder: (_) => to), (_) => false);
  }

  if (me.address == null) {
    replace(AddressPage(api: api, me: me, onSaved: next));
  } else {
    next(context);
  }
}

class JoinPage extends StatefulWidget {
  const JoinPage({super.key, required this.api, this.code});
  final Api api;
  final String? code;

  @override
  State<JoinPage> createState() => _JoinPageState();
}

class _JoinPageState extends State<JoinPage> {
  final typed = TextEditingController();
  VendorCard? vendor;
  bool looking = false;

  @override
  void initState() {
    super.initState();
    if (widget.code != null) {
      looking = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => find(widget.code!));
    }
  }

  @override
  void dispose() {
    typed.dispose();
    super.dispose();
  }

  Future<void> find(String text) async {
    final code = vendorCode(text);
    if (code == null) {
      say(context, 'A vendor code looks like SHIV24.');
    } else {
      await attempt(context, () async {
        final v = VendorCard(await widget.api.get('/public/vendors/$code'));
        if (mounted) setState(() => vendor = v);
      });
    }
    if (mounted) setState(() => looking = false);
  }

  Future<void> scan() async {
    final text = await open<String>(context, const ScanPage());
    if (text != null && mounted) await find(text);
  }

  Future<void> join() async {
    if (widget.api.loggedIn) return goOn(context, widget.api, joinCode: vendor!.code);
    await open(context, LoginPage(api: widget.api, vendor: vendor));
  }

  @override
  Widget build(BuildContext context) {
    final v = vendor, canClose = Navigator.canPop(context);
    return Scaffold(
      body: Column(children: [
        Container(
          width: double.infinity, color: blue,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
              child: Row(children: [
                if (canClose) IconButton(tooltip: 'Back', color: Colors.white, icon: const Icon(Icons.arrow_back), onPressed: () => Navigator.pop(context)) else const NovitoLogo(size: 44),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Join your vendor', style: heading(28, Colors.white)),
                  Text('Water and milk, with hisab every day', style: body(16, color: Colors.white)),
                ])),
              ]),
            ),
          ),
        ),
        Expanded(
          child: looking
              ? const Center(child: CircularProgressIndicator())
              : v != null
              ? PageBody(children: [
                  Center(child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    if (v.prices.water) const ProductPicture('jar_tap', size: 150),
                    if (v.prices.milk) const ProductPicture('milk', size: 110),
                  ])),
                  Text('Vendor found', textAlign: TextAlign.center, style: body(17, weight: FontWeight.w600, color: deep)),
                  Text(v.name, textAlign: TextAlign.center, style: heading(34)),
                  Text('${v.prices.sells}, ${v.window}', textAlign: TextAlign.center, style: body(17, color: muted)),
                  ActionButton('Yes, join', join),
                  ActionButton('Not this vendor', () async => setState(() => vendor = null), look: Look.line),
                ])
              : PageBody(children: [
                  Panel(
                    color: ink, border: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Column(spacing: 14, children: [
                        const Icon(Icons.photo_camera_outlined, color: Colors.white, size: 44),
                        Text('Point your camera at the vendor\'s QR code', textAlign: TextAlign.center, style: body(19, weight: FontWeight.w600, color: Colors.white)),
                        FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: deep), onPressed: scan, child: const Text('Scan QR code')),
                      ]),
                    ),
                  ),
                  Row(children: [const Expanded(child: Divider()), Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text('or', style: body(17, color: muted))), const Expanded(child: Divider())]),
                  Field('Type the vendor code', typed, hint: 'For example SHIV24', caps: TextCapitalization.characters, maxLength: 12),
                  ActionButton('Use this code', () => find(typed.text)),
                  if (!widget.api.loggedIn) ActionButton('I don\'t have a code, or I already joined', () async => open(context, LoginPage(api: widget.api)), look: Look.line),
                ]),
        ),
      ]),
    );
  }
}

class LoginPage extends StatelessWidget {
  const LoginPage({super.key, required this.api, this.vendor});
  final Api api;
  final VendorCard? vendor;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(vendor == null ? 'Log in' : 'Join ${vendor!.name}')),
    body: PageBody(padding: 24, children: [PhoneLogin(api: api, onDone: () => goOn(context, api, joinCode: vendor?.code))]),
  );
}

class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  bool done = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(title: const Text('Scan QR code')),
    body: MobileScanner(
      errorBuilder: (_, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('The camera did not open. Allow the camera, or go back and type the vendor code.', textAlign: TextAlign.center, style: body(18, color: Colors.white)),
        ),
      ),
      onDetect: (found) {
        final text = found.barcodes.map((b) => b.rawValue).whereType<String>().where((t) => vendorCode(t) != null).firstOrNull;
        if (text == null || done) return;
        done = true;
        Navigator.pop(context, text);
      },
    ),
  );
}
