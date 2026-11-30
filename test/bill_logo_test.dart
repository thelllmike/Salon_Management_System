import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:clever_salon_pos/core/api.dart';
import 'package:clever_salon_pos/core/logo.dart';
import 'package:clever_salon_pos/printing/bill_printer.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures.dart';

/// A 600 x 300 purple test picture.
Future<Uint8List> picture() async {
  final rec = ui.PictureRecorder();
  ui.Canvas(rec).drawRect(const ui.Rect.fromLTWH(0, 0, 600, 300), ui.Paint()..color = const ui.Color(0xFF8E24AA));
  final img = await rec.endRecording().toImage(600, 300);
  return (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a large logo is shrunk to 256 px before saving', (t) async {
    final b64 = (await t.runAsync(() async => logoForSaving(await picture())))!;
    final img = (await t.runAsync(() async => (await (await ui.instantiateImageCodec(base64Decode(b64))).getNextFrame()).image))!;
    expect((img.width, img.height), (256, 128));
  });

  testWidgets('the bill shows the salon logo', (t) async {
    final fx = Fixtures();
    final b64 = (await t.runAsync(() async => logoForSaving(await picture())))!;
    final business = {...(sessionFor('owner')['business'] as Json), 'logo': b64};
    final withLogo = (await t.runAsync(() => buildBillPdf(
        invoice: fx.tables['invoices']!.first, appointment: fx.tables['appointments']![1], business: business, compress: false)))!;
    final without = (await t.runAsync(() => buildBillPdf(
        invoice: fx.tables['invoices']!.first, appointment: fx.tables['appointments']![1], business: sessionFor('owner')['business'] as Json, compress: false)))!;
    expect(latin1.decode(withLogo).contains('/Subtype/Image'), isTrue);
    expect(latin1.decode(without).contains('/Subtype/Image'), isFalse);
  });
}
