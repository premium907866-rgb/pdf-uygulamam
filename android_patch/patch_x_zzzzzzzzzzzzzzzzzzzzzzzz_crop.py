# Tarayici: otomatik kenar algilama + kirpma. Tolerant: eksik adim varsa dosya degismez.
import os
import sys

P = os.path.join(sys.argv[1], 'scan_studio.dart')

FUNC = '''// Basit otomatik kenar algilama: kucuk kopyada Otsu esigi ile parlak (kagit) bolgeyi bulur.
// Bulamazsa ya da belge zaten kadrajdaysa null doner.
Future<Uint8List?> _autoCrop(Uint8List src) async {
  final full = await _decode(src);
  try {
    final w0 = full.width;
    final h0 = full.height;
    const tw = 160;
    final th = math.max(1, (h0 * tw / w0).round());
    final codec = await ui.instantiateImageCodec(src, targetWidth: tw, targetHeight: th);
    final small = (await codec.getNextFrame()).image;
    final bd = await small.toByteData(format: ui.ImageByteFormat.rawRgba);
    small.dispose();
    if (bd == null) return null;
    final px = bd.buffer.asUint8List();
    final n = tw * th;
    if (px.length < n * 4) return null;
    final lum = List<int>.filled(n, 0);
    final hist = List<int>.filled(256, 0);
    for (var i = 0; i < n; i++) {
      final v = (px[i * 4] * 54 + px[i * 4 + 1] * 183 + px[i * 4 + 2] * 19) >> 8;
      lum[i] = v;
      hist[v]++;
    }
    var sum = 0.0;
    for (var i = 0; i < 256; i++) {
      sum += i * hist[i];
    }
    var sumB = 0.0;
    var wB = 0;
    var best = 0.0;
    var thr = 128;
    for (var t = 0; t < 256; t++) {
      wB += hist[t];
      if (wB == 0) continue;
      final wF = n - wB;
      if (wF == 0) break;
      sumB += t * hist[t];
      final mB = sumB / wB;
      final mF = (sum - sumB) / wF;
      final between = wB.toDouble() * wF * (mB - mF) * (mB - mF);
      if (between > best) {
        best = between;
        thr = t;
      }
    }
    final rows = List<int>.filled(th, 0);
    final cols = List<int>.filled(tw, 0);
    var bright = 0;
    for (var y = 0; y < th; y++) {
      for (var x = 0; x < tw; x++) {
        if (lum[y * tw + x] > thr) {
          rows[y]++;
          cols[x]++;
          bright++;
        }
      }
    }
    final frac = bright / n;
    if (frac < 0.12 || frac > 0.97) return null;
    var top = 0;
    var bottom = th - 1;
    var left = 0;
    var right = tw - 1;
    while (top < th && rows[top] < tw * 0.25) {
      top++;
    }
    while (bottom > top && rows[bottom] < tw * 0.25) {
      bottom--;
    }
    while (left < tw && cols[left] < th * 0.25) {
      left++;
    }
    while (right > left && cols[right] < th * 0.25) {
      right--;
    }
    if (top >= bottom || left >= right) return null;
    final cw = (right - left + 1) / tw;
    final ch = (bottom - top + 1) / th;
    if (cw * ch > 0.94 || cw * ch < 0.2) return null;
    final l = ((left / tw) - 0.012).clamp(0.0, 1.0).toDouble();
    final r = (((right + 1) / tw) + 0.012).clamp(0.0, 1.0).toDouble();
    final tp = ((top / th) - 0.012).clamp(0.0, 1.0).toDouble();
    final bt = (((bottom + 1) / th) + 0.012).clamp(0.0, 1.0).toDouble();
    final srcRect = Rect.fromLTRB(l * w0, tp * h0, r * w0, bt * h0);
    final ow = srcRect.width.round();
    final oh = srcRect.height.round();
    if (ow < 50 || oh < 50) return null;
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec);
    c.drawImageRect(
      full,
      srcRect,
      Rect.fromLTWH(0, 0, ow.toDouble(), oh.toDouble()),
      ui.Paint(),
    );
    final out = await rec.endRecording().toImage(ow, oh);
    final png = await _toPng(out);
    out.dispose();
    return png;
  } finally {
    full.dispose();
  }
}

'''

METHOD = '''  Future<void> _crop() async {
    if (_pages.isEmpty) return;
    final p = _pages[_cur];
    HapticFeedback.selectionClick();
    setState(() => _busy = true);
    try {
      final pv = p.prev;
      if (pv != null) {
        p.orig = pv;
        p.prev = null;
        p.out = await _applyFilter(p.orig, p.f, p.b);
      } else {
        final c = await _autoCrop(p.orig);
        if (c == null) {
          _msg('Kenar bulunamadı ya da belge zaten kadrajda.');
        } else {
          p.prev = p.orig;
          p.orig = c;
          p.out = await _applyFilter(c, p.f, p.b);
          _msg('Belge kırpıldı. Geri almak için tekrar dokun.');
        }
      }
    } catch (e) {
      _msg('Kırpılamadı: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

'''

BTN = '''              IconButton(
                tooltip: (has && _pages[_cur].prev != null) ? 'Kırpmayı geri al' : 'Otomatik kırp',
                icon: Icon(
                  (has && _pages[_cur].prev != null) ? Icons.undo_rounded : Icons.crop_rounded,
                  color: AppTheme.accent(context),
                ),
                onPressed: _busy || !has ? null : _crop,
              ),
'''

steps = [
    ('class _Pg {', FUNC + 'class _Pg {'),
    ('  double b;\n  _Pg(this.id, this.orig, this.out, this.f, this.b);',
     '  double b;\n  Uint8List? prev;\n  _Pg(this.id, this.orig, this.out, this.f, this.b);'),
    ('  void _delete() {', METHOD + '  void _delete() {'),
    ('      p.orig = await _rotate90(p.orig);', '      p.orig = await _rotate90(p.orig);\n      p.prev = null;'),
    ('              TextButton.icon(\n                onPressed: _busy || !has ? null : _applyAll,',
     BTN + '              TextButton.icon(\n                onPressed: _busy || !has ? null : _applyAll,'),
]

try:
    s = open(P, encoding='utf-8').read()
    ok = True
    for old, new in steps:
        if s.count(old) != 1:
            print('kirp: bulunamadi ->', old[:50].replace('\n', ' '))
            ok = False
            break
        s = s.replace(old, new)
    if ok:
        open(P, 'w', encoding='utf-8').write(s)
        print('kirp: tamam')
    else:
        print('kirp: eksik adim, dosya degismedi')
except Exception as e:
    print('kirp atlandi:', e)
