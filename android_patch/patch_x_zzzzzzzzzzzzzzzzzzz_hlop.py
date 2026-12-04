# Vurgu kalemi saydamlik kaydiricisi. Tolerant: eksik adim varsa dosya degismez.
import os
import sys

P = os.path.join(sys.argv[1], 'big_viewer.dart')
try:
    s = open(P, encoding='utf-8').read()
    oks = []

    def rep(old, new, label):
        global s
        if s.count(old) != 1:
            print('saydamlik: bulunamadi ->', label)
            oks.append(False)
            return
        s = s.replace(old, new)
        oks.append(True)

    rep('  final color = s.kind == 1 ? s.color.withValues(alpha: 0.35) : s.color;',
        '  final color = s.kind == 1 ? (s.color.a >= 0.99 ? s.color.withValues(alpha: 0.35) : s.color) : s.color;', 'cizim')
    rep('          if (kind == 1) g.setTransparency(0.35);',
        '          if (kind == 1) g.setTransparency(((argb >> 24) & 255) >= 250 ? 0.35 : ((argb >> 24) & 255) / 255.0);', 'kayit')
    rep('        _live = _BStroke([n], _toolColor[_tool]!, _widthFor(_tool), kind);\n',
        '        _live = _BStroke([n], kind == 1 ? _toolColor[_tool]!.withValues(alpha: _hlOp) : _toolColor[_tool]!, _widthFor(_tool), kind);\n', 'baslangic')
    rep('  double _wMul = 1.0;\n', '  double _wMul = 1.0;\n  double _hlOp = 0.35;\n', 'alan')
    rep('        if (_tool == _Tool.pen) _penStyleBar(context),\n',
        '        if (_tool == _Tool.pen) _penStyleBar(context),\n        if (_tool == _Tool.hl) _opSlider(context),\n', 'yer')
    rep('color: _tool == _Tool.hl ? col.withValues(alpha: 0.35) : col,',
        'color: _tool == _Tool.hl ? col.withValues(alpha: _hlOp) : col,', 'onizleme')
    fn = '''  Widget _opSlider(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.opacity_rounded, size: 18, color: AppTheme.sub(context)),
        SizedBox(
          width: 120,
          child: Slider(
            value: _hlOp,
            min: 0.15,
            max: 0.9,
            onChanged: (v) => setState(() => _hlOp = v),
          ),
        ),
      ],
    );
  }

'''
    rep('  Widget _penExtras(BuildContext context) {', fn + '  Widget _penExtras(BuildContext context) {', 'govde')

    if all(oks) and len(oks) == 7:
        open(P, 'w', encoding='utf-8').write(s)
        print('saydamlik: tamam')
    else:
        print('saydamlik: eksik adim, dosya degismedi')
except Exception as e:
    print('saydamlik atlandi:', e)
