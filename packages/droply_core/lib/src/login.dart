import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'theme.dart';
import 'widgets.dart';

/// The 10-digit mobile number in typed text, or null when it is not one.
String? mobile(String text) {
  final p = text.replaceAll(RegExp(r'\D'), '');
  final ten = p.length > 10 ? p.substring(p.length - 10) : p;
  return RegExp(r'^[6-9]\d{9}$').hasMatch(ten) ? ten : null;
}

/// Mobile number, then the 6-digit code. Calls [onDone] when logged in.
class PhoneLogin extends StatefulWidget {
  const PhoneLogin({super.key, required this.api, required this.onDone});
  final Api api;
  final Future<void> Function() onDone;

  @override
  State<PhoneLogin> createState() => _PhoneLoginState();
}

class _PhoneLoginState extends State<PhoneLogin> {
  final phone = TextEditingController(), code = TextEditingController();
  bool sent = false;

  @override
  void dispose() {
    phone.dispose();
    code.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final ten = mobile(phone.text);
    if (ten == null) return say(context, 'Enter a 10-digit mobile number.');
    await widget.api.sendCode(ten);
    if (!mounted) return;
    phone.text = ten;
    code.clear();
    setState(() => sent = true);
  }

  Future<void> verify() async {
    if (code.text.length != 6) return say(context, 'Enter the 6-digit code.');
    await widget.api.verify(phone.text, code.text);
    await widget.onDone();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 16,
    children: sent
        ? [
            Text('Enter the 6-digit code', style: heading(28)),
            Text('We sent it on WhatsApp to ${phone.text}.', style: body(17, color: muted)),
            MergeSemantics(child: Semantics(
              label: '6-digit code',
              child: TextField(
                controller: code, autofocus: true, keyboardType: TextInputType.number, maxLength: 6, textAlign: TextAlign.center,
                autofillHints: const [AutofillHints.oneTimeCode], inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: body(32, weight: FontWeight.w700).copyWith(letterSpacing: 10), decoration: const InputDecoration(counterText: '', hintText: '000000'),
              ),
            )),
            ActionButton('Continue', verify),
            ActionButton('Send the code again', send, look: Look.soft),
            ActionButton('Change number', () async => setState(() => sent = false), look: Look.line),
          ]
        : [
            Text('Your mobile number', style: heading(28)),
            Field('We send a code on WhatsApp', phone, hint: '10-digit number', keyboard: TextInputType.phone, maxLength: 20, autofill: const [AutofillHints.telephoneNumber]),
            ActionButton('Get code', send),
          ],
  );
}
