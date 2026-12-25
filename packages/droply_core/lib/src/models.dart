import 'api.dart';
import 'format.dart';

List<Json> _list(Object? v) => (v as List).cast<Json>();

/// Views over the server's answers. They hold no data of their own.
extension type Item(Json j) {
  String get kind => j['kind'] as String;
  int get qty => j['qty'] as int;
  String get text => itemText(kind, qty);
}

String itemsText(List<Item> items) => items.map((i) => i.text).join(' + ');

extension type PlanLine(Json j) implements Item {
  String get freq => j['freq'] as String;
  int get weekdays => j['weekdays'] as int;
  String get when => switch (freq) {
    'daily' => 'every day',
    'alternate' => 'alternate days',
    _ => [for (var i = 0; i < 7; i++) if (weekdays >> i & 1 == 1) weekdayShort[i]].join(', '),
  };
}

String planText(List<PlanLine> plan) => plan.isEmpty ? 'Only when ordered' : plan.map((p) => '${p.text}, ${p.when}').join('\n');

extension type Prices(Json j) {
  int? operator [](String kind) => j[kind] as int?;
  Iterable<String> get kinds => ['jar_plain', 'jar_tap', 'milk'].where(j.containsKey);
  bool get water => j.containsKey('jar_plain') || j.containsKey('jar_tap');
  bool get milk => j.containsKey('milk');
  String get sells => water && milk ? 'Water and milk' : milk ? 'Milk' : 'Water';
  int amount(String kind, int qty) => kind == 'milk' ? (this[kind] ?? 0) * qty ~/ 2 : (this[kind] ?? 0) * qty;
}

extension type VendorCard(Json j) {
  String get name => j['name'] as String? ?? 'Vendor';
  String get code => j['code'] as String? ?? '';
  String? get phone => j['phone'] as String?;
  String? get address => j['address'] as String?;
  String? get upiId => j['upiId'] as String?;
  bool get paused => j['paused'] as bool;
  bool get immediateOn => j['immediateOn'] as bool;
  int get immediateFee => j['immediateFee'] as int;
  String get window => '${clock(j['windowFrom'] as String)} to ${clock(j['windowTo'] as String)}';
  Prices get prices => Prices(j['prices'] as Json);
  double? get km => (j['km'] as num?)?.toDouble();
  int? get accountId => j['accountId'] as int?;
}

extension type OrderView(Json j) {
  int get id => j['id'] as int;
  String get date => j['date'] as String;
  bool get immediate => j['immediate'] as bool;
  String? get dueBy => j['dueBy'] as String?;
  int get fee => j['fee'] as int;
  String get status => j['status'] as String;
  List<Item> get items => _list(j['items']).map(Item.new).toList();
  int get total => items.fold(fee, (s, i) => s + (i.kind == 'milk' ? i.qty * (i.j['price'] as int) ~/ 2 : i.qty * (i.j['price'] as int)));
}

/// What happens tomorrow: coming, skipped, holiday, or none when nothing is planned.
extension type Tomorrow(Json j) {
  String get date => j['date'] as String;
  String get state => j['state'] as String;
  List<Item> get items => _list(j['items']).map(Item.new).toList();
}

extension type Account(Json j) {
  int get id => j['id'] as int;
  bool get active => j['status'] == 'active';
  int get balance => j['balance'] as int;
  String? get next => j['next'] as String?;
  String? get today => j['today'] as String?;
  VendorCard get vendor => VendorCard(j['vendor'] as Json);
  Tomorrow get tomorrow => Tomorrow(j['tomorrow'] as Json);
  List<PlanLine> get plan => _list(j['plan']).map(PlanLine.new).toList();
  List<OrderView> get orders => _list(j['orders']).map(OrderView.new).toList();
}

extension type Me(Json j) {
  String? get name => j['name'] as String?;
  String? get address => j['address'] as String?;
  String? get pincode => j['pincode'] as String?;
  double? get lat => (j['lat'] as num?)?.toDouble();
  double? get lng => (j['lng'] as num?)?.toDouble();
  String get date => j['date'] as String;
  List<Account> get accounts => _list(j['accounts']).map(Account.new).toList();
  List<Account> get active => accounts.where((a) => a.active).toList();

  /// Vendors that can bring something within the hour right now.
  List<Account> get quick => active.where((a) => a.vendor.immediateOn && !a.vendor.paused).toList();
}

extension type HisabItem(Json j) implements Item {
  int get amount => j['amount'] as int;
  bool get delivered => j['status'] == 'delivered';
  String get at => clockAt(j['at'] as String);
}

extension type HisabDay(Json j) {
  String get date => j['date'] as String;
  String get state => j['state'] as String;
  List<HisabItem> get items => _list(j['items']).map(HisabItem.new).toList();
  List<Item> get coming => _list(j['coming']).map(Item.new).toList();
}

extension type HisabLine(Json j) implements Item {
  int get price => j['price'] as int;
  int get amount => j['amount'] as int;
}

extension type Payment(Json j) {
  int get id => j['id'] as int;
  int get amount => j['amount'] as int;
  String get date => j['date'] as String;
  String get method => j['method'] == 'upi' ? 'UPI' : 'cash';
  bool get confirmed => j['status'] == 'confirmed';
}

extension type Hisab(Json j) {
  String get month => j['month'] as String;
  List<HisabDay> get days => _list(j['days']).map(HisabDay.new).toList();
  List<HisabLine> get lines => _list(j['lines']).map(HisabLine.new).toList();
  List<Payment> get payments => _list(j['payments']).map(Payment.new).toList();
  int get previous => j['previous'] as int;
  int get received => j['received'] as int;
  int get toPay => j['toPay'] as int;
  int? get jars => j['jars'] as int?;
  int? get balance => j['balance'] as int?;
  String? get skipFrom => j['skipFrom'] as String?;
}
