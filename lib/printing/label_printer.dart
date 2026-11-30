import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../core/format.dart';

/// Sticker sizes the labels can be printed on.
enum LabelSize {
  sticker50x25('Label printer: 50 × 25 mm stickers'),
  sticker38x25('Label printer: 38 × 25 mm stickers'),
  a4Sheet('A4 sticker sheet: 24 per page (3 × 8, 70 × 37 mm)');

  const LabelSize(this.label);
  final String label;
}

class LabelItem {
  const LabelItem({required this.name, required this.code, this.price});
  final String name, code;
  final num? price;
}

/// Barcode labels (Code 128, works with every USB barcode scanner).
Future<Uint8List> buildLabelsPdf(List<LabelItem> items, {LabelSize size = LabelSize.sticker50x25, bool showPrice = true, bool compress = true}) async {
  final doc = pw.Document(compress: compress, title: 'Barcode labels');
  const mm = PdfPageFormat.mm;

  pw.Widget label(LabelItem i, {double scale = 1}) => pw.Padding(
        padding: pw.EdgeInsets.symmetric(horizontal: 2 * mm, vertical: 1.5 * mm),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
          pw.Text(i.name, maxLines: 1, overflow: pw.TextOverflow.clip, textAlign: pw.TextAlign.center,
              style: pw.TextStyle(fontSize: 7 * scale, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 1 * mm),
          pw.Expanded(
            // Blank space either side (the "quiet zone") so scanners read it first time.
            child: pw.Padding(
              padding: pw.EdgeInsets.symmetric(horizontal: 2.5 * mm),
              child: pw.BarcodeWidget(
              barcode: pw.Barcode.code128(),
              data: i.code,
              drawText: true,
                textStyle: pw.TextStyle(fontSize: 6.5 * scale),
              ),
            ),
          ),
          if (showPrice && i.price != null && i.price! > 0)
            pw.Text(rs(i.price!), textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 7.5 * scale, fontWeight: pw.FontWeight.bold)),
        ]),
      );

  if (size == LabelSize.a4Sheet) {
    const cols = 3, perPage = 24;
    for (var start = 0; start < items.length; start += perPage) {
      final page = items.skip(start).take(perPage).toList();
      doc.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4.copyWith(marginLeft: 0, marginRight: 0, marginTop: 0, marginBottom: 0),
        build: (_) => pw.Wrap(children: [
          for (final i in page) pw.SizedBox(width: PdfPageFormat.a4.width / cols, height: 37 * mm, child: label(i, scale: 1.2)),
        ]),
      ));
    }
  } else {
    final w = size == LabelSize.sticker50x25 ? 50 * mm : 38 * mm;
    final fmt = PdfPageFormat(w, 25 * mm);
    for (final i in items) {
      doc.addPage(pw.Page(pageFormat: fmt, build: (_) => label(i)));
    }
  }
  return doc.save();
}

Future<void> printLabels(List<LabelItem> items, {LabelSize size = LabelSize.sticker50x25, bool showPrice = true}) async {
  final bytes = await buildLabelsPdf(items, size: size, showPrice: showPrice);
  await Printing.layoutPdf(name: 'Barcode labels', onLayout: (_) async => bytes);
}
