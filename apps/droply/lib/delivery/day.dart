import 'package:droply_core/droply_core.dart';

import '../stops.dart';
import '../top_bar.dart';

/// Everything a delivery person sees: today's houses. No prices, hisab or money.
class DeliveryPage extends StatefulWidget {
  const DeliveryPage({super.key, required this.api});
  final Api api;

  @override
  State<DeliveryPage> createState() => _DeliveryPageState();
}

class _DeliveryPageState extends State<DeliveryPage> {
  final loader = GlobalKey<LoaderState<Day>>();

  Future<void> mark(Day day, Stop s, String status, {int? empties}) async {
    await widget.api.post('/d/mark', {'accountId': s.accountId, 'orderId': s.orderId, 'date': day.date, 'status': status, 'empties': ?empties});
    await loader.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: page,
    body: Loader<Json>(
      load: () => widget.api.get('/d/me'),
      builder: (context, me, _) => Column(children: [
        TopBar(me['shop'] as String, sub: me['name'] as String, actions: [
          IconButton(tooltip: 'Call the shop', color: Colors.white, iconSize: 28, icon: const Icon(Icons.call_outlined), onPressed: () => call(me['shopPhone'] as String)),
          IconButton(tooltip: 'Log out', color: Colors.white, iconSize: 28, icon: const Icon(Icons.logout), onPressed: () async {
            if (await confirm(context, 'Log out?', 'You can log in again with your mobile number.', 'Yes, log out')) await widget.api.logout();
          }),
        ]),
        Expanded(
          child: Loader<Day>(
            key: loader, every: const Duration(seconds: 30),
            load: () async => Day(await widget.api.get('/d/day')),
            builder: (context, day, _) => PageBody(padding: 16, children: [
              Text('Today, ${dayText(day.date)}', textAlign: TextAlign.center, style: heading(24)),
              if (day.holiday) Panel(color: orangeTint, border: false, child: Text('Holiday. Regular deliveries are off.', style: body(17, weight: FontWeight.w600, color: orange))),
              if (day.stops.isEmpty) ...[
                const SizedBox(height: 20),
                const Center(child: ProductPicture('jar_tap', size: 110)),
                Text('No deliveries today', textAlign: TextAlign.center, style: heading(24)),
              ],
              ...stopList(context, day, onMark: (s, st, {empties}) => mark(day, s, st, empties: empties)),
            ]),
          ),
        ),
      ]),
    ),
  );
}
