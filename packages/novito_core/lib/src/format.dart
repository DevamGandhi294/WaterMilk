const months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// Paise to "₹1,20,000" or "₹30.50".
String rupees(int paise) {
  final minus = paise < 0 ? '-' : '';
  final p = paise.abs();
  var s = '${p ~/ 100}';
  if (s.length > 3) {
    final head = s.substring(0, s.length - 3).replaceAllMapped(RegExp(r'(\d)(?=(\d\d)+$)'), (m) => '${m[1]},');
    s = '$head,${s.substring(s.length - 3)}';
  }
  return '$minus₹$s${p % 100 == 0 ? '' : '.${(p % 100).toString().padLeft(2, '0')}'}';
}

/// Milk is counted in 500 ml units.
String quantity(String kind, int qty) {
  if (kind != 'milk') return qty == 1 ? '1 jar' : '$qty jars';
  if (qty == 1) return '500 ml';
  final litres = qty.isEven ? '${qty ~/ 2}' : '${qty ~/ 2}.5';
  return qty == 2 ? '1 litre' : '$litres litres';
}

String productName(String kind) => switch (kind) {
  'jar_plain' => 'Jar without tap',
  'jar_tap' => 'Jar with tap',
  'milk' => 'Milk',
  _ => 'Immediate delivery',
};

String itemText(String kind, int qty) => switch (kind) {
  'jar_plain' => '${quantity(kind, qty)} without tap',
  'jar_tap' => '${quantity(kind, qty)} with tap',
  'milk' => '${quantity(kind, qty)} milk',
  _ => 'Immediate delivery',
};

DateTime parseDay(String d) => DateTime.utc(int.parse(d.substring(0, 4)), int.parse(d.substring(5, 7)), int.parse(d.substring(8, 10)));
String isoDay(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String dayText(String d) => '${int.parse(d.substring(8, 10))} ${months[int.parse(d.substring(5, 7)) - 1]}';
String monthText(String m) => '${months[int.parse(m.substring(5, 7)) - 1]} ${m.substring(0, 4)}';

String moveMonth(String m, int by) {
  final d = DateTime.utc(int.parse(m.substring(0, 4)), int.parse(m.substring(5, 7)) + by);
  return isoDay(d).substring(0, 7);
}

String relativeDay(String date, String today) {
  final n = parseDay(date).difference(parseDay(today)).inDays;
  return switch (n) { 0 => 'today', 1 => 'tomorrow', _ => 'on ${dayText(date)}' };
}

/// "13:30" to "1:30 PM".
String clock(String hhmm) {
  final h = int.parse(hhmm.substring(0, 2)), m = hhmm.substring(3, 5);
  return '${h % 12 == 0 ? 12 : h % 12}${m == '00' ? '' : ':$m'} ${h < 12 ? 'AM' : 'PM'}';
}

/// A server time shown as India time, wherever the phone is.
String clockAt(String iso) {
  final t = DateTime.parse(iso).toUtc().add(const Duration(hours: 5, minutes: 30));
  return clock('${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
}
