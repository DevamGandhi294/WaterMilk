import 'package:droply_core/droply_core.dart';

extension type Stop(Json j) {
  int get accountId => j['accountId'] as int;
  int? get orderId => j['orderId'] as int?;
  String get name => j['name'] as String? ?? 'Customer';
  String get address => j['address'] as String? ?? '';
  String? get phone => j['phone'] as String?;
  double? get lat => (j['lat'] as num?)?.toDouble();
  double? get lng => (j['lng'] as num?)?.toDouble();
  String get status => j['status'] as String;
  String? get dueBy => j['dueBy'] as String?;

  /// The delivery person who marked it, and the one chosen for this customer.
  String? get by => j['by'] as String?;
  String? get person => j['person'] as String?;

  /// Empty jars taken back. Before Done, how many usually come back.
  int get empties => j['empties'] as int? ?? 0;
  List<Item> get items => [for (final i in j['items'] as List) Item(i as Json)];
  int get jars => items.fold(0, (n, i) => n + (i.kind == 'milk' ? 0 : i.qty));
  bool get hasJars => jars > 0;
}

extension type Day(Json j) {
  String get date => j['date'] as String;
  bool get holiday => j['holiday'] as bool;
  List<Stop> get stops => [for (final s in j['stops'] as List) Stop(s as Json)];
}

/// What is left, then what is finished. Used by the vendor and by delivery people.
List<Widget> stopList(BuildContext context, Day day, {bool coming = false, required Future<void> Function(Stop s, String status, {int? empties}) onMark}) {
  final stops = day.stops;
  if (stops.isEmpty) return const [];
  final left = stops.where((s) => s.status == 'open').toList();
  final rest = stops.where((s) => s.status != 'open').toList();
  final need = <String, int>{};
  for (final s in left) {
    for (final i in s.items) {
      need[i.kind] = (need[i.kind] ?? 0) + i.qty;
    }
  }
  return [
    Panel(
      color: blue, border: false,
      child: SplitRow(
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(coming ? 'To deliver' : 'Left to deliver', style: body(16, color: Colors.white)),
          Text(need.isEmpty ? 'All finished' : [for (final e in need.entries) itemText(e.key, e.value)].join('\n'), style: body(18, weight: FontWeight.w700, color: Colors.white)),
        ]),
        Text('${left.length} of ${stops.length}', style: heading(32, Colors.white)),
      ),
    ),
    for (final s in left) StopPanel(key: ValueKey((s.accountId, s.orderId)), s: s, canMark: !coming, onMark: (st, e) => onMark(s, st, empties: e)),
    if (rest.isNotEmpty) ...[
      Text('Finished', style: heading(21)),
      for (final s in rest)
        Panel(
          onTap: s.status == 'skipped' || coming ? null : () => sheet<void>(context, [FinishedSheet(s: s, onMark: (st, e) => onMark(s, st, empties: e))]),
          child: SplitRow(
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.name, style: body(17, weight: FontWeight.w700)),
              Text([itemsText(s.items), if (s.status == 'delivered' && s.hasJars) 'Empty jars back: ${s.empties}', if (s.by != null) 'By ${s.by}'].join('\n'), style: body(15, color: muted)),
            ]),
            s.status == 'delivered' ? const Tag.good('Done') : Tag.warn(s.status == 'missed' ? 'Missed' : 'Skipped'),
          ),
        ),
    ],
  ];
}

class StopPanel extends StatefulWidget {
  const StopPanel({super.key, required this.s, required this.canMark, required this.onMark});
  final Stop s;
  final bool canMark;
  final Future<void> Function(String status, int? empties) onMark;

  @override
  State<StopPanel> createState() => _StopPanelState();
}

class _StopPanelState extends State<StopPanel> {
  int? taken;
  Stop get s => widget.s;
  int get empties => taken ?? s.empties;

  @override
  Widget build(BuildContext context) => Panel(
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (s.orderId != null) Padding(padding: const EdgeInsets.only(bottom: 6), child: s.dueBy != null ? Tag.warn('Immediate, by ${clockAt(s.dueBy!)}') : const Tag('Extra order')),
          Text(s.name, style: body(20, weight: FontWeight.w700)),
          Text(s.address, style: body(16, color: muted)),
          Text(itemsText(s.items), style: body(18, weight: FontWeight.w700, color: deep)),
          if (s.person != null) Text('For ${s.person}', style: body(15, color: muted)),
        ])),
        if (s.lat != null && s.lng != null) IconButton(tooltip: 'Map to ${s.name}', color: blue, icon: const Icon(Icons.directions_outlined, size: 28), onPressed: () => openMap(s.lat!, s.lng!)),
        if (s.phone != null) IconButton(tooltip: 'Call ${s.name}', color: blue, icon: const Icon(Icons.call_outlined, size: 28), onPressed: () => call(s.phone!)),
      ]),
      if (widget.canMark && s.hasJars) ...[
        const Divider(height: 1),
        SplitRow(Text('Full jars to give', style: body(17)), SizedBox(width: 140, child: Text('${s.jars}', textAlign: TextAlign.center, style: body(17, weight: FontWeight.w700)))),
        SplitRow(Text('Empty jars taken back', style: body(17)), CountPicker(text: '$empties', what: 'empty jars', value: empties, width: 44, onChanged: (n) => setState(() => taken = n))),
      ],
      if (widget.canMark)
        Row(spacing: 10, children: [
          Expanded(flex: 2, child: ActionButton('Done', () => widget.onMark('delivered', s.hasJars ? empties : null), icon: Icons.check)),
          Expanded(child: ActionButton('Missed', () => widget.onMark('missed', null), look: Look.line)),
        ]),
    ]),
  );
}

class FinishedSheet extends StatefulWidget {
  const FinishedSheet({super.key, required this.s, required this.onMark});
  final Stop s;
  final Future<void> Function(String status, int? empties) onMark;

  @override
  State<FinishedSheet> createState() => _FinishedSheetState();
}

class _FinishedSheetState extends State<FinishedSheet> {
  late int empties = widget.s.empties;

  Future<void> mark(String status, [int? e]) async {
    await widget.onMark(status, e);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [
    Text(widget.s.name, style: heading(26)),
    Text(itemsText(widget.s.items), style: body(18)),
    if (widget.s.status == 'delivered' && widget.s.hasJars) ...[
      SplitRow(Text('Empty jars taken back', style: body(17, weight: FontWeight.w600)), CountPicker(text: '$empties', what: 'empty jars', value: empties, width: 44, onChanged: (n) => setState(() => empties = n))),
      ActionButton('Save', () => mark('delivered', empties)),
    ],
    ActionButton('Undo', () => mark('open'), look: Look.line),
  ]);
}
