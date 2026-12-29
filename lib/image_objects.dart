// Okuyucuda sayfanin ustune konan, sabitlenene kadar tasinabilen gorseller.
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'page_copy.dart';
import 'postit.dart' show PostItHub;

class PImg {
  Uint8List bytes;
  int page;
  double cx, cy; // merkez, sayfaya gore 0..1
  double w; // genislik / sayfa genisligi
  double ar; // en / boy
  double rot;
  bool cover; // altini beyazla kapat
  PImg({required this.bytes, required this.page, required this.cx, required this.cy, required this.w, required this.ar, this.rot = 0, this.cover = false});

  PImg copy() => PImg(bytes: bytes, page: page, cx: cx + 0.04, cy: cy + 0.04, w: w, ar: ar, rot: rot, cover: cover);
}

class ImgController extends ChangeNotifier {
  final List<PImg> items = [];
  PImg? sel;
  void changed() => notifyListeners();
}

// Syncfusion yalniz JPEG ve PNG okur; digerleri PNG'ye cevrilir.
Future<(Uint8List, double)> prepareImage(Uint8List b) async {
  final codec = await ui.instantiateImageCodec(b);
  final img = (await codec.getNextFrame()).image;
  final ar = img.width / img.height;
  final jpeg = b.length > 2 && b[0] == 0xFF && b[1] == 0xD8;
  final png = b.length > 2 && b[0] == 0x89 && b[1] == 0x50;
  var out = b;
  if (!jpeg && !png) {
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    out = bd!.buffer.asUint8List();
  }
  img.dispose();
  return (out, ar);
}

typedef ImgJob = ({int page, double cx, double cy, double w, double ar, double rot, bool cover, Uint8List bytes});

ImgJob imgJob(PImg m) => (page: m.page, cx: m.cx, cy: m.cy, w: m.w, ar: m.ar, rot: m.rot, cover: m.cover, bytes: m.bytes);

Future<Uint8List> burnImages(Uint8List pdf, List<ImgJob> jobs) => Isolate.run(() async {
      final doc = sf.PdfDocument(inputBytes: pdf);
      try {
        for (final j in jobs) {
          final i = j.page - 1;
          if (i < 0 || i >= doc.pages.count) continue;
          final page = doc.pages[i];
          final g = page.graphics;
          final st = g.save();
          final view = uprightGraphics(g, page.size, page.rotation.index);
          final w = j.w * view.width;
          final h = w / j.ar;
          g.translateTransform(j.cx * view.width, j.cy * view.height);
          g.rotateTransform(j.rot * 180 / math.pi);
          final r = Rect.fromLTWH(-w / 2, -h / 2, w, h);
          if (j.cover) {
            g.drawRectangle(brush: sf.PdfSolidBrush(sf.PdfColor(255, 255, 255)), bounds: r.inflate(2));
          }
          g.drawImage(sf.PdfBitmap(j.bytes), r);
          g.restore(st);
        }
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });

class ImageLayer extends StatelessWidget {
  final ImgController controller;
  final int page;
  final int pages;
  final Size pageSize;
  final VoidCallback onSelect;

  const ImageLayer({super.key, required this.controller, required this.page, required this.pages, required this.pageSize, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final list = [for (final m in controller.items) if (m.page == page) m];
        if (list.isEmpty) return const SizedBox.shrink();
        return Stack(
          clipBehavior: Clip.none,
          children: [
            for (final m in list)
              _ImgView(key: ObjectKey(m), c: controller, m: m, pages: pages, pageSize: pageSize, onSelect: onSelect),
          ],
        );
      },
    );
  }
}

class _ImgView extends StatefulWidget {
  final ImgController c;
  final PImg m;
  final int pages;
  final Size pageSize;
  final VoidCallback onSelect;

  const _ImgView({super.key, required this.c, required this.m, required this.pages, required this.pageSize, required this.onSelect});

  @override
  State<_ImgView> createState() => _ImgViewState();
}

class _ImgViewState extends State<_ImgView> {
  final Map<int, Offset> _pp = {};
  int _mode = 0; // 0 tasi, 1 buyut, 2 dondur
  Offset _center = Offset.zero; // resmin ekrandaki merkezi
  Offset _v0 = const Offset(1, 0);
  double _w0 = 0.4;
  double _r0 = 0;

  PImg get m => widget.m;

  Offset _turn(Offset o, double a) => Offset(o.dx * math.cos(a) - o.dy * math.sin(a), o.dx * math.sin(a) + o.dy * math.cos(a));

  void _start2() {
    final l = _pp.values.take(2).toList();
    _v0 = l[1] - l[0];
    _w0 = m.w;
    _r0 = m.rot;
    _mode = 0;
  }

