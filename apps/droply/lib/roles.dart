import 'package:droply_core/droply_core.dart';

/// Lets any page open the app as customer or as vendor.
class Roles extends InheritedWidget {
  const Roles({super.key, required this.open, required super.child});
  final Future<void> Function(String role) open;

  static Roles? of(BuildContext context) => context.getInheritedWidgetOfExactType<Roles>();

  @override
  bool updateShouldNotify(Roles old) => false;
}

/// The first page of the app.
class ChoosePage extends StatelessWidget {
  const ChoosePage({super.key});

  @override
  Widget build(BuildContext context) {
    Widget choice(String role, Widget picture, String title, String sub) => Panel(
      onTap: () => Roles.of(context)?.open(role),
      child: Row(children: [
        SizedBox(width: 84, height: 96, child: Center(child: picture)),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: heading(24)),
          Text(sub, style: body(16, color: muted)),
        ])),
        const Icon(Icons.chevron_right, color: blue, size: 30),
      ]),
    );
    return Scaffold(
      body: Column(children: [
        Container(
          width: double.infinity, color: blue,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 36, 24, 32),
              child: Column(spacing: 6, children: [
                const DroplyLogo(size: 72),
                Text('Droply', style: heading(40, Colors.white)),
                Text('Water and milk, with hisab every day', textAlign: TextAlign.center, style: body(17, color: Colors.white)),
              ]),
            ),
          ),
        ),
        Expanded(
          child: PageBody(padding: 24, gap: 16, children: [
            Text('Who are you?', style: heading(28)),
            choice('customer', const ProductPicture('jar_tap', size: 92), 'Customer', 'I buy water or milk'),
            choice('vendor', const Icon(Icons.storefront, color: blue, size: 64), 'Vendor', 'I sell water or milk'),
          ]),
        ),
      ]),
    );
  }
}
