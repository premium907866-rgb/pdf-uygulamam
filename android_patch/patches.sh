#!/bin/bash
python3 - <<'PYEOF'
import re
L='build_proj/lib/'
def apply(fn, edits, regs=()):
    p=L+fn
    s=open(p,encoding='utf-8').read()
    for i,(old,new) in enumerate(edits):
        c=s.count(old)
        if c!=1:
            print('BULUNAMADI',fn,i,c); return
    for pat,rep,cnt in regs:
        c=len(re.findall(pat,s))
        if c!=cnt:
            print('BULUNAMADI-RE',fn,pat,c); return
    for old,new in edits:
        s=s.replace(old,new,1)
    for pat,rep,cnt in regs:
        s=re.sub(pat,rep,s)
    open(p,'w',encoding='utf-8').write(s)
    print('uygulandi',fn)

apply('big_viewer.dart',[
("  int pen = 0;\n  _BStroke(this.pts, this.color, this.widthFrac, this.kind);",
 "  int pen = 0;\n  int opt = 0; // kalem: 0 duz 1 kesikli 2 noktali; fosforlu: 0 kare 1 yuvarlak uc\n  _BStroke(this.pts, this.color, this.widthFrac, this.kind);"),
("if (it.pen != 0) 'pn': it.pen};","if (it.pen != 0) 'pn': it.pen, if (it.opt != 0) 'ds': it.opt};"),
("..pen = ((j['pn'] as num?)?.toInt() ?? 0);","..pen = ((j['pn'] as num?)?.toInt() ?? 0)..opt = ((j['ds'] as num?)?.toInt() ?? 0);"),
("..pen = (kind == 0 ? _penType : 0);","..pen = (kind == 0 ? _penType : 0)..opt = (kind == 0 ? _lnStyle : (kind == 1 ? _hlTip : 0));"),
("  double _penMul = 1.0;\n  int _penType = 0;\n","  double _penMul = 1.0;\n  int _penType = 0;\n  int _lnStyle = 0;\n  int _hlTip = 0;\n"),
("        } else if (n.startsWith('Yumusatma:')) {",
 "        } else if (n.startsWith('CizgiStil:')) {\n          setState(() => _lnStyle = int.tryParse(n.substring(10)) ?? 0);\n        } else if (n.startsWith('UcSekli:')) {\n          setState(() => _hlTip = int.tryParse(n.substring(8)) ?? 0);\n        } else if (n.startsWith('Yumusatma:')) {"),
("void _paintBStroke(Canvas canvas, Size size, _BStroke s) {",
 """// Kesikli / noktali cizgi icin parcalar.
List<(Offset, Offset)> _dashSegs(List<Offset> p, double w, int style) {
  final on = style == 2 ? 0.1 : w * 3 + 4;
  final off = style == 2 ? w * 2 + 2 : w * 2 + 3;
  final out = <(Offset, Offset)>[];
  var drawing = true;
  var left = on;
  for (var i = 0; i + 1 < p.length; i++) {
    var a = p[i];
    final b = p[i + 1];
    var rem = (b - a).distance;
    if (rem == 0) continue;
    final dir = (b - a) / rem;
    while (rem > 0) {
      final step = rem < left ? rem : left;
      final e = a + dir * step;
      if (drawing) out.add((a, e));
      a = e;
      rem -= step;
      left -= step;
      if (left <= 1e-6) {
        drawing = !drawing;
        left = drawing ? on : off;
      }
    }
  }
  return out;
}

void _paintBStroke(Canvas canvas, Size size, _BStroke s) {"""),
("  if (s.kind == 0 && s.pen != 0 && pts.length > 1) {\n    final px = [for (final q in pts) Offset(q.dx * size.width, q.dy * size.height)];",
 """  if (s.kind == 0 && s.opt != 0 && pts.length > 1) {
    final dpx = [for (final q in pts) Offset(q.dx * size.width, q.dy * size.height)];
    final dw = s.widthFrac * size.width;
    final dp = Paint()
      ..color = color
      ..strokeWidth = dw
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final sg in _dashSegs(dpx, dw, s.opt)) {
      canvas.drawLine(sg.$1, sg.$2, dp);
    }
    return;
  }
  if (s.kind == 0 && s.pen != 0 && pts.length > 1) {
    final px = [for (final q in pts) Offset(q.dx * size.width, q.dy * size.height)];"""),
("    ..strokeCap = (s.kind == 1 || s.kind == 3) ? StrokeCap.butt : StrokeCap.round\n",
 "    ..strokeCap = (s.kind == 3 || (s.kind == 1 && s.opt == 0)) ? StrokeCap.butt : StrokeCap.round\n"),
("          final penT = d.$5 ~/ 10;\n","          final penT = (d.$5 ~/ 10) % 10;\n          final opt = d.$5 ~/ 100;\n"),
("          pen.lineCap = (kind == 1 || kind == 3) ? sf.PdfLineCap.flat : sf.PdfLineCap.round;",
 "          pen.lineCap = (kind == 3 || (kind == 1 && opt == 0)) ? sf.PdfLineCap.flat : sf.PdfLineCap.round;"),
("          if (n == 1) {\n            final a = Offset(xs[0] * pw, xs[1] * ph);",
 """          if (kind == 0 && opt != 0 && n >= 2) {
            for (final sg in _dashSegs([for (var i = 0; i < n; i++) Offset(xs[i * 2] * pw, xs[i * 2 + 1] * ph)], wf * pw, opt)) {
              g.drawLine(pen, sg.$1, sg.$2);
            }
            g.restore(st);
            continue;
          }
          if (n == 1) {
            final a = Offset(xs[0] * pw, xs[1] * ph);"""),
("it.kind + (it.kind == 0 ? it.pen * 10 : 0)));","it.kind + (it.kind == 0 ? it.pen * 10 : 0) + it.opt * 100));"),
],[(r"\.\.pen = (it|s|cur)\.pen", r"..pen = \1.pen..opt = \1.opt", 7)])

