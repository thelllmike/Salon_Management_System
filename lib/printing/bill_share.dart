import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/offline/overlay.dart' show normPhone;
import '../core/offline/store.dart' show newUuid;
import '../core/session.dart';
import 'bill_printer.dart';

/// Where saved bills go: Downloads > Clever POS Bills (or the app's own
/// documents folder if Downloads cannot be used).
Future<Directory> billsFolder() async {
  Directory? base;
  try {
    base = await getDownloadsDirectory();
  } catch (_) {}
  base ??= await getApplicationDocumentsDirectory();
  final d = Directory('${base.path}${Platform.pathSeparator}Clever POS Bills');
  await d.create(recursive: true);
  return d;
}

/// Saves the bill as a PDF file and returns it.
Future<File> saveBillPdf(Json invoice, Json appointment) async {
  final bytes = await buildBillPdf(invoice: invoice, appointment: appointment, business: Session.instance.business);
  final who = s((appointment['customers'] as Map?)?['full_name']);
  final name = 'Bill ${invoice['code']}${who.isEmpty ? '' : ' - $who'}'.replaceAll(RegExp(r'[^A-Za-z0-9 ._-]'), '').trim();
  final f = File('${(await billsFolder()).path}${Platform.pathSeparator}$name.pdf');
  await f.writeAsBytes(bytes, flush: true);
  // Use the real place on disk (the app's Downloads is a link to the user's
  // Downloads), so other apps such as WhatsApp may read the file when pasted.
  try {
    return File(await f.resolveSymbolicLinks());
  } catch (_) {
    return f;
  }
}

const _files = MethodChannel('clever/files');

/// Puts the file itself on the clipboard, so it can be pasted into a chat.
/// Returns false when this computer does not allow it.
Future<bool> copyFileToClipboard(File f) async {
  try {
    if (Platform.isMacOS) return await _files.invokeMethod<bool>('copyFile', f.path) ?? false;
    final ProcessResult r;
    if (Platform.isWindows) {
      r = await Process.run('powershell', ['-NoProfile', '-Command', 'Set-Clipboard -LiteralPath "${f.path}"']);
    } else {
      return false;
    }
    return r.exitCode == 0;
  } catch (_) {
    return false;
  }
}

/// Sri Lankan mobile number in WhatsApp form (94XXXXXXXXX), or null.
String? waPhone(String? phone) {
  final p = normPhone(phone ?? '');
  if (p.length != 10 || !p.startsWith('07')) return null;
  return '94${p.substring(1)}';
}

/// Uploads the bill to the salon's private "bills" storage and returns a
/// private link valid for one year, or null with [why] set when it cannot.
Future<(String?, String?)> billLink(File pdf, Json invoice) async {
  final biz = s(Session.instance.business['id']);
  final name = 'Bill-${s(invoice['code']).replaceAll(RegExp(r'[^A-Za-z0-9-]'), '')}.pdf';
  final path = '$biz/${newUuid()}/$name';
  try {
    final bucket = db.storage.from('bills');
    await bucket.uploadBinary(path, await pdf.readAsBytes(), fileOptions: const FileOptions(contentType: 'application/pdf'))
        .timeout(const Duration(seconds: 20));
    final url = await bucket.createSignedUrl(path, 365 * 24 * 60 * 60).timeout(const Duration(seconds: 15));
    return (url, null);
  } catch (e) {
    final m = '$e';
    if (m.contains('Bucket not found') || m.contains('not found')) {
      return (null, 'Bill links are not set up yet: run supabase/08_bill_links.sql in the Supabase SQL Editor once.');
    }
    if (m.contains('row-level security') || m.contains('Unauthorized') || m.contains('403')) {
      return (null, 'Bill links are not allowed yet: run supabase/08_bill_links.sql in the Supabase SQL Editor once.');
    }
    return (null, 'The bill link could not be made (no internet?).');
  }
}

String billMessage(Json invoice, Json appointment, {String? link}) {
  final b = Session.instance.business;
  final first = s((appointment['customers'] as Map?)?['full_name']).split(' ').first;
  final total = n(invoice['total']), paid = n(invoice['paid']);
  return [
    'Hi${first.isEmpty || first == 'Walk-in' ? '' : ' $first'},',
    'Thank you for visiting ${s(b['name'])}.',
    'Bill ${invoice['code']}: ${rs(total)}${total - paid > 0 ? ' (balance ${rs(total - paid)})' : ' (paid)'}.',
    if (link != null) 'Your bill (PDF): $link' else 'Your bill is attached as a PDF.',
  ].join('\n');
}

/// Opens the WhatsApp chat with the message typed in. Desktop WhatsApp first,
/// then WhatsApp Web in the browser.
Future<bool> openWhatsApp(String waNumber, String text) async {
  final t = Uri.encodeComponent(text);
  try {
    if (await launchUrl(Uri.parse('whatsapp://send?phone=$waNumber&text=$t'))) return true;
  } catch (_) {}
  return launchUrl(Uri.parse('https://wa.me/$waNumber?text=$t'), mode: LaunchMode.externalApplication);
}

/// Shows the saved file in Finder / File Explorer.
Future<void> showInFolder(File f) async {
  try {
    if (Platform.isMacOS) {
      await _files.invokeMethod<bool>('reveal', f.path);
      return;
    }
    if (Platform.isWindows) {
      await Process.run('explorer', ['/select,', f.path]);
      return;
    }
  } catch (_) {}
  await launchUrl(Uri.file(f.parent.path));
}
