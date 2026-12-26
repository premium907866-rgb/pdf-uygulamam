import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:pdfrx/pdfrx.dart';

// Kucuk resimler okuyucuyla ayni motorla cizilir: sayfa dondurmesi aynen gorunur.
Future<Uint8List?> renderPagePng(PdfPage page, double scale) async {
  final img = await page.render(fullWidth: page.width * scale, fullHeight: page.height * scale);
  if (img == null) return null;
  try {
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(img.pixels, img.width, img.height, ui.PixelFormat.bgra8888, done.complete);
    final image = await done.future;
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data?.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  } finally {
    img.dispose();
  }
}
