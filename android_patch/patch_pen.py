import os
import sys

P = os.path.join(sys.argv[1], 'big_viewer.dart')
s = open(P, encoding='utf-8').read()

HELP = r"""List<double> _penSegW(List<Offset> p, double w, int pen) {
  final n = p.length - 1;
  final out = List<double>.filled(n < 0 ? 0 : n, w);
  if (n < 1 || (pen != 1 && pen != 3)) return out;
  final raw = List<double>.filled(n, 1.0);
  for (var i = 0; i < n; i++) {
    final len = (p[i + 1] - p[i]).distance;
    raw[i] = 1.35 - 0.7 * (len / (w * 4)).clamp(0.0, 1.0).toDouble();
  }
  for (var i = 0; i < n; i++) {
    var sum = 0.0;
    var c = 0;
    for (var k = i - 2; k <= i + 2; k++) {
      if (k >= 0 && k < n) {
        sum += raw[k];
        c++;
      }
    }
    var f = sum / c;
    if (pen == 3) {
      final t = n == 1 ? 0.5 : i / (n - 1);
      final e = t < 1 - t ? t : 1 - t;
      f = f * 1.1 * (0.3 + 0.7 * (e / 0.15).clamp(0.0, 1.0).toDouble());
    }
    out[i] = w * f;
  }
  return out;
}

void _paintBStroke(Canvas canvas, Size size, _BStroke s) {"""

TEX = r"""  if (s.kind == 0 && s.pen != 0 && pts.length > 1) {
    final px = [for (final q in pts) Offset(q.dx * size.width, q.dy * size.height)];
    final w = s.widthFrac * size.width;
    if (s.pen == 2) {
      final path = Path()..moveTo(px[0].dx, px[0].dy);
      for (var i = 1; i < px.length; i++) {
        path.lineTo(px[i].dx, px[i].dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: color.a * 0.6)
          ..strokeWidth = w
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke,
      );
      canvas.drawPath(
        path.shift(const Offset(0.5, 0.4)),
        Paint()
          ..color = color.withValues(alpha: color.a * 0.35)
          ..strokeWidth = w * 0.7
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke,
      );
    } else {
      final ws = _penSegW(px, w, s.pen);
      for (var i = 0; i < px.length - 1; i++) {
        canvas.drawLine(
          px[i],
          px[i + 1],
          Paint()
            ..color = color
            ..strokeWidth = ws[i]
            ..strokeCap = StrokeCap.round,
        );
      }
    }
    return;
  }
  final paint = Paint()
    ..color = color
    ..strokeWidth = s.widthFrac * size.width
"""

BURN_ELSE_OLD = "          } else {\n            for (int i = 1; i < n; i++) {\n              g.drawLine(\n                pen,\n"
BURN_ELSE_NEW = ("          } else {\n            List<double>? sw;\n            if (kind == 0 && (penT == 1 || penT == 3)) {\n"
                 "              sw = _penSegW([for (var i = 0; i < n; i++) Offset(xs[i * 2] * pw, xs[i * 2 + 1] * ph)], wf * pw, penT);\n            }\n"
                 "            for (int i = 1; i < n; i++) {\n              if (sw != null) pen.width = sw[i - 1];\n              g.drawLine(\n                pen,\n")

pairs = [
    ("  _BStroke(this.pts, this.color, this.widthFrac, this.kind);", "  int pen = 0;\n  _BStroke(this.pts, this.color, this.widthFrac, this.kind);"),
    ("'w': it.widthFrac, 'k': it.kind};", "'w': it.widthFrac, 'k': it.kind, if (it.pen != 0) 'pn': it.pen};"),
    ("return _BStroke(pts, Color((j['c'] as num).toInt()), (j['w'] as num).toDouble(), (j['k'] as num).toInt());",
     "return _BStroke(pts, Color((j['c'] as num).toInt()), (j['w'] as num).toDouble(), (j['k'] as num).toInt())..pen = ((j['pn'] as num?)?.toInt() ?? 0);"),
    ("void _paintBStroke(Canvas canvas, Size size, _BStroke s) {", HELP),
    ("  final paint = Paint()\n    ..color = color\n    ..strokeWidth = s.widthFrac * size.width\n", TEX),
    ("_live = _BStroke([n], _toolColor[_tool]!, _widthFor(_tool) * (kind == 3 ? 1.5 : 1.0), kind);",
     "_live = _BStroke([n], _toolColor[_tool]!, _widthFor(_tool) * (kind == 3 ? 1.5 : 1.0), kind)..pen = (kind == 0 ? _penType : 0);"),
    ("fin = _BStroke(pts, fin.color, wf, 0);", "fin = _BStroke(pts, fin.color, wf, 0)..pen = s.pen;"),
    ("  double _penMul = 1.0;\n", "  double _penMul = 1.0;\n  int _penType = 0;\n"),
    ("      _penMul = mul;\n", "      _penMul = mul;\n      _penType = n == 'Dolma Kalem' ? 1 : (n == 'Kurşun Kalem' ? 2 : (n == 'Fırça' ? 3 : 0));\n"),
    ("inks.add((pn, flat, it.color.toARGB32(), it.widthFrac, it.kind));", "inks.add((pn, flat, it.color.toARGB32(), it.widthFrac, it.kind + (it.kind == 0 ? it.pen * 10 : 0)));"),
    ("          final kind = d.$5;\n", "          final kind = d.$5 % 10;\n          final penT = d.$5 ~/ 10;\n"),
    ("          if (kind == 3) g.setTransparency(0.88);\n",
     "          if (kind == 3) g.setTransparency(0.88);\n          if (kind == 0 && penT == 2) {\n            g.setTransparency(0.7);\n          } else if (kind == 0 && ((argb >> 24) & 255) < 250) {\n            g.setTransparency(((argb >> 24) & 255) / 255.0);\n          }\n"),
    (BURN_ELSE_OLD, BURN_ELSE_NEW),
]
for a, b in pairs:
    if s.count(a) != 1:
        print('kalem doku: isaret yok ->', a[:70].replace('\n', ' '), s.count(a))
        sys.exit(0)
for a, b in pairs:
    s = s.replace(a, b, 1)
open(P, 'w', encoding='utf-8').write(s)
print('kalem doku: tamam')
