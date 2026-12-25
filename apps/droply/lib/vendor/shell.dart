import 'dart:async';

import 'package:droply_core/droply_core.dart';

import 'customers.dart';
import 'money.dart';
import 'more.dart';
import 'orders.dart';
import 'qr.dart';
import 'register.dart';
import 'today.dart';

class VendorShell extends StatefulWidget {
  const VendorShell({super.key, required this.api, required this.shop, required this.onShopChanged});
  final Api api;
  final Shop shop;
  final Future<void> Function() onShopChanged;

  @override
  State<VendorShell> createState() => _VendorShellState();
}

class _VendorShellState extends State<VendorShell> with WidgetsBindingObserver {
  int tab = 0;
  int openOrders = 0;
  int refresh = 0;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    count();
    // A new immediate order must show up while the app is open.
    timer = Timer.periodic(const Duration(seconds: 30), (_) => count());
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) count();
  }

  Future<void> count() async {
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) return;
    try {
      final n = [for (final o in (await widget.api.get('/v/orders'))['orders'] as List) if ((o as Json)['status'] == 'open') o].length;
      if (!mounted || n == openOrders) return;
      if (n > openOrders) say(context, 'You have $n open ${n == 1 ? 'order' : 'orders'}.');
      setState(() {
        openOrders = n;
        refresh++;
      });
    } on ApiError {
      // The next try is in 30 seconds.
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: page,
    body: Column(children: [
      Container(
        color: blue,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(children: [
              const DroplyLogo(size: 38), const SizedBox(width: 12),
              Expanded(child: Text(widget.shop.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: heading(23, Colors.white))),
              IconButton(tooltip: 'Add customers with QR code', color: Colors.white, iconSize: 28, icon: const Icon(Icons.qr_code_2), onPressed: () => open(context, QrPage(shop: widget.shop))),
              IconButton(tooltip: 'My shop', color: Colors.white, iconSize: 28, icon: const Icon(Icons.menu), onPressed: () async {
                await open(context, MenuPage(api: widget.api));
                if (mounted) await widget.onShopChanged();
              }),
            ]),
          ),
        ),
      ),
      Expanded(
      child: switch (tab) {
        0 => TodayTab(key: ValueKey('today$refresh'), api: widget.api, onShare: () => open(context, QrPage(shop: widget.shop))),
        1 => CustomersTab(api: widget.api, shop: widget.shop),
        2 => OrdersTab(key: ValueKey('orders$refresh'), api: widget.api, onChanged: count),
        _ => MoneyTab(api: widget.api, shop: widget.shop),
      }),
    ]),
    bottomNavigationBar: NavigationBar(
      selectedIndex: tab, onDestinationSelected: (i) => setState(() => tab = i),
      destinations: [
        const NavigationDestination(icon: Icon(Icons.checklist), label: 'Today'),
        const NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Customers'),
        NavigationDestination(icon: Badge(isLabelVisible: openOrders > 0, label: Text('$openOrders'), child: const Icon(Icons.shopping_bag_outlined)), label: 'Orders'),
        const NavigationDestination(icon: Icon(Icons.currency_rupee), label: 'Money'),
      ],
    ),
  );
}
