import 'package:novito_core/novito_core.dart';

/// Pay the vendor directly. The vendor confirms, and only then the amount goes down.
Future<bool> pay(BuildContext context, Api api, Account a, int balance) async =>
    await sheet<bool>(context, [_PaySheet(api: api, a: a, balance: balance)]) ?? false;

class _PaySheet extends StatefulWidget {
  const _PaySheet({required this.api, required this.a, required this.balance});
  final Api api;
  final Account a;
  final int balance;

  @override
  State<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends State<_PaySheet> {
  late final amount = TextEditingController(text: plainRupees(widget.balance));
  final key = newKey();
  bool opened = false;

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  int? read() {
    final p = paiseFrom(amount.text);
    if (p == null) say(context, 'Enter an amount in rupees.');
    return p;
  }

  Future<void> upi() async {
    final p = read();
    if (p == null) return;
    final ok = await payUpi(upiId: widget.a.vendor.upiId!, name: widget.a.vendor.name, paise: p);
    if (!mounted) return;
    if (!ok) say(context, 'No UPI app opened. Pay to ${widget.a.vendor.upiId} in your UPI app, then press "I have paid".');
    setState(() => opened = true);
  }

  Future<void> claim(String method) async {
    final p = read();
    if (p == null) return;
    await widget.api.post('/c/accounts/${widget.a.id}/payments', {'key': key, 'amount': p, 'method': method});
    if (!mounted) return;
    say(context, 'Sent to ${widget.a.vendor.name}. It is counted after they confirm.');
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, spacing: 14, children: [
    Text('Pay ${widget.a.vendor.name}', style: heading(26)),
    Field('Amount in rupees', amount, keyboard: const TextInputType.numberWithOptions(decimal: true)),
    if (widget.a.vendor.upiId != null) ...[
      ActionButton('Pay by UPI', upi, look: opened ? Look.soft : Look.main),
      if (opened) ActionButton('I have paid', () => claim('upi')),
    ],
    ActionButton('I gave cash', () => claim('cash'), look: Look.line),
    Text('The money goes straight to your vendor.', textAlign: TextAlign.center, style: body(15, color: muted)),
  ]);
}
