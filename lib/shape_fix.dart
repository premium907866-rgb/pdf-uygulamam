import 'dart:math' as math;
import 'dart:ui';

// El ile cizilen cizgiyi duzgun sekle cevirir: duz cizgi, daire/elips, ucgen, dortgen.
// Girdi ve cikti sayfaya gore 0..1 koordinattir; sz sayfa boyutudur (oran korunur).
class ShapeFix {
  static List<Offset>? fix(List<Offset> pts, Size sz) {
    if (pts.length < 8 || sz.width <= 0 || sz.height <= 0) return null;
    final p = pts.map((o) => Offset(o.dx * sz.width, o.dy * sz.height)).toList();
    var len = 0.0;
    for (var i = 1; i < p.length; i++) {
      len += (p[i] - p[i - 1]).distance;
    }
    if (len < 40) return null;
    final first = p.first;
    final last = p.last;
    final chord = (last - first).distance;

    List<Offset> norm(List<Offset> l) =>
        l.map((o) => Offset(o.dx / sz.width, o.dy / sz.height)).toList();

    // 1) duz cizgi (yatay/dikeye yakinsa tam yatay/dikey yapilir)
    if (chord > 30) {
      var maxDev = 0.0;
      for (final q in p) {
        final d = _dist(q, first, last);
        if (d > maxDev) maxDev = d;
      }
      if (maxDev < 0.09 * chord) {
        var a = first;
        var b = last;
        final dx = (b.dx - a.dx).abs();
        final dy = (b.dy - a.dy).abs();
        if (dy < dx * 0.10) {
          final y = (a.dy + b.dy) / 2;
          a = Offset(a.dx, y);
          b = Offset(b.dx, y);
        } else if (dx < dy * 0.10) {
          final x = (a.dx + b.dx) / 2;
          a = Offset(x, a.dy);
          b = Offset(x, b.dy);
        }
        return norm([a, b]);
      }
    }

    // kapali sekil mi?
    if (chord > 0.35 * len) return null;

    var l = p.first.dx, r = p.first.dx, t = p.first.dy, b = p.first.dy;
    for (final q in p) {
      l = math.min(l, q.dx);
      r = math.max(r, q.dx);
      t = math.min(t, q.dy);
      b = math.max(b, q.dy);
    }
    final w = r - l;
    final h = b - t;
    if (w < 25 || h < 25) return null;

    // 2) elips / daire
    final cx = (l + r) / 2;
    final cy = (t + b) / 2;
    final a = w / 2;
    final bb = h / 2;
    final rs = <double>[];
    for (final q in p) {
      final dx = (q.dx - cx) / a;
      final dy = (q.dy - cy) / bb;
      rs.add(math.sqrt(dx * dx + dy * dy));
    }
    final mean = rs.reduce((x, y) => x + y) / rs.length;
    var varSum = 0.0;
    for (final v in rs) {
      varSum += (v - mean) * (v - mean);
    }
    final sd = math.sqrt(varSum / rs.length);
    if (sd < 0.10 && mean > 0.82 && mean < 1.18) {
      var ra = a;
      var rb = bb;
      if ((a - bb).abs() / math.max(a, bb) < 0.18) {
        ra = (a + bb) / 2;
        rb = ra;
      }
      final out = <Offset>[];
      for (var i = 0; i <= 64; i++) {
        final ang = 2 * math.pi * i / 64;
        out.add(Offset(cx + ra * math.cos(ang), cy + rb * math.sin(ang)));
      }
      return norm(out);
    }

    // 3) ucgen / dortgen (Douglas-Peucker ile kose sayisi)
    final s = _rdp(p, 0.04 * len);
    var v = s.length;
    if (v >= 2 && (s.last - s.first).distance < 0.3 * len) v -= 1;
    if (v == 3 || v == 4) {
      final out = s.sublist(0, v);
      if (v == 4) {
        // eksenlere yakin ise tam dikdortgen yap
        final xs = out.map((o) => o.dx).toList()..sort();
        final ys = out.map((o) => o.dy).toList()..sort();
        final aligned = (xs[1] - xs[0]).abs() < 0.3 * w &&
            (xs[3] - xs[2]).abs() < 0.3 * w &&
            (ys[1] - ys[0]).abs() < 0.3 * h &&
            (ys[3] - ys[2]).abs() < 0.3 * h;
        if (aligned) {
          return norm([
            Offset(l, t),
            Offset(r, t),
            Offset(r, b),
            Offset(l, b),
            Offset(l, t),
          ]);
        }
      }
      return norm([...out, out.first]);
    }
    return null;
  }

  static double _dist(Offset p, Offset a, Offset b) {
    final d = b - a;
    final l = d.distance;
    if (l == 0) return (p - a).distance;
    return (d.dx * (p.dy - a.dy) - d.dy * (p.dx - a.dx)).abs() / l;
  }

  static List<Offset> _rdp(List<Offset> pts, double eps) {
    if (pts.length < 3) return pts;
    var maxD = 0.0;
    var idx = 0;
    for (var i = 1; i < pts.length - 1; i++) {
      final d = _dist(pts[i], pts.first, pts.last);
      if (d > maxD) {
        maxD = d;
        idx = i;
      }
    }
    if (maxD > eps) {
      final left = _rdp(pts.sublist(0, idx + 1), eps);
      final right = _rdp(pts.sublist(idx), eps);
      return [...left.sublist(0, left.length - 1), ...right];
    }
    return [pts.first, pts.last];
  }
}
