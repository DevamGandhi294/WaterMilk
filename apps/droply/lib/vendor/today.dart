import 'package:droply_core/droply_core.dart';

import '../stops.dart';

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
    key: loader, load: load, every: const Duration(seconds: 30),
    builder: (context, day, _) {
      final now = today ?? day.date, stops = day.stops;
      final coming = day.date.compareTo(now) > 0;
      final back = parseDay(now).difference(parseDay(day.date)).inDays;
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
        ...stopList(context, day, coming: coming, onMark: (s, st, {empties}) => mark(day, s, st, empties: empties)),
      ]);
    },
  );
}
