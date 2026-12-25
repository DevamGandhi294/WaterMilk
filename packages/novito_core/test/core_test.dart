import 'package:flutter_test/flutter_test.dart';
import 'package:novito_core/novito_core.dart';

void main() {
  test('money', () {
    expect(rupees(3000), '₹30');
    expect(rupees(3050), '₹30.50');
    expect(rupees(12000000), '₹1,20,000');
    expect(rupees(-20000), '-₹200');
    expect(paiseFrom('1,200.5'), 120050);
    expect(paiseFrom('0'), null);
    expect(paiseFrom('abc'), null);
    expect(plainRupees(12000000), '120000');
  });

  test('quantities', () {
    expect(itemText('jar_tap', 1), '1 jar with tap');
    expect(quantity('milk', 1), '500 ml');
    expect(quantity('milk', 2), '1 litre');
    expect(quantity('milk', 3), '1.5 litres');
    expect(Prices(const {'milk': 6000}).amount('milk', 3), 9000);
  });

  test('dates and times', () {
    expect(moveMonth('2026-12', 1), '2027-01');
    expect(relativeDay('2027-01-01', '2026-12-31'), 'tomorrow');
    expect(clock('00:05'), '12:05 AM');
    expect(clock('12:00'), '12 PM');
    expect(clockAt('2026-12-25T18:30:00.000Z'), '12 AM');
  });

  test('a vendor code is read from a link, a QR code or typing', () {
    expect(vendorCode(' shiv24 '), 'SHIV24');
    expect(vendorCode(joinLink('SHIV24')), 'SHIV24');
    expect(vendorCode('https://example.com/other'), null);
    expect(vendorCode(''), null);
  });
}
