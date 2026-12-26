import 'package:droply_core/droply_core.dart';

/// Login for vendors and delivery people.
class StaffLoginPage extends StatelessWidget {
  const StaffLoginPage({super.key, required this.api, required this.title, required this.sub, required this.home});
  final Api api;
  final String title, sub;

  /// The page to open after login.
  final WidgetBuilder home;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(children: [
      Container(
        width: double.infinity, color: blue,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
              Navigator.canPop(context)
                  ? IconButton(tooltip: 'Back', color: Colors.white, icon: const Icon(Icons.arrow_back), onPressed: () => Navigator.pop(context))
                  : const DroplyLogo(size: 48),
              Text(title, style: heading(32, Colors.white)),
              Text(sub, style: body(17, color: Colors.white)),
            ]),
          ),
        ),
      ),
      Expanded(
        child: PageBody(padding: 24, children: [
          PhoneLogin(api: api, onDone: () => Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: home), (_) => false)),
        ]),
      ),
    ]),
  );
}
