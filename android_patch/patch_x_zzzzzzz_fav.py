# Okuma ekrani: favori kalemler (kalici). Tolerant: eksik adim varsa dosya degismez.
import os
import sys

P = os.path.join(sys.argv[1], 'big_viewer.dart')
try:
    s = open(P, encoding='utf-8').read()
    oks = []

    def rep(old, new, label):
        global s
        if s.count(old) != 1:
            print('favori: bulunamadi ->', label)
            oks.append(False)
            return
        s = s.replace(old, new)
        oks.append(True)

    rep("import 'crop_screen.dart' show CropScreen;", "import 'crop_screen.dart' show CropScreen;\nimport 'fav_pens.dart';", 'import')
    rep('  double _wMul = 1.0;\n', '  double _wMul = 1.0;\n  List<FavPen> _favs = [];\n', 'alan')
    rep('    super.initState();\n    _view = widget.file;\n',
        '    super.initState();\n    FavStore.load().then((v) {\n      if (mounted) setState(() => _favs = v);\n    });\n    _view = widget.file;\n', 'yukle')
    rep('        if (_tool == _Tool.pen) _penStyleBar(context),\n',
        '        if (!isErase) _favBar(context),\n        if (_tool == _Tool.pen) _penStyleBar(context),\n', 'yer')

    fn = '''  Widget _favBar(BuildContext context) {
    final t = _tool == _Tool.hl ? 1 : (_tool == _Tool.line ? 2 : 0);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: () {
            HapticFeedback.mediumImpact();
            final c = _toolColor[_tool] ?? Colors.black;
            setState(() {
              if (_favs.length >= 8) _favs.removeAt(0);
              _favs.add(FavPen(t, c.toARGB32(), _sizeIdx, _wMul));
            });
            FavStore.save(_favs);
          },
          child: Container(
            width: 30,
            height: 30,
            margin: const EdgeInsets.only(right: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppTheme.accentSoft(context),
            ),
            child: Icon(Icons.star_rounded, size: 18, color: AppTheme.accent(context)),
          ),
        ),
        for (final f in _favs) _favChip(f),
        if (_favs.isNotEmpty) const SizedBox(width: 4),
      ],
    );
  }

  Widget _favChip(FavPen f) {
    final c = Color(f.color);
    final d = (16 + f.size * 3 + f.mul * 3).clamp(16.0, 30.0).toDouble();
    return TweenAnimationBuilder<double>(
      key: ObjectKey(f),
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutBack,
      builder: (context, v, child) => Transform.scale(scale: v, child: child),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() {
            _tool = f.tool == 1 ? _Tool.hl : (f.tool == 2 ? _Tool.line : _Tool.pen);
            _toolColor[_tool] = c;
            _sizeIdx = f.size;
            _wMul = f.mul;
          });
        },
        onLongPress: () {
          HapticFeedback.heavyImpact();
          setState(() => _favs.remove(f));
          FavStore.save(_favs);
        },
        child: Container(
          width: 32,
          height: 32,
          margin: const EdgeInsets.only(right: 6),
          alignment: Alignment.center,
          child: Container(
            width: d,
            height: d,
            decoration: BoxDecoration(
              color: f.tool == 1 ? c.withValues(alpha: 0.45) : c,
              shape: BoxShape.circle,
              boxShadow: const [
                BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2)),
              ],
            ),
          ),
        ),
      ),
    );
  }

'''
    rep('  Widget _penExtras(BuildContext context) {', fn + '  Widget _penExtras(BuildContext context) {', 'govde')

    if all(oks) and len(oks) == 5:
        open(P, 'w', encoding='utf-8').write(s)
        print('favori: tamam')
    else:
        print('favori: eksik adim, dosya degismedi')
except Exception as e:
    print('favori atlandi:', e)
