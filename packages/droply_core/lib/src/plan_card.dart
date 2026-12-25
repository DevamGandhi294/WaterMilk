import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'models.dart';
import 'pictures.dart';
import 'theme.dart';
import 'widgets.dart';

/// Quantity and days for one product. A null line means it does not come by itself.
class PlanCard extends StatelessWidget {
  const PlanCard({super.key, required this.kind, required this.price, required this.line, required this.onChanged});
  final String kind;
  final int price;
  final PlanLine? line;
  final ValueChanged<PlanLine?> onChanged;

  PlanLine make({int? qty, String? freq, int? weekdays}) => PlanLine({
    'kind': kind, 'qty': qty ?? line?.qty ?? 1, 'freq': freq ?? line?.freq ?? 'daily', 'weekdays': weekdays ?? line?.weekdays ?? 0,
  });

  @override
  Widget build(BuildContext context) {
    final l = line;
    return Panel(
      color: l == null ? Colors.white : tint,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
        Row(children: [
          ProductPicture(kind, size: 70),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(productName(kind), style: body(18, weight: FontWeight.w700)),
            Text('${rupees(price)}${kind == 'milk' ? ' a litre' : ''}', style: body(16, color: muted)),
          ])),
          CountPicker(
            what: productName(kind), value: l?.qty ?? 0, text: l == null ? '0' : quantity(kind, l.qty),
            onChanged: (n) => onChanged(n == 0 ? null : make(qty: l == null && kind == 'milk' ? 2 : n)),
          ),
        ]),
        if (l != null) ...[
          Row(spacing: 8, children: [
            for (final (f, name) in const [('daily', 'Every day'), ('alternate', 'Alternate days'), ('weekdays', 'Some days')])
              Expanded(child: Choice.text(name, on: l.freq == f, padding: 6, onTap: () => onChanged(make(freq: f, weekdays: f == 'weekdays' ? l.weekdays : 0)))),
          ]),
          if (l.freq == 'weekdays')
            Row(spacing: 4, children: [
              for (var i = 0; i < 7; i++)
                Expanded(child: Choice.text(weekdayShort[i], on: l.weekdays >> i & 1 == 1, padding: 2, onTap: () => onChanged(make(weekdays: l.weekdays ^ 1 << i)))),
            ]),
        ],
      ]),
    );
  }
}
