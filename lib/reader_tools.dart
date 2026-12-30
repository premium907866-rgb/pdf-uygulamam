// Okuma araclari: iki sayfa yerlesimi, kenar bosluklarini atlama, otomatik kaydirma, cift sayfayi bolme.
import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'page_copy.dart' show pageOrientation;

// Yatay tutusta sayfalar ikiser ikiser yan yana.
PdfPageLayout twoUpLayout(List<PdfPage> pages, PdfViewerParams params) {
  final m = params.margin;
  var side = 0.0;
  for (final p in pages) {
    side = math.max(side, p.width);
  }
  final rects = <Rect>[];
  var y = m;
  for (var i = 0; i < pages.length; i += 2) {
    final a = pages[i];
    final b = i + 1 < pages.length ? pages[i + 1] : null;
    final h = math.max(a.height, b?.height ?? 0.0);
    rects.add(Rect.fromLTWH(m + side - a.width, y + (h - a.height) / 2, a.width, a.height));
    if (b != null) rects.add(Rect.fromLTWH(m * 2 + side, y + (h - b.height) / 2, b.width, b.height));
    y += h + m;
  }
  return PdfPageLayout(pageLayouts: rects, documentSize: Size(side * 2 + m * 3, y));
}

Matrix4 _matrix(double z, double tx, double ty) {
  final m = Matrix4.identity();
  m.storage[0] = z;
  m.storage[5] = z;
  m.storage[10] = z;
  m.storage[12] = tx;
  m.storage[13] = ty;
  return m;
}

// Sayfadaki yazi ve cizimlerin kapladigi alan (0..1); bos sayfada null.
Future<Rect?> _contentBounds(PdfPage page) async {
  const w = 240.0;
  final h = w * page.height / page.width;
  final img = await page.render(fullWidth: w, fullHeight: h);
  if (img == null) return null;
  try {
    final px = img.pixels;
    final iw = img.width, ih = img.height;
    final cols = List<int>.filled(iw, 0), rows = List<int>.filled(ih, 0);
    for (var y = 0; y < ih; y++) {
      for (var x = 0; x < iw; x++) {
        final i = (y * iw + x) * 4;
        if (px[i] + px[i + 1] + px[i + 2] < 690) {
          cols[x]++;
          rows[y]++;
        }
      }
    }
    var l = 0, r = iw - 1, t = 0, b = ih - 1;
    while (l < iw && cols[l] < 2) {
      l++;
    }
    while (r > l && cols[r] < 2) {
      r--;
    }
    while (t < ih && rows[t] < 2) {
      t++;
    }
    while (b > t && rows[b] < 2) {
      b--;
    }
    if (l >= r || t >= b) return null;
    return Rect.fromLTRB(l / iw, t / ih, (r + 1) / iw, (b + 1) / ih);
  } finally {
    img.dispose();
  }
}

// Gorunumu sayfanin yazili kismina yaklastirir. Yazi bulunamazsa false.
Future<bool> fitContent(PdfViewerController c, int pageNumber, {required bool paged}) async {
  if (!c.isReady || pageNumber < 1 || pageNumber > c.pages.length) return false;
  final b = await _contentBounds(c.pages[pageNumber - 1]);
  if (b == null || !c.isReady) return false;
  final r = c.layout.pageLayouts[pageNumber - 1];
  final box = Rect.fromLTRB(
      r.left + b.left * r.width - 4, r.top + b.top * r.height, r.left + b.right * r.width + 4, r.top + b.bottom * r.height);
  final view = c.viewSize;
  var z = view.width / box.width;
  if (paged) z = math.min(z, view.height / box.height);
  z = math.min(z, view.width / r.width * 3);
  final z0 = c.value.storage[0];
  final cy = paged ? box.center.dy : (view.height / 2 - c.value.storage[13]) / z0;
  await c.goTo(_matrix(z, view.width / 2 - box.center.dx * z, view.height / 2 - cy * z));
  return true;
}

