// Yakinlastirilmis yazma penceresi: sayfanin bir parcasi altta buyutulur,
// buraya buyuk yazilan sayfaya kucuk ve duzgun gecer (GoodNotes tarzi).
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import 'app_theme.dart';

// Yazi alaninin yuksekligi ve ustundeki dugme cubugu.
const double kZoomPadH = 190;
const double kZoomBarH = 44;

class ZoomBox {
  int page;
  double x, y; // sol ust kose, sayfaya gore 0..1
  double w; // genislik, sayfaya gore 0..1
  double lineX; // satir basi
  bool auto = true;
  ZoomBox(this.page, this.x, this.y, this.w) : lineX = x;

  // Pencerenin sayfada kapladigi alan.
  Rect rect(Size page, double padW) {
    final h = w * page.width * kZoomPadH / (padW * page.height);
    return Rect.fromLTWH(x, y, w, h);
  }
}

// Sayfayi tam boyda cizen ressamin yalniz pencereye dusen kismini gosterir.
class _Shift extends CustomPainter {
  final CustomPainter inner;
  final Offset off;
  final Size full;
  final int? version; // null: her seferinde yeniden cizilir
  _Shift(this.inner, this.off, this.full, [this.version]);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(-off.dx, -off.dy);
    inner.paint(canvas, full);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _Shift old) => version == null || old.version != version || old.off != off || old.full != full;
}

class ZoomPad extends StatefulWidget {
  final PdfPage page;
  final ZoomBox box;
  final ValueListenable<int> tick;
  final int Function() version;
  final CustomPainter Function() ink;
  final CustomPainter Function() live;
  // Olay, buyutulmus sayfanin koordinatlarina cevrilmis olarak verilir.
  final void Function(PointerDownEvent, Size) onDown;
  final void Function(PointerMoveEvent, Size) onMove;
  final void Function(PointerUpEvent, Size) onUp;
  final void Function(PointerCancelEvent) onCancel;
  final VoidCallback onLeft, onRight, onLine, onBigger, onSmaller, onAuto, onUndo, onClose;

  const ZoomPad({
    super.key,
    required this.page,
    required this.box,
    required this.tick,
    required this.version,
    required this.ink,
    required this.live,
    required this.onDown,
    required this.onMove,
    required this.onUp,
    required this.onCancel,
    required this.onLeft,
    required this.onRight,
    required this.onLine,
    required this.onBigger,
    required this.onSmaller,
    required this.onAuto,
    required this.onUndo,
    required this.onClose,
  });

  @override
  State<ZoomPad> createState() => _ZoomPadState();
}

class _ZoomPadState extends State<ZoomPad> {
  ui.Image? _img;
  Rect _imgRect = Rect.zero; // resmin sayfada kapladigi alan (0..1)
  String _key = '';
  int _job = 0;

  @override
  void dispose() {
    _job++;
    _img?.dispose();
    super.dispose();
  }

  // Sayfanin yalniz gorunen parcasi cizilir.
  Future<void> _render(Rect r, double padW, double dpr) async {
    final job = ++_job;
    final p = widget.page;
    final fullW = padW / r.width * dpr;
    final fullH = fullW * p.height / p.width;
    final img = await p.render(
      x: (r.left * fullW).round(),
      y: (r.top * fullH).round(),
      width: math.max(1, (padW * dpr).round()),
      height: math.max(1, (kZoomPadH * dpr).round()),
      fullWidth: fullW,
      fullHeight: fullH,
    );
    if (img == null) return;
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(img.pixels, img.width, img.height, ui.PixelFormat.bgra8888, done.complete);
    final image = await done.future;
    img.dispose();
    if (!mounted || job != _job) {
      image.dispose();
      return;
    }
    setState(() {
      _img?.dispose();
      _img = image;
      _imgRect = r;
    });
  }

  PointerDownEvent _down(PointerDownEvent e, Matrix4 m) => e.transformed(m);
  PointerMoveEvent _move(PointerMoveEvent e, Matrix4 m) => e.transformed(m);
  PointerUpEvent _up(PointerUpEvent e, Matrix4 m) => e.transformed(m);

  Matrix4 _map(PointerEvent e, Offset off) {
    final m = Matrix4.translationValues(off.dx, off.dy, 0);
    final t = e.transform;
    if (t != null) m.multiply(t);
    return m;
  }

  Widget _btn(IconData icon, String tip, VoidCallback onTap, {bool on = false}) => Expanded(
        child: IconButton(
          tooltip: tip,
          padding: EdgeInsets.zero,
          icon: Icon(icon, size: 22, color: on ? AppTheme.blue : AppTheme.text(context)),
          onPressed: onTap,
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 12,
      color: Theme.of(context).colorScheme.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: kZoomBarH,
            child: Row(
              children: [
                _btn(Icons.chevron_left_rounded, 'Sola', widget.onLeft),
                _btn(Icons.chevron_right_rounded, 'Sağa', widget.onRight),
                _btn(Icons.keyboard_return_rounded, 'Alt satır', widget.onLine),
                _btn(Icons.zoom_out_rounded, 'Alanı büyüt', widget.onBigger),
                _btn(Icons.zoom_in_rounded, 'Alanı küçült', widget.onSmaller),
                _btn(Icons.fast_forward_rounded, 'Otomatik ilerle', widget.onAuto, on: widget.box.auto),
                _btn(Icons.undo_rounded, 'Geri al', widget.onUndo),
                _btn(Icons.close_rounded, 'Kapat', widget.onClose),
              ],
            ),
          ),
          SizedBox(
            height: kZoomPadH,
            child: LayoutBuilder(builder: (context, c) {
              final padW = c.maxWidth;
              final p = widget.page;
              final r = widget.box.rect(Size(p.width, p.height), padW);
              final fullW = padW / r.width;
              final full = Size(fullW, fullW * p.height / p.width);
              final off = Offset(r.left * full.width, r.top * full.height);
              final dpr = math.min(2.0, MediaQuery.of(context).devicePixelRatio);
              final key = '${p.pageNumber} ${identityHashCode(p)} $r $padW';
              if (key != _key) {
                _key = key;
                _render(r, padW, dpr);
              }
              return Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (e) => widget.onDown(_down(e, _map(e, off)), full),
                onPointerMove: (e) => widget.onMove(_move(e, _map(e, off)), full),
                onPointerUp: (e) => widget.onUp(_up(e, _map(e, off)), full),
                onPointerCancel: widget.onCancel,
                child: ClipRect(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const ColoredBox(color: Colors.white),
                      if (_img != null)
                        Positioned(
                          left: _imgRect.left * full.width - off.dx,
                          top: _imgRect.top * full.height - off.dy,
                          width: _imgRect.width * full.width,
                          height: _imgRect.height * full.height,
                          child: RawImage(image: _img, fit: BoxFit.fill),
                        ),
                      ValueListenableBuilder<int>(
                        valueListenable: widget.tick,
                        builder: (_, __, ___) => Stack(fit: StackFit.expand, children: [
                          RepaintBoundary(child: CustomPaint(painter: _Shift(widget.ink(), off, full, widget.version()))),
                          CustomPaint(painter: _Shift(widget.live(), off, full)),
                        ]),
                      ),
                      // Otomatik ilerlemenin basladigi bolge.
                      if (widget.box.auto)
                        Positioned(
                          right: 0,
                          top: 0,
                          bottom: 0,
                          width: padW * 0.25,
                          child: const IgnorePointer(child: ColoredBox(color: Color(0x143F6BFF))),
                        ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}
