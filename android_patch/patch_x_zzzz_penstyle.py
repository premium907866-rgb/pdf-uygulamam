# Kalem turleri (tukenmez/dolma/firca) + akici secici. Tolerant: eksik adim varsa dosya degismez.
import os
import sys

P = os.path.join(sys.argv[1], 'big_viewer.dart')
try:
    s = open(P, encoding='utf-8').read()
    steps = []

    def rep(old, new, label):
        global s
        if s.count(old) != 1:
            print('tur: bulunamadi ->', label)
            return False
        s = s.replace(old, new)
        steps.append(label)
        return True

    painter = '''void _paintTapered(Canvas canvas, Size size, _BStroke s, Color color) {
  final n = s.pts.length;
  final base = s.widthFrac * size.width;
  final p = Paint()
    ..color = color
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;
  double prev = 1.0;
  for (int i = 1; i < n; i++) {
    final a = Offset(s.pts[i - 1].dx * size.width, s.pts[i - 1].dy * size.height);
    final b = Offset(s.pts[i].dx * size.width, s.pts[i].dy * size.height);
    double m;
    if (s.kind == 3) {
      final t = i / (n - 1);
      final edge = math.min(t, 1 - t);
      m = (0.35 + edge * 6).clamp(0.35, 1.0).toDouble();
    } else {
      final d = (b - a).distance;
      final target = (1.5 - d / (base * 1.2 + 6)).clamp(0.45, 1.4).toDouble();
      m = prev + (target - prev) * 0.25;
    }
    prev = m;
    p.strokeWidth = base * m;
    canvas.drawLine(a, b, p);
  }
}

'''
    ok1 = rep('void _paintBText(Canvas canvas, Size size, _BText t) {', painter + 'void _paintBText(Canvas canvas, Size size, _BText t) {', 'cizici')
    ok2 = rep('  final paint = Paint()\n    ..color = color\n    ..strokeWidth = s.widthFrac * size.width',
              '  if (s.kind >= 3 && pts.length >= 3) {\n    _paintTapered(canvas, size, s, color);\n    return;\n  }\n  final paint = Paint()\n    ..color = color\n    ..strokeWidth = s.widthFrac * size.width', 'cizim dali')
    ok3 = rep('  double _wMul = 1.0;\n', '  double _wMul = 1.0;\n  int _penStyle = 0;\n', 'alan')
    ok4 = rep('final kind = _tool == _Tool.hl ? 1 : (_tool == _Tool.line ? 2 : 0);',
              'final kind = _tool == _Tool.hl ? 1 : (_tool == _Tool.line ? 2 : (_penStyle == 0 || _tool != _Tool.pen ? 0 : _penStyle + 2));', 'tur atama')
    ok5 = rep('      children: [\n        if (!isErase)\n          GestureDetector(\n            onTap: _pickCustomColor,',
              '      children: [\n        if (_tool == _Tool.pen) _penStyleBar(context),\n        if (!isErase)\n          GestureDetector(\n            onTap: _pickCustomColor,', 'secici yeri')

    bar = '''  Widget _penStyleBar(BuildContext context) {
    const icons = [Icons.edit, Icons.create, Icons.brush];
    final accent = AppTheme.accent(context);
    return Container(
      width: 138,
      height: 34,
      margin: const EdgeInsets.only(right: 10),
      decoration: BoxDecoration(
        color: AppTheme.accentSoft(context).withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Stack(
        children: [
          AnimatedPositioned(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutBack,
            left: 3.0 + _penStyle * 44,
            top: 3,
            child: Container(
              width: 44,
              height: 28,
              decoration: BoxDecoration(
                color: AppTheme.card(context),
                borderRadius: BorderRadius.circular(14),
                boxShadow: const [
                  BoxShadow(color: Color(0x33402E96), blurRadius: 8, offset: Offset(0, 2)),
                ],
              ),
            ),
          ),
          Row(
            children: [
              for (int i = 0; i < 3; i++)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _penStyle = i);
                  },
                  child: SizedBox(
                    width: i == 0 ? 47 : 44,
                    height: 34,
                    child: Center(
                      child: AnimatedScale(
                        scale: _penStyle == i ? 1.15 : 1.0,
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOutBack,
                        child: Icon(
                          icons[i],
                          size: 18,
                          color: _penStyle == i ? accent : AppTheme.sub(context),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

'''
    ok6 = rep('  Widget _penExtras(BuildContext context) {', bar + '  Widget _penExtras(BuildContext context) {', 'secici govdesi')

    if all([ok1, ok2, ok3, ok4, ok5, ok6]):
        open(P, 'w', encoding='utf-8').write(s)
        print('tur: tamam')
    else:
        print('tur: eksik adim, dosya degismedi')
except Exception as e:
    print('tur atlandi:', e)
