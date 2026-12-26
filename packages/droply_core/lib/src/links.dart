import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

const webUrl = String.fromEnvironment('WEB_URL', defaultValue: 'https://droply.ecobridgers.com');

String joinLink(String code) => '$webUrl/?v=$code';

/// Opens the login for delivery people.
const deliveryLink = '$webUrl/?deliver=1';

/// The vendor code inside a scanned QR code, a link, or typed text.
String? vendorCode(String text) {
  final t = text.trim();
  final v = (Uri.tryParse(t)?.queryParameters['v'] ?? t).toUpperCase();
  return RegExp(r'^[A-Z]{4}\d{2,4}$').hasMatch(v) ? v : null;
}

Future<bool> call(String phone) => launchUrl(Uri(scheme: 'tel', path: '+91$phone'));

Future<bool> whatsApp(String phone, String text) =>
    launchUrl(Uri.https('wa.me', '/91$phone', {'text': text}), mode: LaunchMode.externalApplication);

Future<bool> openMap(double lat, double lng) =>
    launchUrl(Uri.https('www.google.com', '/maps/dir/', {'api': '1', 'destination': '$lat,$lng'}), mode: LaunchMode.externalApplication);

/// Opens the phone's UPI apps with the vendor and amount filled in.
Future<bool> payUpi({required String upiId, required String name, required int paise}) async {
  final q = {'pa': upiId, 'pn': name, 'am': (paise / 100).toStringAsFixed(2), 'cu': 'INR'};
  final uri = Uri.parse('upi://pay?${q.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&')}');
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } on Exception {
    return false;
  }
}

/// Where the phone is now, or null when the person did not allow it.
Future<({double lat, double lng})?> whereAmI() async {
  try {
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    if (p == LocationPermission.denied || p == LocationPermission.deniedForever) return null;
    final at = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(timeLimit: Duration(seconds: 20)));
    return (lat: at.latitude, lng: at.longitude);
  } on Exception {
    return null;
  }
}
