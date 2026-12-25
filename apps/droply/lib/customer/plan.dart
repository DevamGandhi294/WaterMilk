import 'package:droply_core/droply_core.dart';

import 'home.dart';

/// The customer chooses what comes and on which days.
class PlanPage extends StatefulWidget {
  const PlanPage({super.key, required this.api, required this.account, this.first = false});
  final Api api;
  final Account account;
  final bool first;

  @override
  State<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<PlanPage> {
  final lines = <String, PlanLine>{};
  late bool sometimes = !widget.first && widget.account.plan.isEmpty;
  Prices get prices => widget.account.vendor.prices;

  @override
  void initState() {
    super.initState();
    for (final p in widget.account.plan) {
      if (prices[p.kind] != null) lines[p.kind] = p;
    }
  }

  Future<void> save() async {
    final items = sometimes ? const <PlanLine>[] : lines.values.toList();
    if (!sometimes && items.isEmpty) return say(context, 'Choose what you need, or press "Not sure".');
    if (items.any((l) => l.freq == 'weekdays' && l.weekdays == 0)) return say(context, 'Tap at least one day.');
    final from = (await widget.api.put('/c/accounts/${widget.account.id}/plan', {'items': items}))['from'] as String;
    if (!mounted) return;
    say(context, items.isEmpty ? 'Saved. Order whenever you need.' : 'Saved. It starts from ${dayText(from)}.');
    if (widget.first) {
      Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => HomeShell(api: widget.api)), (_) => false);
    } else {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.account.vendor.name)),
    body: PageBody(children: [
      Text('How do you take it?', style: heading(25)),
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
          Expanded(child: Choice.text('Regular', sub: 'Comes by itself on your days', on: !sometimes, onTap: () => setState(() => sometimes = false))),
          Expanded(child: Choice.text('Not sure', sub: 'I\'ll order when I need', on: sometimes, onTap: () => setState(() => sometimes = true))),
        ]),
      ),
      if (!sometimes) Text('What should come, and when?', style: heading(21)),
      if (!sometimes)
        for (final kind in prices.kinds)
          PlanCard(kind: kind, price: prices[kind]!, line: lines[kind], onChanged: (l) => setState(() => l == null ? lines.remove(kind) : lines[kind] = l)),
      Text(
        sometimes ? 'Nothing comes by itself. When you need water or milk, open Home and press Yes for tomorrow.' : 'Need extra one day? Just ask on Home. You don\'t change this page.',
        style: body(16, color: muted)),
      ActionButton('Save', save),
    ]),
  );
}
