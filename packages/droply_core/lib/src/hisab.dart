import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets.dart';

class MonthPicker extends StatelessWidget {
  const MonthPicker({super.key, required this.month, required this.last, required this.onChanged});
  final String month, last;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Row(children: [
    IconButton(tooltip: 'Month before', icon: const Icon(Icons.chevron_left, size: 30), onPressed: () => onChanged(moveMonth(month, -1))),
    Expanded(child: Text(monthText(month), textAlign: TextAlign.center, style: heading(22))),
    IconButton(tooltip: 'Next month', icon: const Icon(Icons.chevron_right, size: 30), onPressed: month.compareTo(last) < 0 ? () => onChanged(moveMonth(month, 1)) : null),
  ]);
}

/// One box for each day of the month. Tapping a day shows what came.
class HisabCalendar extends StatelessWidget {
  const HisabCalendar({super.key, required this.hisab, required this.selected, required this.onTap});
  final Hisab hisab;
  final String? selected;
  final ValueChanged<HisabDay> onTap;

  static String stateText(HisabDay d) => switch (d.state) {
    'delivered' => d.items.where((i) => i.delivered).map((i) => '${i.text}, ${rupees(i.amount)}, ${i.at}').join('\n'),
    'missed' => 'Not delivered, not charged',
    'coming' => 'Coming: ${itemsText(d.coming)}',
    'skipped' => 'Skipped, not charged',
    'holiday' => 'Vendor holiday, not charged',
    _ => 'No delivery',
  };

  String small(HisabDay d) {
    if (d.state == 'missed') return 'missed';
    if (d.state == 'skipped') return 'skip';
    if (d.state == 'holiday') return 'closed';
    if (d.state != 'delivered') return '';
    final given = d.items.where((i) => i.delivered && i.kind != 'fee').toList();
    if (given.length != 1) return '${given.length} items';
    final i = given.single;
    return i.kind == 'milk' ? '${i.qty.isEven ? i.qty ~/ 2 : i.qty / 2} L' : quantity(i.kind, i.qty);
  }

  @override
  Widget build(BuildContext context) {
    final days = hisab.days;
    final pad = parseDay(days.first.date).weekday - 1;
    return Column(children: [
      Row(children: [for (final w in weekdayShort) Expanded(child: Text(w, textAlign: TextAlign.center, style: body(14, weight: FontWeight.w600, color: muted)))]),
      const SizedBox(height: 4),
      GridView.builder(
        shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), itemCount: pad + days.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, mainAxisExtent: 48, crossAxisSpacing: 4, mainAxisSpacing: 4),
        itemBuilder: (_, n) {
          if (n < pad) return const SizedBox();
          final d = days[n - pad];
          final (back, text, edge) = switch (d.state) {
            'delivered' => (blue, Colors.white, blue),
            'coming' => (Colors.white, deep, blue),
            'missed' || 'skipped' || 'holiday' => (orangeTint, orange, orangeTint),
            _ => (Colors.white, muted, Colors.white),
          };
          return Semantics(
            button: true, label: '${dayText(d.date)}: ${stateText(d)}', excludeSemantics: true,
            child: Material(
              color: back,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11), side: BorderSide(color: selected == d.date ? ink : edge, width: 2)),
              child: InkWell(
                borderRadius: BorderRadius.circular(11), onTap: () => onTap(d),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text('${n - pad + 1}', style: body(16, weight: FontWeight.w700, color: text).copyWith(height: 1.1)),
                    if (small(d).isNotEmpty) Text(small(d), style: body(12, weight: FontWeight.w600, color: text).copyWith(height: 1.1)),
                  ]),
                ),
              ),
            ),
          );
        },
      ),
    ]);
  }
}

/// The sums under the calendar: what came, what was paid, what is left.
class HisabTotals extends StatelessWidget {
  const HisabTotals(this.h, {super.key});
  final Hisab h;

  @override
  Widget build(BuildContext context) {
    Widget row(String a, String b, {bool strong = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: SplitRow(Text(a, style: body(17)), Text(b, style: body(17, weight: strong ? FontWeight.w700 : FontWeight.w600))),
    );
    return Column(children: [
      if (h.previous != 0) row(h.previous > 0 ? 'Left from before' : 'Advance from before', rupees(h.previous)),
      for (final l in h.lines)
        row(l.kind == 'fee' ? 'Immediate delivery × ${l.qty}' : l.kind == 'milk' ? '${quantity(l.kind, l.qty)} milk × ${rupees(l.price)}' : '${l.text} × ${rupees(l.price)}', rupees(l.amount)),
      for (final p in h.payments)
        row('Paid by ${p.method}, ${dayText(p.date)}${p.confirmed ? '' : ' (vendor will confirm)'}', p.confirmed ? '-${rupees(p.amount)}' : rupees(p.amount)),
      const Divider(color: ink, thickness: 1.5),
      SplitRow(Text(h.toPay < 0 ? 'Advance paid' : 'To pay', style: body(20, weight: FontWeight.w700)), Text(rupees(h.toPay.abs()), style: heading(32))),
    ]);
  }
}
