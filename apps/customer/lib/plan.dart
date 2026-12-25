import 'package:novito_core/novito_core.dart';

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
  Prices get prices => widget.account.vendor.prices;

  @override
  void initState() {
    super.initState();
    for (final p in widget.account.plan) {
      if (prices[p.kind] != null) lines[p.kind] = p;
    }
  }

  Future<void> save() async {
    if (lines.values.any((l) => l.freq == 'weekdays' && l.weekdays == 0)) return say(context, 'Tap at least one day.');
    final from = (await widget.api.put('/c/accounts/${widget.account.id}/plan', {'items': lines.values.toList()}))['from'] as String;
    if (!mounted) return;
    say(context, lines.isEmpty ? 'Saved. Order whenever you need.' : 'Saved. It starts from ${dayText(from)}.');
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
      Text('What should come, and when?', style: heading(25)),
      for (final kind in prices.kinds)
        PlanCard(kind: kind, price: prices[kind]!, line: lines[kind], onChanged: (l) => setState(() => l == null ? lines.remove(kind) : lines[kind] = l)),
      if (lines.isEmpty) Text('Nothing chosen: nothing comes by itself, and you order when you need.', style: body(16, color: muted)),
      ActionButton(lines.isEmpty ? 'Only when I order' : 'Save', save),
    ]),
  );
}
