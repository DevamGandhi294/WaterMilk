import 'package:droply_core/droply_core.dart';

import 'join.dart';
import 'order.dart';
import 'my_hisab.dart';
import 'profile.dart';
import 'services.dart';
import 'tomorrow.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.api, this.tab = 0});
  final Api api;
  final int tab;

  @override
  State<HomeShell> createState() => HomeShellState();
}

class HomeShellState extends State<HomeShell> {
  late int tab = widget.tab;
  int? accountId;
  final loader = GlobalKey<LoaderState<Me>>();

  void show(int to, [int? account]) => setState(() {
    tab = to;
    accountId = account ?? accountId;
  });

  Future<void> reload() async => loader.currentState?.reload();

  @override
  Widget build(BuildContext context) => Material(
    color: page,
    child: Loader<Me>(
      key: loader,
      load: () async => Me(await widget.api.get('/c/me')),
      builder: (context, me, _) {
        // The order page is for "now", so it is there only while a vendor delivers within the hour.
        final canOrder = me.quick.isNotEmpty;
        final tabs = [0, 1, if (canOrder) 2, 3], now = tabs.contains(tab) ? tab : 0;
        final from = now == 2 ? me.quick : me.accounts;
        final shown = from.where((a) => a.id == accountId).firstOrNull ?? from.where((a) => a.active).firstOrNull ?? from.firstOrNull;
        return Scaffold(
          backgroundColor: page,
          body: SafeArea(
            bottom: false, top: now != 0,
            child: switch (now) {
              3 => ServicesTab(shell: this, me: me),
              _ when me.accounts.isEmpty => _NoVendor(api: widget.api),
              0 => _Home(shell: this, me: me, canOrder: canOrder),
              1 => MyHisab(key: ValueKey(shown!.id), shell: this, me: me, account: shown),
              _ => OrderTab(key: ValueKey(shown!.id), shell: this, me: me, account: shown),
            },
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: tabs.indexOf(now),
            onDestinationSelected: (i) {
              show(tabs[i]);
              reload();
            },
            destinations: [
              const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
              const NavigationDestination(icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month), label: 'Hisab'),
              if (canOrder) const NavigationDestination(icon: Icon(Icons.shopping_bag_outlined), selectedIcon: Icon(Icons.shopping_bag), label: 'Order'),
              const NavigationDestination(icon: Icon(Icons.storefront_outlined), selectedIcon: Icon(Icons.storefront), label: 'Vendors'),
            ],
          ),
        );
      },
    ),
  );
}

class _NoVendor extends StatelessWidget {
  const _NoVendor({required this.api});
  final Api api;

  @override
  Widget build(BuildContext context) => PageBody(children: [
    const SizedBox(height: 30),
    const Center(child: ProductPicture('jar_tap', size: 130)),
    Text('You have no vendor yet', textAlign: TextAlign.center, style: heading(26)),
    Text('Scan your vendor\'s QR code or type the code.', textAlign: TextAlign.center, style: body(17, color: muted)),
    ActionButton('Join a vendor', () async => open(context, JoinPage(api: api))),
  ]);
}

/// The account chips on top of Hisab and Order, only when there is more than one vendor.
class AccountPicker extends StatelessWidget {
  const AccountPicker({super.key, required this.accounts, required this.selected, required this.onPick});
  final List<Account> accounts;
  final int selected;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
    for (final a in accounts) IntrinsicWidth(child: Choice.text(a.vendor.name, on: a.id == selected, onTap: () => onPick(a.id))),
  ]);
}

class _Home extends StatelessWidget {
  const _Home({required this.shell, required this.me, required this.canOrder});
  final HomeShellState shell;
  final bool canOrder;
  final Me me;

  @override
  Widget build(BuildContext context) {
    final owed = me.accounts.fold(0, (s, a) => s + (a.balance > 0 ? a.balance : 0));
    return Column(children: [
      Container(
        color: blue, width: double.infinity,
        child: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const DroplyLogo(size: 36), const SizedBox(width: 8),
                    Expanded(child: Text('Droply', style: body(19, weight: FontWeight.w700, color: Colors.white))),
                    TextButton.icon(
                      style: TextButton.styleFrom(foregroundColor: Colors.white), icon: const Icon(Icons.person_outline), label: Text(me.name ?? 'Me', overflow: TextOverflow.ellipsis),
                      onPressed: () async {
                        await open(context, ProfilePage(api: shell.widget.api, me: me));
                        await shell.reload();
                      },
                    ),
                  ]),
                  const SizedBox(height: 8),
                  Text('You have to pay', style: body(16, weight: FontWeight.w500, color: Colors.white)),
                  Text(rupees(owed), style: heading(44, Colors.white)),
                ]),
              ),
            ),
          ),
        ),
      ),
      Expanded(
        child: PageBody(padding: 16, children: [
          for (final a in me.active) TomorrowPanel(key: ValueKey(a.id), api: shell.widget.api, a: a, many: me.active.length > 1, onChanged: shell.reload),
          for (final a in me.accounts) _VendorPanel(shell: shell, me: me, a: a),
          if (canOrder) ActionButton('Order now, in 60 minutes', () async => shell.show(2), icon: Icons.shopping_bag_outlined),
          ActionButton('Other vendors', () async => shell.show(3), look: Look.line, icon: Icons.storefront_outlined),
        ]),
      ),
    ]);
  }
}

class _VendorPanel extends StatelessWidget {
  const _VendorPanel({required this.shell, required this.me, required this.a});
  final HomeShellState shell;
  final Me me;
  final Account a;

  @override
  Widget build(BuildContext context) {
    final status = !a.active
        ? 'Stopped'
        : a.today == 'delivered'
        ? 'Delivered today'
        : a.today == 'missed'
        ? 'Not delivered today'
        : a.next == null
        ? 'Comes when you order'
        : 'Coming ${relativeDay(a.next!, me.date)}';
    return Panel(
      onTap: () => shell.show(1, a.id),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
        Row(children: [
          ProductPicture(a.plan.firstOrNull?.kind ?? (a.vendor.prices.water ? 'jar_tap' : 'milk'), size: 72),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.vendor.name, style: body(20, weight: FontWeight.w700)),
            Text(a.active ? planText(a.plan) : 'You stopped this vendor', style: body(16, color: muted)),
          ])),
          const Icon(Icons.chevron_right, color: muted),
        ]),
        SplitRow(Text(status, style: body(15, weight: FontWeight.w600, color: deep)), Text(a.balance < 0 ? '${rupees(-a.balance)} advance' : rupees(a.balance), style: body(20, weight: FontWeight.w700))),
        for (final o in a.orders.where((o) => o.status == 'open')) Tag('${itemsText(o.items)}: ${o.dueBy != null ? 'by ${clockAt(o.dueBy!)}' : relativeDay(o.date, me.date)}'),
        for (final o in a.orders.where((o) => o.status == 'cancelled')) Tag.warn('${itemsText(o.items)}: vendor can\'t deliver'),
      ]),
    );
  }
}
