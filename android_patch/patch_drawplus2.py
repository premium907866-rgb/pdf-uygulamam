# Cetvel (duz cizgi) ve lazer isaretci (parlayan iz + solma animasyonu). patch_drawplus uygulanmis olmali. Tolerant, hep ya da hic.
import os
import sys

P = os.path.join(sys.argv[1], 'big_viewer.dart')

OLD_PATH = """      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0xFF00B0FF),
      );
"""

NEW_PATH = """      if (a.laser) {
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 16
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7)
            ..color = const Color(0xFFFF1744).withValues(alpha: 0.30 * a.alpha),
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = a.laser ? 5 : 1.6
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = a.laser
              ? const Color(0xFFFF5252).withValues(alpha: a.alpha)
              : const Color(0xFF00B0FF),
      );
      if (a.laser) {
        canvas.drawCircle(
          Offset(lp.last.dx * size.width, lp.last.dy * size.height),
          4 + 5 * a.alpha,
          Paint()..color = Colors.white.withValues(alpha: 0.9 * a.alpha),
        );
      }
"""

try:
    s = open(P, encoding='utf-8').read()
    assert 'ShapeFix' in s and '_ruler' not in s

    def one(old, new):
        global s
        assert s.count(old) == 1, old[:70]
        s = s.replace(old, new)

    one("  _AuxPaint(this.box, this.lasso);\n",
        "  final bool laser;\n  final double alpha;\n"
        "  _AuxPaint(this.box, this.lasso, [this.laser = false, this.alpha = 1.0]);\n")
    one(OLD_PATH, NEW_PATH)
    one("      canvas.drawLine(\n        Offset(lp.last.dx",
        "      if (!a.laser) canvas.drawLine(\n        Offset(lp.last.dx")
    one("  bool _shapeFix = false;\n",
        "  bool _shapeFix = false;\n  bool _ruler = false;\n  double _laserA = 1.0;\n  Timer? _laserT;\n")
    one("    if (_aux != 1) return null;\n",
        "    if (_aux == 3) {\n"
        "      return (_lassoPath != null && _livePage == pn)\n"
        "          ? _AuxPaint(null, _lassoPath, true, _ptr == null ? _laserA : 1.0)\n"
        "          : null;\n"
        "    }\n"
        "    if (_aux != 1) return null;\n")
    one("  void _auxUp() {\n    final lp = _lassoPath;\n    _selDrag = null;\n",
        "  void _auxUp() {\n"
        "    if (_aux == 3) {\n"
        "      _selDrag = null;\n"
        "      _laserA = 1.0;\n"
        "      _laserT?.cancel();\n"
        "      final mark = _lassoPath;\n"
        "      final t0 = DateTime.now();\n"
        "      _laserT = Timer.periodic(const Duration(milliseconds: 30), (t) {\n"
        "        if (!mounted || !identical(_lassoPath, mark) || _ptr != null) {\n"
        "          t.cancel();\n"
        "          return;\n"
        "        }\n"
        "        final ms = DateTime.now().difference(t0).inMilliseconds;\n"
        "        if (ms > 1000) {\n"
        "          _lassoPath = null;\n"
        "          _laserA = 1.0;\n"
        "          t.cancel();\n"
        "        } else {\n"
        "          _laserA = ms < 250 ? 1.0 : (1.0 - (ms - 250) / 750.0).clamp(0.0, 1.0).toDouble();\n"
        "        }\n"
        "        _tick.value++;\n"
        "      });\n"
        "      return;\n"
        "    }\n"
        "    final lp = _lassoPath;\n    _selDrag = null;\n")
    one("          if (_shapeFix && s.kind == 0) {\n",
        "          if (_ruler && s.kind == 0 && s.pts.length > 1) {\n"
        "            fin = _BStroke([s.pts.first, s.pts.last], s.color, s.widthFrac, 0);\n"
        "          }\n"
        "          if (_shapeFix && !_ruler && s.kind == 0) {\n")
    one("    } else if (_aux == 1) {\n      if (_sel.isEmpty) {\n",
        "    } else if (_aux == 3) {\n"
        "      children.add(const Padding(\n"
        "        padding: EdgeInsets.only(top: 13),\n"
        "        child: Text('Parmağınla sayfada işaret et; iz yumuşakça kaybolur.', style: TextStyle(fontSize: 12)),\n"
        "      ));\n"
        "    } else if (_aux == 1) {\n      if (_sel.isEmpty) {\n")
    one("                  _toolBtn(Icons.emoji_emotions_outlined, 'Çıkartma', _aux == 2,\n                      () => _setAux(2)),\n",
        "                  _toolBtn(Icons.emoji_emotions_outlined, 'Çıkartma', _aux == 2,\n                      () => _setAux(2)),\n"
        "                  _toolBtn(Icons.straighten, 'Cetvel', _ruler,\n                      () => setState(() => _ruler = !_ruler)),\n"
        "                  _toolBtn(Icons.flare, 'Lazer', _aux == 3, () => _setAux(3)),\n")
    s = "import 'dart:async' show Timer;\n" + s
    open(P, 'w', encoding='utf-8').write(s)
    print('okuyucu: cetvel ve lazer eklendi')
except Exception as e:
    print('cetvel/lazer yamasi atlandi:', e)
