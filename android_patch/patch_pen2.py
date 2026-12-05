import os
import sys

P = os.path.join(sys.argv[1], 'big_viewer.dart')
s = open(P, encoding='utf-8').read()

W_OLD = '  double _widthFor(_Tool t) => _widthBase(t) * _wMul;'
W_NEW = '  double _widthFor(_Tool t) => _widthBase(t) * _wMul * (t == _Tool.pen ? _penMul : 1.0);'
CASES = """      case 'Dolma Kalem':
      case 'Kurşun Kalem':
      case 'Tükenmez Kalem':
      case 'Fırça':
        _setTool(_Tool.pen);
        break;
"""
CASES_NEW = """      case 'Dolma Kalem':
      case 'Kurşun Kalem':
      case 'Tükenmez Kalem':
      case 'Fırça':
        _penStyle(n);
        break;
      case 'Resim':
        _menu('imgplace');
        break;
      case 'Cetvel':
        setState(() => _ruler = !_ruler);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_ruler ? 'Cetvel açık: çizgiler düz çekilir.' : 'Cetvel kapalı.')),
        );
        break;
"""
HELP = """  double _penMul = 1.0;

  void _penStyle(String n) {
    var mul = 1.0;
    var a = 1.0;
    if (n == 'Kurşun Kalem') {
      mul = 0.8;
      a = 0.75;
    } else if (n == 'Tükenmez Kalem') {
      mul = 0.55;
    } else if (n == 'Fırça') {
      mul = 1.8;
      a = 0.92;
    }
    _setTool(_Tool.pen);
    setState(() {
      _penMul = mul;
      _penOp = a;
      final c = _toolColor[_Tool.pen] ?? Colors.black;
      _toolColor[_Tool.pen] = c.withValues(alpha: a);
    });
  }

"""
EV = '  void _penEvent(String n) {'
ok = s.count(W_OLD) == 1 and s.count(CASES) == 1 and s.count(EV) == 1 and 'double _penOp' in s
if not ok:
    print('kalem2: isaret yok')
    sys.exit(0)
s = s.replace(W_OLD, W_NEW, 1).replace(CASES, CASES_NEW, 1).replace(EV, HELP + EV, 1)
open(P, 'w', encoding='utf-8').write(s)
print('kalem2: tamam')
