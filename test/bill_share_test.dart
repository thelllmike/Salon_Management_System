import 'package:clever_salon_pos/printing/bill_share.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('WhatsApp numbers are made from Sri Lankan mobile numbers', () {
    expect(waPhone('0706034711'), '94706034711');
    expect(waPhone('070 603 4711'), '94706034711');
    expect(waPhone('+94 70 603 4711'), '94706034711');
    expect(waPhone('706034711'), '94706034711');
    expect(waPhone('0000000000'), isNull, reason: 'the walk-in guest has no real number');
    expect(waPhone('0112345678'), isNull, reason: 'landlines have no WhatsApp');
    expect(waPhone(null), isNull);
  });
}
