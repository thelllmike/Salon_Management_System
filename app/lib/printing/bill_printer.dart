import 'dart:convert';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../core/api.dart';
import '../core/config.dart';
import '../core/format.dart';
import '../core/session.dart';

const _methods = {'cash': 'Cash', 'card': 'Card', 'bank': 'Bank transfer', 'other': 'Other'};

/// Builds the 80 mm receipt. Kept separate from printing so it can be tested.
Future<Uint8List> buildBillPdf({required Json invoice, required Json appointment, required Json business, bool compress = true}) async {
  final doc = pw.Document(compress: compress, title: 'Bill ${invoice['code']}', author: AppConfig.appName, creator: AppConfig.poweredBy);
  final c = (appointment['customers'] as Map?) ?? const {};
  final lines = rows(invoice['invoice_lines']);
  final pays = rows(invoice['payments']);
  final staff = {
    for (final x in rows(appointment['appointment_services']))
      for (final st in rows(x['service_staff'])) s((st['employees'] as Map?)?['full_name']),
  }..remove('');
  final total = n(invoice['total']), paid = n(invoice['paid']);
  final created = salonTime(invoice['created_at']);
  Uint8List? logo;
  try {
    final b64 = business['logo'];
    logo = b64 is String && b64.isNotEmpty ? base64Decode(b64) : null;
  } catch (_) {}

  pw.Widget row(String a, String b, {bool bold = false, double size = 8.5}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(child: pw.Text(a, style: pw.TextStyle(fontSize: size, fontWeight: bold ? pw.FontWeight.bold : null))),
          pw.SizedBox(width: 6),
          pw.Text(b, style: pw.TextStyle(fontSize: size, fontWeight: bold ? pw.FontWeight.bold : null)),
        ]),
      );
  final rule = pw.Container(margin: const pw.EdgeInsets.symmetric(vertical: 4), height: 0.6, color: PdfColors.grey600);

  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.roll80.copyWith(marginLeft: 4 * PdfPageFormat.mm, marginRight: 4 * PdfPageFormat.mm, marginTop: 4 * PdfPageFormat.mm, marginBottom: 6 * PdfPageFormat.mm),
    build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      if (logo != null) ...[
        pw.Center(child: pw.Image(pw.MemoryImage(logo), height: 18 * PdfPageFormat.mm, fit: pw.BoxFit.contain)),
        pw.SizedBox(height: 4),
      ],
      pw.Text(s(business['name']), textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
      if (s(business['address']).isNotEmpty) pw.Text(s(business['address']), textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 8)),
      if (s(business['phone']).isNotEmpty) pw.Text('Tel: ${business['phone']}', textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 8)),
      rule,
      row('Bill', s(invoice['code']), bold: true),
      row('Date', '${fDate(created)} ${hm(created)}'),
      row('Customer', s(c['full_name'])),
      if (s(c['phone']).isNotEmpty) row('Phone', s(c['phone'])),
      if (staff.isNotEmpty) row('Served by', staff.join(', ')),
      rule,
      for (final l in lines) ...[
        row(s(l['description']), rs(n(l['price']))),
        if (n(l['discount']) > 0) row('   Discount', '-${rs(n(l['discount']))}', size: 8),
      ],
      rule,
      row('Subtotal', rs(n(invoice['subtotal']))),
      if (n(invoice['discount']) > 0) row('Bill discount', '-${rs(n(invoice['discount']))}'),
      row('TOTAL', rs(total), bold: true, size: 11),
      pw.SizedBox(height: 3),
      for (final p in pays)
        row('${p['kind'] == 'advance' ? 'Advance' : p['kind'] == 'refund' ? 'Refund' : 'Paid'} (${_methods[p['method']] ?? p['method']})',
            '${p['kind'] == 'refund' ? '-' : ''}${rs(n(p['amount']))}'),
      row(total - paid > 0 ? 'BALANCE DUE' : 'Balance', rs(total - paid), bold: true),
      rule,
      if (s(business['receipt_footer']).isNotEmpty)
        pw.Text(s(business['receipt_footer']), textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 8.5)),
      pw.SizedBox(height: 8),
      pw.Text(AppConfig.poweredBy, textAlign: pw.TextAlign.center, style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
      pw.UrlLink(
        destination: 'https://${AppConfig.website}',
        child: pw.Text(AppConfig.website, textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700)),
      ),
    ]),
  ));
  return doc.save();
}

/// Opens the system print dialog (thermal printer or PDF).
Future<void> printBill(Json invoice, Json appointment) async {
  final bytes = await buildBillPdf(invoice: invoice, appointment: appointment, business: Session.instance.business);
  await Printing.layoutPdf(name: 'Bill ${invoice['code']}', format: PdfPageFormat.roll80, onLayout: (_) async => bytes);
}
