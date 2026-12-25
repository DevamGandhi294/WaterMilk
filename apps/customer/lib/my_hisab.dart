import 'package:novito_core/novito_core.dart';

import 'home.dart';
import 'pay.dart';
import 'plan.dart';

class MyHisab extends StatefulWidget {
  const MyHisab({super.key, required this.shell, required this.me, required this.account});
  final HomeShellState shell;
  final Me me;
  final Account account;

  @override
  State<MyHisab> createState() => _MyHisabState();
}

class _MyHisabState extends State<MyHisab> {
  late String month = widget.me.date.substring(0, 7);
  String? selected;
  Hisab? hisab;
  String? failed;
  Api get api => widget.shell.widget.api;
  Account get a => widget.account;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final asked = month;
    try {
      final h = Hisab(await api.get('/c/accounts/${a.id}/hisab?month=$asked'));
      if (mounted && asked == month) {
        setState(() {
          hisab = h;
          failed = null;
        });
      }
    } on ApiError catch (e) {
      if (mounted) setState(() => failed = e.text);
    }
  }

  Future<void> skip(HisabDay d, bool on) async {
    await api.post('/c/accounts/${a.id}/skip', {'date': d.date, 'on': on});
    await load();
  }

  Future<void> stop() async {
    if (!await confirm(context, 'Stop ${a.vendor.name}?', 'Nothing more will come. Your old hisab stays here, and you can join again any time.', 'Yes, stop')) return;
    await api.post('/c/accounts/${a.id}/stop');
    await widget.shell.reload();
  }

  @override
  Widget build(BuildContext context) {
    final h = hisab?.month == month ? hisab : null;
    final day = h?.days.where((d) => d.date == selected).firstOrNull;
    final canSkip = day != null && h!.skipFrom != null && day.date.compareTo(h.skipFrom!) >= 0 && (day.state == 'coming' || day.state == 'skipped');
    final claimed = [for (final p in hisab?.payments ?? const <Payment>[]) if (!p.confirmed) p.amount].fold(0, (s, n) => s + n);
    final balance = (hisab?.balance ?? a.balance) - claimed;
    return PageBody(padding: 16, children: [
      SplitRow(
        Text('My hisab', style: heading(26)),
        a.active
            ? ActionButton('Change plan', () async {
                if (await open<bool>(context, PlanPage(api: api, account: a)) != true) return;
                await Future.wait([load(), widget.shell.reload()]);
              }, look: Look.soft, small: true)
            : const Tag.warn('Stopped'),
      ),
      if (widget.me.accounts.length > 1) AccountPicker(accounts: widget.me.accounts, selected: a.id, onPick: (id) => widget.shell.show(1, id)) else Text(a.vendor.name, style: body(17, color: muted)),
      MonthPicker(month: month, last: moveMonth(widget.me.date.substring(0, 7), 1), onChanged: (m) {
        setState(() {
          month = m;
          selected = null;
        });
        load();
      }),
      if (h == null)
        SizedBox(height: 300, child: Center(child: failed == null ? const CircularProgressIndicator() : ActionButton('$failed\nTry again', load, look: Look.line)))
      else ...[
        HisabCalendar(hisab: h, selected: selected, onTap: (d) => setState(() => selected = d.date)),
        Panel(
          color: tint, border: false,
          child: day == null
              ? Text(a.active ? 'Tap any day to see it, or to skip a coming day.' : 'Tap any day to see it.', style: body(16, weight: FontWeight.w600, color: deep))
              : SplitRow(
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(dayText(day.date), style: body(17, weight: FontWeight.w700)), Text(HisabCalendar.stateText(day), style: body(16, color: deep))]),
                  canSkip
                      ? ActionButton(day.state == 'skipped' ? 'Undo skip' : 'Skip', () => skip(day, day.state != 'skipped'), key: ValueKey(day.state), small: true, look: Look.line)
                      : const SizedBox(),
                ),
        ),
        HisabTotals(h),
      ],
      if (balance > 0) ActionButton('Pay ${rupees(balance)}', () async {
        if (await pay(context, api, a, balance)) await Future.wait([load(), widget.shell.reload()]);
      }),
      if ((hisab?.jars ?? 0) > 0) Text('Jars at your home: ${hisab!.jars}', style: body(17)),
      if (a.vendor.phone != null)
        Row(spacing: 10, children: [
          Expanded(child: ActionButton('Call vendor', () async => call(a.vendor.phone!), look: Look.line, small: true, icon: Icons.call_outlined)),
          Expanded(child: ActionButton('WhatsApp', () async => whatsApp(a.vendor.phone!, 'Hello, I am ${widget.me.name}.'), look: Look.line, small: true)),
        ]),
      if (a.active) TextButton(onPressed: () => attempt(context, stop), child: Text('Stop this vendor', style: body(16, weight: FontWeight.w600, color: orange))),
    ]);
  }
}