apply('pdf_pen_toolbar.dart',[
("  bool _eBack = false;\n  Set<String> _hide = {};","  bool _eBack = false;\n  int _dash = 0;\n  int _tip = 0;\n  Set<String> _hide = {};"),
("    _eBack = m['eback'] == true;\n","    _eBack = m['eback'] == true;\n    _dash = ((m['dash'] as num?) ?? 0).toInt().clamp(0, 2).toInt();\n    _tip = ((m['tip'] as num?) ?? 0).toInt().clamp(0, 1).toInt();\n"),
("        'eback': _eBack,\n","        'eback': _eBack,\n        'dash': _dash,\n        'tip': _tip,\n"),
("      t('SilgiGeri:${_eBack ? 1 : 0}');\n      t('SadeceKalem","      t('SilgiGeri:${_eBack ? 1 : 0}');\n      t('CizgiStil:$_dash');\n      t('UcSekli:$_tip');\n      t('SadeceKalem"),
("        _label('Kısalık'),\n","        _optRow(isPen),\n        _label('Kısalık'),\n"),
("  Widget _toggle(IconData icon, String label, bool on, VoidCallback onTap) {",
 """  Widget _optRow(bool isPen) {
    final names = isPen ? const ['Düz', 'Kesikli', 'Noktalı'] : const ['Kare uç', 'Yuvarlak uç'];
    final cur = isPen ? _dash : _tip;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          for (var i = 0; i < names.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  setState(() {
                    if (isPen) {
                      _dash = i;
                    } else {
                      _tip = i;
                    }
                  });
                  widget.onToolChanged?.call(isPen ? 'CizgiStil:$i' : 'UcSekli:$i');
                  _persist();
                },
                child: Container(
                  height: 36,
                  margin: EdgeInsets.only(right: i == names.length - 1 ? 0 : 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: cur == i ? AppTheme.accentSoft(context) : AppTheme.fill(context),
                    borderRadius: BorderRadius.circular(12),
                    border: cur == i ? Border.all(color: AppTheme.accent(context)) : null,
                  ),
                  child: Text(
                    names[i],
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cur == i ? AppTheme.accent(context) : AppTheme.text2(context)),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _toggle(IconData icon, String label, bool on, VoidCallback onTap) {"""),
])
PYEOF
echo yama tamam
