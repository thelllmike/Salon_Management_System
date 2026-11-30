import 'package:clever_salon_pos/printing/label_printer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('barcode labels build for stickers and A4 sheets', () async {
    final items = List.filled(30, const LabelItem(name: 'Loreal Shampoo 500 ml', code: '2012345678', price: 2450));
    final roll = await buildLabelsPdf(items.take(2).toList(), compress: false);
    final sheet = await buildLabelsPdf(items, size: LabelSize.a4Sheet, compress: false);
    expect(String.fromCharCodes(roll), contains('/Count 2'));
    expect(String.fromCharCodes(sheet), contains('/Count 2'), reason: '30 labels need 2 A4 pages');
  });
}
