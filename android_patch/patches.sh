#!/bin/bash
# Tek seferlik: Yakinlastirma penceresi.
python3 - <<'PYEOF'
import os
p = 'build_proj/lib/big_viewer.dart'
if not os.path.exists(p):
    print('YOK')
else:
    t = open(p, encoding='utf-8').read()
    ok = True
    if '_zoomWindow' in t:
        print('ATLANDI')
        ok = False
    def need(s):
        global ok
        if s not in t:
            print('BULUNAMADI', s[:60])
            ok = False
    A1 = '  bool _stylusOnly = false;\n'
    A2 = "        ('addpage', Icons.note_add_outlined,"
    A3 = '  Widget _penTop(BuildContext context) {'
    A4 = '            if (_busy)\n              Positioned.fill('
    for a in (A1, A2, A3, A4):
        need(a)
    if ok:
        fields = A1 + '  bool _zoomOn = false;\n  double _zx = 0.0;\n  double _zy = 0.03;\n  double _zoomZ = 3.0;\n'
        entry = "        ('zoomwin', Icons.zoom_in_rounded, _zoomOn ? 'Yakınlaştırma Penceresini Kapat' : 'Yakınlaştırma Penceresi', () {\n          if (_tool == _Tool.off) _setTool(_Tool.pen);\n          setState(() => _zoomOn = !_zoomOn);\n        }),\n" + A2
        code = '''  Widget _zoomWindow(BuildContext context) {
    return Positioned(
      left: 12,
      right: 12,
      bottom: 12 + MediaQuery.of(context).padding.bottom,
      child: ValueListenableBuilder<int>(
        valueListenable: _page,
        builder: (context, pn, _) {
          final sz = _pageSz[pn] ?? const Size(595, 842);
          final winW = MediaQuery.of(context).size.width - 24;
          const winH = 150.0;
          final wz = winW * _zoomZ;
          final hz = wz * sz.height / sz.width;
          final maxX = math.max(0.0, wz - winW);
          final maxY = math.max(0.0, hz - winH);
          final dx = (_zx * wz).clamp(0.0, maxX).toDouble();
          final dy = (_zy * hz).clamp(0.0, maxY).toDouble();
          final pageSize = Size(wz, hz);
          void move(double ax, double ay) {
            setState(() {
              _zx = (_zx + ax / wz).clamp(0.0, 1.0).toDouble();
              _zy = (_zy + ay / hz).clamp(0.0, 1.0).toDouble();
            });
          }
          Widget btn(IconData ic, VoidCallback f) => InkResponse(
                onTap: f,
                radius: 20,
                child: SizedBox(width: 36, height: 36, child: Icon(ic, size: 20, color: Colors.white)),
              );
          return Material(
            color: Colors.white,
            elevation: 10,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 36,
                  color: const Color(0xFF1A2347),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    children: [
                      btn(Icons.chevron_left_rounded, () => move(-winW * 0.4, 0)),
                      btn(Icons.chevron_right_rounded, () => move(winW * 0.4, 0)),
                      btn(Icons.keyboard_return_rounded, () {
                        setState(() {
                          _zx = 0;
                          _zy = (_zy + (winH * 0.7) / hz).clamp(0.0, 1.0).toDouble();
                        });
                      }),
                      btn(Icons.keyboard_arrow_up_rounded, () => move(0, -winH * 0.7)),
                      btn(Icons.keyboard_arrow_down_rounded, () => move(0, winH * 0.7)),
                      const Spacer(),
                      btn(Icons.remove_rounded, () => setState(() => _zoomZ = (_zoomZ - 0.5).clamp(1.5, 6.0).toDouble())),
                      Text('${_zoomZ.toStringAsFixed(1)}x', style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700)),
                      btn(Icons.add_rounded, () => setState(() => _zoomZ = (_zoomZ + 0.5).clamp(1.5, 6.0).toDouble())),
                      btn(Icons.close_rounded, () => setState(() => _zoomOn = false)),
                    ],
                  ),
                ),
                SizedBox(
                  width: winW,
                  height: winH,
                  child: Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      Positioned(
                        left: -dx,
                        top: -dy,
                        width: wz,
                        height: hz,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            const ColoredBox(color: Colors.white),
                            IgnorePointer(
                              child: PdfDocumentViewBuilder.file(
                                _view.path,
                                builder: (c2, document) {
                                  if (document == null) return const SizedBox.shrink();
                                  return PdfPageView(document: document, pageNumber: pn, alignment: Alignment.center);
                                },
                              ),
                            ),
                            ValueListenableBuilder<int>(
                              valueListenable: _tick,
                              builder: (c3, _, __) {
                                final items = _items[pn] ?? const <_Item>[];
                                return Listener(
                                  behavior: HitTestBehavior.opaque,
                                  onPointerDown: (e) => _pDown(e, pn, pageSize),
                                  onPointerMove: (e) => _pMove(e, pageSize),
                                  onPointerUp: (e) => _pUp(e),
                                  onPointerCancel: _pCancel,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      RepaintBoundary(child: CustomPaint(painter: _BInkPainter(items, _ver))),
                                      CustomPaint(
                                        painter: _BLivePainter(
                                          () => _livePage == pn ? _live : null,
                                          () => _livePage == pn ? _liveRect : null,
                                          _tick,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

'''
        t = t.replace(A1, fields, 1)
        t = t.replace(A2, entry, 1)
        t = t.replace(A3, code + A3, 1)
        t = t.replace(A4, '            if (_zoomOn && _tool != _Tool.off) _zoomWindow(context),\n' + A4, 1)
        open(p, 'w', encoding='utf-8').write(t)
        print('zoom penceresi eklendi')
PYEOF
