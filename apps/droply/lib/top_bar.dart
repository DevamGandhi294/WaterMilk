import 'package:droply_core/droply_core.dart';

/// The blue bar with the shop's name.
class TopBar extends StatelessWidget {
  const TopBar(this.title, {super.key, this.sub, required this.actions});
  final String title;
  final String? sub;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Container(
    color: blue,
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(children: [
          const DroplyLogo(size: 38), const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: heading(23, Colors.white)),
            if (sub != null) Text(sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(15, color: Colors.white)),
          ])),
          ...actions,
        ]),
      ),
    ),
  );
}
