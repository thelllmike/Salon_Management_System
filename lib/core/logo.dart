import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'session.dart';

String? _lastB64;
Uint8List? _lastBytes;

/// The salon's logo as PNG bytes, or null when none is set.
Uint8List? salonLogo() {
  final b64 = Session.instance.business['logo'];
  if (b64 is! String || b64.isEmpty) return null;
  if (b64 != _lastB64) {
    try {
      _lastBytes = base64Decode(b64);
      _lastB64 = b64;
    } catch (_) {
      return null;
    }
  }
  return _lastBytes;
}

/// Shrinks a picture (PNG, JPG, …) so its longest side is at most [max]
/// pixels and returns it as base64 PNG, ready to save with the salon.
Future<String> logoForSaving(Uint8List picture, {int max = 256}) async {
  final probe = await ui.instantiateImageCodec(picture);
  final first = (await probe.getNextFrame()).image;
  final w = first.width, h = first.height;
  first.dispose();
  final scale = w > h ? max / w : max / h;
  final codec = scale >= 1
      ? await ui.instantiateImageCodec(picture)
      : await ui.instantiateImageCodec(picture, targetWidth: (w * scale).round(), targetHeight: (h * scale).round());
  final img = (await codec.getNextFrame()).image;
  final png = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  if (png == null) throw StateError('Could not read the picture.');
  return base64Encode(png.buffer.asUint8List());
}
