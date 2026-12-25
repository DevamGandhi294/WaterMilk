import 'package:novito_core/novito_core.dart';

import 'register.dart';

/// Records money the vendor already has in hand.
Future<bool> gotMoney(BuildContext context, Api api, int accountId, String name, int balance) async =>
    await sheet<bool>(context, [_GotMoney(api: api, accountId: accountId, name: name, balance: balance)]) ?? false;

class _GotMoney extends StatefulWidget {
  const _GotMoney({required this.api, required this.accountId, required this.name, required this.balance});
  final Api api;
  final int accountId, balance;
  final String name;

  @override
  State<_GotMoney> createState() => _GotMoneyState();
}

class _GotMoneyState extends State<_GotMoney> {
  late final amount = TextEditingController(text: widget.balance > 0 ? plainRupees(widget.balance) : '');
  final key = newKey();

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  Future<void> save(String method) async {
    final p = paiseFrom(amount.text);
    if (p == null) return say(context, 'Enter an amount in rupees.');
    await widget.api.post('/v/payments', {'accountId': widget.accountId, 'key': key, 'amount': p, 'method': method});
    if (!mounted) return;
    say(context, '${rupees(p)} from ${widget.name} is saved.');
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [
    Text('Money from ${widget.name}', style: heading(26)),
    Field('Amount in rupees', amount, keyboard: const TextInputType.numberWithOptions(decimal: true)),
    ActionButton('Got cash', () => save('cash')),
    ActionButton('Got it by UPI', () => save('upi'), look: Look.line),
  ]);
}

class MoneyTab extends StatelessWidget {
  const MoneyTab({super.key, required this.api, required this.shop});
  final Api api;
  final Shop shop;

  @override
  Widget build(BuildContext context) => Loader<Json>(
    load: () => api.get('/v/money'),
    builder: (context, m, reload) {
      final due = (m['due'] as List).cast<Json>(), claims = (m['claims'] as List).cast<Json>();
      Future<void> answer(Json c, bool got) async {
        await api.post('/v/payments/${c['id']}/answer', {'got': got});
        await reload();
      }

      return PageBody(padding: 16, children: [
        Panel(
          color: blue, border: false,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Money to get', style: body(16, color: Colors.white)),
            Text(rupees(m['total'] as int), style: heading(40, Colors.white)),
            Text('Got this month: ${rupees(m['received'] as int)}', style: body(16, color: Colors.white)),
          ]),
        ),
        if (claims.isNotEmpty) Text('Did you get this money?', style: heading(22)),
        for (final c in claims)
          Panel(
            key: ValueKey('claim${c['id']}'),
            color: tint,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
              SplitRow(
                Text('${c['name'] ?? 'Customer'}\n${c['method'] == 'upi' ? 'UPI' : 'Cash'}, ${dayText(c['date'] as String)}', style: body(17, weight: FontWeight.w600)),
                Text(rupees(c['amount'] as int), style: heading(26)),
              ),
              Row(spacing: 10, children: [
                Expanded(child: ActionButton('Yes, got it', () => answer(c, true), small: true)),
                Expanded(child: ActionButton('No', () => answer(c, false), look: Look.line, small: true)),
              ]),
            ]),
          ),
        if (due.isEmpty) Text('Nobody has to pay now.', style: body(17, color: muted)) else Text('Who has to pay', style: heading(22)),
        for (final d in due)
          Panel(
            key: ValueKey('due${d['accountId']}'),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
              SplitRow(Text(d['name'] as String? ?? 'Customer', style: body(18, weight: FontWeight.w700)), Text(rupees(d['balance'] as int), style: heading(24))),
              Row(spacing: 10, children: [
                Expanded(child: ActionButton('Got money', () async {
                  if (await gotMoney(context, api, d['accountId'] as int, d['name'] as String? ?? 'customer', d['balance'] as int)) await reload();
                }, small: true)),
                if (d['phone'] != null)
                  Expanded(child: ActionButton('Remind', () async => whatsApp(
                    d['phone'] as String, 'Hello ${d['name'] ?? ''}, ${rupees(d['balance'] as int)} is left to pay to ${shop.name}. See your hisab: $webUrl'), look: Look.line, small: true)),
              ]),
            ]),
          ),
      ]);
    },
  );
}
