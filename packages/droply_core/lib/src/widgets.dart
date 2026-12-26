import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'format.dart';
import 'theme.dart';

void say(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));

/// Runs a server action and shows the reason if it is refused. True when it worked.
Future<bool> attempt(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
    return true;
  } on ApiError catch (e) {
    if (context.mounted) say(context, e.text);
    return false;
  }
}

enum Look { main, line, soft }

/// A button that shows it is busy and can't be pressed twice.
class ActionButton extends StatefulWidget {
  const ActionButton(this.label, this.onPressed, {super.key, this.look = Look.main, this.icon, this.small = false});
  final String label;
  final Future<void> Function()? onPressed;
  final Look look;
  final IconData? icon;
  final bool small;

  @override
  State<ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<ActionButton> {
  bool busy = false;

  Future<void> run() async {
    setState(() => busy = true);
    try {
      await attempt(context, widget.onPressed!);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final press = busy || widget.onPressed == null ? null : run;
    final child = Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
      if (busy)
        const Padding(padding: EdgeInsets.only(right: 8), child: SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)))
      else if (widget.icon != null)
        Padding(padding: const EdgeInsets.only(right: 8), child: Icon(widget.icon, size: 20)),
      Flexible(child: Text(widget.label, textAlign: TextAlign.center)),
    ]);
    final small = widget.small
        ? ButtonStyle(
            minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
            padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14)),
            textStyle: WidgetStatePropertyAll(body(16, weight: FontWeight.w700)))
        : const ButtonStyle();
    return switch (widget.look) {
      Look.main => FilledButton(onPressed: press, style: small, child: child),
      Look.line => OutlinedButton(onPressed: press, style: small, child: child),
      Look.soft => FilledButton(onPressed: press, style: small.merge(FilledButton.styleFrom(backgroundColor: tint, foregroundColor: deep)), child: child),
    };
  }
}

/// Loads something, with a retry when it fails and pull-down to refresh.
class Loader<T> extends StatefulWidget {
  const Loader({super.key, required this.load, required this.builder, this.every});
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, Future<void> Function() reload) builder;

  /// Loads again by itself this often while the app is open.
  final Duration? every;

  @override
  State<Loader<T>> createState() => LoaderState<T>();
}

class LoaderState<T> extends State<Loader<T>> {
  T? data;
  ApiError? error;
  Timer? timer;
  int asked = 0;

  @override
  void initState() {
    super.initState();
    reload();
    if (widget.every case final every?) {
      timer = Timer.periodic(every, (_) {
        if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused) reload(quiet: true);
      });
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> reload({bool quiet = false}) async {
    final mine = ++asked;
    try {
      final d = await widget.load();
      if (!mounted || mine != asked) return; // a newer answer is on its way
      setState(() {
        data = d;
        error = null;
      });
    } on ApiError catch (e) {
      if (!mounted || mine != asked) return;
      if (quiet && data != null) return;
      if (data != null) say(context, e.text);
      setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    if (d != null) return RefreshIndicator(onRefresh: reload, child: widget.builder(context, d, reload));
    if (error == null) return const Center(child: CircularProgressIndicator());
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(error!.text, style: body(18), textAlign: TextAlign.center),
          const SizedBox(height: 16),
          ActionButton('Try again', reload),
        ]),
      ),
    );
  }
}

/// Scrolling page content that stays readable on wide screens.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children, this.gap = 14, this.padding = 20});
  final List<Widget> children;
  final double gap, padding;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
    final side = c.maxWidth > 560 + padding * 2 ? (c.maxWidth - 560) / 2 : padding;
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(side, padding, side, padding + MediaQuery.paddingOf(context).bottom),
      itemCount: children.length,
      separatorBuilder: (_, _) => SizedBox(height: gap),
      itemBuilder: (_, i) => children[i],
    );
  });
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.color = Colors.white, this.border = true, this.onTap});
  final Widget child;
  final Color color;
  final bool border;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: color,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: border ? const BorderSide(color: line) : BorderSide.none),
    clipBehavior: Clip.antiAlias,
    child: InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.all(16), child: child)),
  );
}