// Otomatik kaydirma cubugu; parmak ekrandayken bekler, belge sonunda durur.
class AutoScrollBar extends StatefulWidget {
  final PdfViewerController controller;
  final bool Function() touching;
  final VoidCallback onClose;
  const AutoScrollBar({super.key, required this.controller, required this.touching, required this.onClose});

  @override
  State<AutoScrollBar> createState() => _AutoScrollBarState();
}

class _AutoScrollBarState extends State<AutoScrollBar> {
  static double _speed = 40; // ekran noktasi / saniye
  Timer? _t;
  bool _paused = false;
  DateTime _last = DateTime.now();

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 16), (_) => _tick());
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _tick() {
    final now = DateTime.now();
    final dt = math.min(0.1, now.difference(_last).inMicroseconds / 1e6);
    _last = now;
    final c = widget.controller;
    if (_paused || widget.touching() || !c.isReady) return;
    final m = c.value;
    final z = m.storage[0];
    final end = c.viewSize.height - c.documentSize.height * z;
    var ty = m.storage[13] - _speed * dt;
    if (ty <= end) {
      ty = math.min(m.storage[13], end);
      setState(() => _paused = true);
    }
    c.value = _matrix(z, m.storage[12], ty);
  }

  Widget _btn(IconData icon, String tip, VoidCallback onTap) =>
      IconButton(tooltip: tip, icon: Icon(icon, color: Colors.white, size: 22), onPressed: onTap);

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Material(
        color: const Color(0xDD18233A),
        shape: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _btn(Icons.remove_rounded, 'Yavaşlat', () => setState(() => _speed = math.max(10.0, _speed - 10))),
              _btn(_paused ? Icons.play_arrow_rounded : Icons.pause_rounded, _paused ? 'Başlat' : 'Durdur', () {
                _last = DateTime.now();
                setState(() => _paused = !_paused);
              }),
              _btn(Icons.add_rounded, 'Hızlandır', () => setState(() => _speed = math.min(200.0, _speed + 10))),
              _btn(Icons.close_rounded, 'Kapat', widget.onClose),
            ],
          ),
        ),
      ),
    );
  }
}

// Yan yana iki sayfa olarak taranmis (yatay) sayfalari ikiye ayirir. Yatay sayfa yoksa null.
Future<Uint8List?> halveSpreads(Uint8List bytes) => Isolate.run(() async {
      final src = sf.PdfDocument(inputBytes: bytes);
      final out = sf.PdfDocument();
      try {
        var split = 0;
        for (var i = 0; i < src.pages.count; i++) {
          final page = src.pages[i];
          final rot = page.rotation;
          final side = rot.index.isOdd;
          final tpl = page.createTemplate();
          final w = tpl.size.width, h = tpl.size.height;
          final wide = (side ? h : w) > (side ? w : h);
          // Dondurulmus sayfada ekrandaki sol/sag, sayfanin kendi ekseninde karsiligi.
          final parts = !wide
              ? <Offset>[Offset.zero]
              : switch (rot.index) {
                  1 => <Offset>[Offset(0, h / 2), Offset.zero],
                  2 => <Offset>[Offset(w / 2, 0), Offset.zero],
                  3 => <Offset>[Offset.zero, Offset(0, h / 2)],
                  _ => <Offset>[Offset.zero, Offset(w / 2, 0)],
                };
          if (wide) split++;
          final size = !wide ? tpl.size : (side ? Size(w, h / 2) : Size(w / 2, h));
          for (final o in parts) {
            final sec = out.sections!.add();
            sec.pageSettings.orientation = pageOrientation(size);
            sec.pageSettings.size = size;
            sec.pageSettings.margins.all = 0;
            sec.pageSettings.rotate = rot;
            sec.pages.add().graphics.drawPdfTemplate(tpl, Offset(-o.dx, -o.dy));
          }
        }
        if (split == 0) return null;
        return Uint8List.fromList(await out.save());
      } finally {
        src.dispose();
        out.dispose();
      }
    });