  void _down(PointerDownEvent e, Size box, double pad) {
    PostItHub.busy = true;
    _pp[e.pointer] = e.position;
    if (_pp.length == 2) {
      _start2();
      return;
    }
    final wasSel = identical(widget.c.sel, m);
    widget.c.sel = m;
    widget.c.changed();
    widget.onSelect();
    _mode = 0;
    final p = e.localPosition;
    if (wasSel) {
      if ((p - Offset(box.width - pad, box.height - pad)).distance <= pad * 1.2) _mode = 1;
      if ((p - Offset(box.width - pad, pad)).distance <= pad * 1.2) _mode = 2;
    }
    if (_mode != 0) {
      final rel = p - Offset(box.width / 2, box.height / 2);
      _center = e.position - _turn(rel, m.rot);
      _v0 = e.position - _center;
      _w0 = m.w;
      _r0 = m.rot;
    }
  }

  void _move(PointerMoveEvent e) {
    if (!_pp.containsKey(e.pointer)) return;
    _pp[e.pointer] = e.position;
    if (_pp.length >= 2) {
      final l = _pp.values.take(2).toList();
      final v = l[1] - l[0];
      m.w = (_w0 * v.distance / math.max(_v0.distance, 1.0)).clamp(0.05, 1.5).toDouble();
      m.rot = _r0 + v.direction - _v0.direction;
    } else if (_mode == 0) {
      // Surukleme sirasinda sayfa disina cikabilir; birakinca sayfaya oturur.
      m.cx = (m.cx + e.delta.dx / widget.pageSize.width).clamp(-0.6, 1.6).toDouble();
      m.cy = (m.cy + e.delta.dy / widget.pageSize.height).clamp(-0.6, 1.6).toDouble();
    } else {
      final v = e.position - _center;
      if (_mode == 1) {
        m.w = (_w0 * v.distance / math.max(_v0.distance, 1.0)).clamp(0.05, 1.5).toDouble();
      } else {
        m.rot = _r0 + v.direction - _v0.direction;
      }
    }
    widget.c.changed();
  }

  void _up(PointerEvent e) {
    _pp.remove(e.pointer);
    if (_pp.isEmpty) {
      if (_mode == 0) _settle();
      _mode = 0;
      Future.microtask(() => PostItHub.busy = false);
    }
  }

  // Merkez sayfadan ciktiysa komsu sayfaya gecer; resim tamamen sayfanin icinde kalir.
  void _settle() {
    if ((m.cy > 1 || m.cx > 1) && m.page < widget.pages) {
      m.page++;
      if (m.cy > 1) {
        m.cy -= 1;
      } else {
        m.cx -= 1;
      }
    } else if ((m.cy < 0 || m.cx < 0) && m.page > 1) {
      m.page--;
      if (m.cy < 0) {
        m.cy += 1;
      } else {
        m.cx += 1;
      }
    }
    final ps = widget.pageSize;
    final w = m.w * ps.width, h = w / m.ar;
    final c = math.cos(m.rot).abs(), s = math.sin(m.rot).abs();
    final hx = math.min(0.5, (w * c + h * s) / 2 / ps.width);
    final hy = math.min(0.5, (w * s + h * c) / 2 / ps.height);
    m.cx = m.cx.clamp(hx, 1 - hx).toDouble();
    m.cy = m.cy.clamp(hy, 1 - hy).toDouble();
    widget.c.changed();
  }

  Widget _handle(IconData icon, double d) => IgnorePointer(
        child: Container(
          width: d,
          height: d,
          decoration: const BoxDecoration(color: Color(0xFF1E88FF), shape: BoxShape.circle),
          child: Icon(icon, size: d * 0.6, color: Colors.white),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final pw = widget.pageSize.width;
    final ph = widget.pageSize.height;
    final w = m.w * pw;
    final h = w / m.ar;
    const d = 32.0;
    const pad = d / 2;
    final selected = identical(widget.c.sel, m);
    final box = Size(w + d, h + d);
    return Positioned(
      left: m.cx * pw - box.width / 2,
      top: m.cy * ph - box.height / 2,
      width: box.width,
      height: box.height,
      child: Transform.rotate(
        angle: m.rot,
        child: Listener(
          onPointerDown: (e) => _down(e, box, pad),
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onScaleStart: (_) {},
            onScaleUpdate: (_) {},
            child: Stack(
              children: [
                Positioned(
                  left: pad,
                  top: pad,
                  width: w,
                  height: h,
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(border: selected ? Border.all(color: const Color(0xFF1E88FF), width: 2) : null),
                    child: ColoredBox(
                      color: m.cover ? Colors.white : Colors.transparent,
                      child: Image.memory(m.bytes, fit: BoxFit.fill, gaplessPlayback: true),
                    ),
                  ),
                ),
                if (selected) Positioned(right: 0, bottom: 0, child: _handle(Icons.open_in_full_rounded, d)),
                if (selected) Positioned(right: 0, top: 0, child: _handle(Icons.rotate_right_rounded, d)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