class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.color = deep, this.back = tint});
  const Tag.good(this.text, {super.key}) : color = green, back = greenTint;
  const Tag.warn(this.text, {super.key}) : color = orange, back = orangeTint;
  final String text;
  final Color color, back;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: back, borderRadius: BorderRadius.circular(99)),
    child: Text(text, style: body(14, weight: FontWeight.w700, color: color)),
  );
}

/// Left text and right widget on one line.
class SplitRow extends StatelessWidget {
  const SplitRow(this.left, this.right, {super.key});
  final Widget left, right;

  @override
  Widget build(BuildContext context) => Row(children: [Expanded(child: left), const SizedBox(width: 12), right]);
}

class Field extends StatelessWidget {
  const Field(this.label, this.controller, {super.key, this.hint, this.keyboard, this.maxLength, this.caps = TextCapitalization.none, this.onChanged, this.autofill});
  final String label;
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboard;
  final int? maxLength;
  final TextCapitalization caps;
  final ValueChanged<String>? onChanged;
  final Iterable<String>? autofill;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    ExcludeSemantics(child: Text(label, style: body(15, weight: FontWeight.w600))),
    const SizedBox(height: 5),
    MergeSemantics(child: Semantics(
      label: label,
      child: TextField(
        controller: controller, keyboardType: keyboard, maxLength: maxLength, textCapitalization: caps, onChanged: onChanged, autofillHints: autofill,
        style: body(18), decoration: InputDecoration(hintText: hint, counterText: ''),
      ),
    )),
  ]);
}

class CountPicker extends StatelessWidget {
  const CountPicker({super.key, required this.text, required this.what, required this.value, required this.onChanged, this.min = 0, this.max = 200, this.step = 1, this.width = 62});
  final String text, what;
  final int value, min, max, step;
  final double width;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget button(IconData icon, String tip, int next) => IconButton.outlined(
      tooltip: tip, icon: Icon(icon),
      style: IconButton.styleFrom(
        fixedSize: const Size(48, 48), foregroundColor: blue, side: const BorderSide(color: Color(0xFF9DBDF0)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
      onPressed: next < min || next > max ? null : () => onChanged(next),
    );
    return Row(mainAxisSize: MainAxisSize.min, children: [
      button(Icons.remove, 'Less $what', value - step),
      SizedBox(width: width, child: Text(text, textAlign: TextAlign.center, style: body(17, weight: FontWeight.w700))),
      button(Icons.add, 'More $what', value + step),
    ]);
  }
}

class Choice extends StatelessWidget {
  const Choice({super.key, required this.on, required this.onTap, required this.child, this.padding = 12});
  Choice.text(String text, {super.key, required this.on, required this.onTap, String? sub, this.padding = 12})
    : child = Column(mainAxisSize: MainAxisSize.min, children: [
        Text(text, textAlign: TextAlign.center, style: body(16, weight: FontWeight.w700)),
        if (sub != null) Text(sub, textAlign: TextAlign.center, style: body(15)),
      ]);
  final bool on;
  final VoidCallback onTap;
  final Widget child;
  final double padding;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true, selected: on,
    child: Material(
      color: on ? tint : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: on ? blue : line, width: 2)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 48), child: Padding(padding: EdgeInsets.all(padding), child: Center(heightFactor: 1, child: child))),
      ),
    ),
  );
}

Future<bool> confirm(BuildContext context, String title, String text, String yes) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title, style: heading(23)),
        content: Text(text, style: body(17)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('No, go back')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
        ],
      ),
    ) ??
    false;

Future<T?> sheet<T>(BuildContext context, List<Widget> children) => showModalBottomSheet<T>(
  context: context, isScrollControlled: true, showDragHandle: true, backgroundColor: Colors.white,
  builder: (c) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(c).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: children),
      ),
    ),
  ),
);

Future<T?> open<T>(BuildContext context, Widget page) => Navigator.push<T>(context, MaterialPageRoute(builder: (_) => page));

/// Rupees typed by a person, as paise. Null when it is not an amount.
int? paiseFrom(String text) {
  final m = RegExp(r'^(\d{1,6})(?:\.(\d{1,2}))?$').firstMatch(text.trim().replaceAll(',', ''));
  if (m == null) return null;
  final p = int.parse(m[1]!) * 100 + int.parse((m[2] ?? '0').padRight(2, '0'));
  return p >= 100 ? p : null;
}

String plainRupees(int paise) => rupees(paise).replaceAll(RegExp('[₹,]'), '');
