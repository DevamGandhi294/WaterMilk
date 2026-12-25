import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:droply_core/droply_core.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import 'register.dart';

class QrPage extends StatefulWidget {
  const QrPage({super.key, required this.shop});
  final Shop shop;

  @override
  State<QrPage> createState() => _QrPageState();
}

class _QrPageState extends State<QrPage> {
  final card = GlobalKey();
  Shop get shop => widget.shop;

  Future<Uint8List> picture() async {
    final box = card.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await box.toImage(pixelRatio: 4);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  }

  Future<void> share() async {
    final png = await picture();
    await SharePlus.instance.share(ShareParams(
      text: 'Join ${shop.name} on Droply: ${joinLink(shop.code)}\nVendor code: ${shop.code}',
      files: [XFile.fromData(png, mimeType: 'image/png')], fileNameOverrides: ['droply-${shop.code}.png'],
    ));
  }

  Future<void> download() async {
    if (kIsWeb) {
      final name = 'droply-${shop.code}.png';
      await XFile.fromData(await picture(), mimeType: 'image/png', name: name).saveTo(name);
      return;
    }
    try {
      await Gal.putImageBytes(await picture(), name: 'droply-${shop.code}');
      if (mounted) say(context, 'Saved in your photos.');
    } on GalException {
      if (mounted) say(context, 'Could not save. Allow photos, or use Share.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Add customers')),
    body: PageBody(children: [
      Center(
        child: RepaintBoundary(
          key: card,
          child: Container(
            width: 290, color: Colors.white, padding: const EdgeInsets.all(18),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(shop.name, textAlign: TextAlign.center, style: heading(26)),
              Text(shop.prices.sells, style: body(16, color: muted)),
              const SizedBox(height: 8),
              QrImageView(data: joinLink(shop.code), size: 230, semanticsLabel: 'QR code to join ${shop.name}', eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: ink), dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: ink)),
              const SizedBox(height: 8),
              Text('Vendor code', style: body(15, color: muted)),
              Text(shop.code, style: heading(34, deep)),
            ]),
          ),
        ),
      ),
      Text('The customer scans this or types the code, then chooses jars and days.', textAlign: TextAlign.center, style: body(16, color: muted)),
      ActionButton('Share', share, icon: Icons.share_outlined),
      Row(spacing: 10, children: [
        Expanded(child: ActionButton('Download', download, look: Look.line, small: true)),
        Expanded(child: ActionButton('Copy code', () async {
          await Clipboard.setData(ClipboardData(text: shop.code));
          if (context.mounted) say(context, 'Copied ${shop.code}.');
        }, look: Look.line, small: true)),
      ]),
    ]),
  );
}
