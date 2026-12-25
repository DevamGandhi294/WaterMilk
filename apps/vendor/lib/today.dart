import 'package:novito_core/novito_core.dart';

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
  int get empties => j['empties'] as int? ?? 0;
  List<Item> get items => [for (final i in j['items'] as List) Item(i as Json)];
  bool get hasJars => items.any((i) => i.kind != 'milk');
}

extension type Day(Json j) {
  String get date => j['date'] as String;
  bool get holiday => j['holiday'] as bool;
  List<Stop> get stops => [for (final s in j['stops'] as List) Stop(s as Json)];
}

class TodayTab extends StatefulWidget {
  const TodayTab({super.key, required this.api, required this.onShare});
  final Api api;
  final VoidCallback onShare;

  @override
  State<TodayTab> createState() => _TodayTabState();
}

class _TodayTabState extends State<TodayTab> {
  final loader = GlobalKey<LoaderState<Day>>();
  String? today, date;

  Future<Day> load() async {
    final d = Day(await widget.api.get('/v/day${date == null ? '' : '?date=$date'}'));
    if (date == null) today = d.date;
    return d;
  }

  Future<void> mark(Day day, Stop s, String status, {int? empties}) async {
    await widget.api.post('/v/mark', {'accountId': s.accountId, 'orderId': s.orderId, 'date': day.date, 'status': status, 'empties': ?empties});
    await loader.currentState?.reload();
  }

  Future<void> move(Day day, int by) async {
    final next = isoDay(parseDay(day.date).add(Duration(days: by)));
    date = next == today ? null : next;
    await loader.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => Loader<Day>(
    key: loader, load: load,
    builder: (context, day, _) {
      final now = today ?? day.date, stops = day.stops;
      final left = stops.where((s) => s.status == 'open').toList();
      final rest = stops.where((s) => s.status != 'open').toList();
      final coming = day.date.compareTo(now) > 0;
      final back = parseDay(now).difference(parseDay(day.date)).inDays;
      final need = <String, int>{};
      for (final s in left) {
        for (final i in s.items) {
          need[i.kind] = (need[i.kind] ?? 0) + i.qty;
        }
      }
      return PageBody(padding: 16, children: [
        Row(children: [
          IconButton(tooltip: 'Day before', icon: const Icon(Icons.chevron_left, size: 30), onPressed: back < 7 ? () => attempt(context, () => move(day, -1)) : null),
          Expanded(child: Text(day.date == now ? 'Today, ${dayText(day.date)}' : back == -1 ? 'Tomorrow, ${dayText(day.date)}' : dayText(day.date), textAlign: TextAlign.center, style: heading(24))),
          IconButton(tooltip: 'Next day', icon: const Icon(Icons.chevron_right, size: 30), onPressed: back > -7 ? () => attempt(context, () => move(day, 1)) : null),
        ]),
        if (day.holiday) Panel(color: orangeTint, border: false, child: Text('Holiday. Regular deliveries are off.', style: body(17, weight: FontWeight.w600, color: orange))),
        if (stops.isEmpty && !day.holiday) ...[
          const SizedBox(height: 20),
          const Center(child: ProductPicture('jar_tap', size: 110)),
          Text('No deliveries on this day', textAlign: TextAlign.center, style: heading(24)),
          Text('Share your QR code so customers can join.', textAlign: TextAlign.center, style: body(17, color: muted)),
          ActionButton('Share QR code', () async => widget.onShare()),
        ],
        if (stops.isNotEmpty)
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
        for (final s in left) _StopPanel(key: ValueKey((s.accountId, s.orderId)), s: s, canMark: !coming, onMark: (st) => mark(day, s, st)),
        if (rest.isNotEmpty) ...[
          Text('Finished', style: heading(21)),
          for (final s in rest)
            Panel(
              onTap: s.status == 'skipped' || coming ? null : () => sheet<void>(context, [_FinishedSheet(s: s, onMark: (st, e) => mark(day, s, st, empties: e))]),
              child: SplitRow(
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.name, style: body(17, weight: FontWeight.w700)),
                  Text('${itemsText(s.items)}${s.status == 'delivered' && s.hasJars ? '\nEmpty jars back: ${s.empties}' : ''}', style: body(15, color: muted)),
                ]),
                s.status == 'delivered' ? const Tag.good('Done') : Tag.warn(s.status == 'missed' ? 'Missed' : 'Skipped'),
              ),
            ),
        ],
      ]);
    },
  );
}

class _StopPanel extends StatelessWidget {
  const _StopPanel({super.key, required this.s, required this.canMark, required this.onMark});
  final Stop s;
  final bool canMark;
  final Future<void> Function(String status) onMark;

  @override
  Widget build(BuildContext context) => Panel(
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (s.orderId != null) Padding(padding: const EdgeInsets.only(bottom: 6), child: s.dueBy != null ? Tag.warn('Immediate, by ${clockAt(s.dueBy!)}') : const Tag('Extra order')),
          Text(s.name, style: body(20, weight: FontWeight.w700)),
          Text(s.address, style: body(16, color: muted)),
          Text(itemsText(s.items), style: body(18, weight: FontWeight.w700, color: deep)),
        ])),
        if (s.lat != null && s.lng != null) IconButton(tooltip: 'Map to ${s.name}', color: blue, icon: const Icon(Icons.directions_outlined, size: 28), onPressed: () => openMap(s.lat!, s.lng!)),
        if (s.phone != null) IconButton(tooltip: 'Call ${s.name}', color: blue, icon: const Icon(Icons.call_outlined, size: 28), onPressed: () => call(s.phone!)),
      ]),
      if (canMark)
        Row(spacing: 10, children: [
          Expanded(flex: 2, child: ActionButton('Done', () => onMark('delivered'), icon: Icons.check)),
          Expanded(child: ActionButton('Missed', () => onMark('missed'), look: Look.line)),
        ]),
    ]),
  );
}

class _FinishedSheet extends StatefulWidget {
  const _FinishedSheet({required this.s, required this.onMark});
  final Stop s;
  final Future<void> Function(String status, int? empties) onMark;

  @override
  State<_FinishedSheet> createState() => _FinishedSheetState();
}

class _FinishedSheetState extends State<_FinishedSheet> {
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
