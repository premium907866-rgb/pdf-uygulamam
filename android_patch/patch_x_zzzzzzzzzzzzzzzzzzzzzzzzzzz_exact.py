# KESIN tasarim: Ana Sayfa + Dosyalar (kullanicinin maketi), uc nokta menusu (PdfMoreMenu), kalem cubugu (PdfPenToolbar). Tolerant.
import os
import re
import sys

L = sys.argv[1]


def rd(n):
    return open(os.path.join(L, n), encoding='utf-8').read()


def wr(n, s):
    open(os.path.join(L, n), 'w', encoding='utf-8').write(s)


HERE = os.path.dirname(os.path.abspath(__file__))


def ex(n):
    try:
        return open(os.path.join(HERE, 'exact', n), encoding='utf-8').read()
    except Exception:
        return ''


FILES = ex('files_screen.dart')
HOME_TAIL = ex('home_tail.dart')

# ---- Dosyalar: komple yeni dosya ----
try:
    if FILES and 'class FilesScreen' in rd('files_screen.dart'):
        wr('files_screen.dart', FILES)
        print('exact: dosyalar tamam')
except Exception as e:
    print('exact: dosyalar atlandi', e)

# ---- Ana sayfa ----
try:
    s = rd('home_hero.dart')
    mk = '  Widget _roundAct(IconData icon, VoidCallback onTap) {'
    imp = "import 'package:flutter/material.dart';"
    if HOME_TAIL and s.count(mk) == 1 and s.count(imp) == 1 and 'Widget _storage(' in s and 'RecentEntry' in s:
        s = s[:s.find(mk)] + HOME_TAIL
        if "files_screen.dart" not in s:
            s = s.replace(imp, imp + "\nimport 'files_screen.dart' show DocumentRow;")
        wr('home_hero.dart', s)
        print('exact: ana sayfa tamam')
    else:
        print('exact: ana sayfa isareti yok')
except Exception as e:
    print('exact: ana sayfa atlandi', e)


# ---- Gorsel okuyucu ----
def scan_end(s, i):
    """s[i] == '(' ise eslesen ')' konumunu dondur (metinleri atlar)."""
    d = 0
    n = len(s)
    k = i
    while k < n:
        c = s[k]
        if c in '\'"':
            q = c
            k += 1
            while k < n and s[k] != q:
                if s[k] == '\\':
                    k += 1
                k += 1
        elif c == '(':
            d += 1
        elif c == ')':
            d -= 1
            if d == 0:
                return k
        k += 1
    return -1


def top_arg(block, name):
    m = re.search(r'\b' + name + r':\s*', block)
    if not m:
        return None
    k = m.end()
    d = 0
    n = len(block)
    j = k
    while j < n:
        c = block[j]
        if c in '\'"':
            q = c
            j += 1
            while j < n and block[j] != q:
                if block[j] == '\\':
                    j += 1
                j += 1
        elif c in '([{':
            d += 1
        elif c in ')]}':
            if d == 0:
                break
            d -= 1
        elif c == ',' and d == 0:
            break
        j += 1
    return block[k:j].strip()


try:
    s = rd('big_viewer.dart')
    ok = True
    if 'PdfPenToolbar' in s or 'PdfMoreMenu' in s:
        print('exact: viewer zaten yapilmis')
        ok = False
    for need in ['  Widget _drawBar(BuildContext context) {', 'onSelected: _menu']:
        if s.count(need) != 1:
            print('exact: viewer isareti yok ->', need)
            ok = False
    if ok:
        # 1) uc nokta: PopupMenuButton'u bul
        iu = s.find('onSelected: _menu')
        st = s.rfind('PopupMenuButton<String>(', 0, iu)
        en = scan_end(s, st + len('PopupMenuButton<String>')) if st >= 0 else -1
        if st < 0 or en < iu:
            print('exact: uc nokta blogu bulunamadi')
            ok = False
    if ok:
        block = s[st:en + 1]
        items = []
        for m in re.finditer(r"_mi\(\s*'([^']+)'\s*,\s*[^,]+,\s*(?:'([^']*)'|\"([^\"]*)\")", block):
            items.append((m.group(1), m.group(2) or m.group(3) or ''))
        for m in re.finditer(r"value:\s*'([^']+)'", block):
            seg = block[m.end():m.end() + 500]
            t = re.search(r"Text\(\s*(?:'([^']*)'|\"([^\"]*)\")", seg)
            if t and not any(v == m.group(1) for v, _ in items):
                items.append((m.group(1), t.group(1) or t.group(2) or ''))
        if not items:
            print('exact: eski menu ogeleri okunamadi')
            ok = False
    if ok:
        icon = top_arg(block, 'icon') or 'const Icon(Icons.more_vert_rounded)'
        repl = 'IconButton(\n          icon: ' + icon + ',\n          onPressed: _openMore,\n        )'
        s = s[:st] + repl + s[en + 1:]
        table = ',\n'.join("    ['%s', '%s']" % (v.replace("'", ""), t.replace("\\", "").replace("'", "\\'").replace('$', '')) for v, t in items)
        methods = r"""  double _penOp = 1.0;

  static const List<List<String>> _moreOld = [
@@TABLE@@
  ];

  static const Map<String, List<String>> _moreKeys = {
    'sayfayagit': ['sayfayagit', 'git'],
    'cizimlistesi': ['cizimlistesi', 'liste'],
    'parcakesdefterekle': ['parcakes', 'kes'],
    'icindekileryerimleri': ['icindekiler', 'yerimi', 'imleri'],
    'formudoldur': ['form'],
    'postitekle': ['postitekle', 'postit'],
    'postitlerisayfayaisle': ['isle', 'sayfayaisle'],
    'vurguvenotlar': ['vurguvenot', 'notlar', 'vurgu'],
    'sayfastudyosu': ['studyo'],
    'sayfalarikirp': ['kirp'],
    'resimekledegistir': ['resimekle', 'resim'],
    'busayfayidondur': ['dondur'],
    'busayfayisil': ['sayfayisil', 'sil'],
    'sikistir': ['sikistir'],
    'wordedonusturdocx': ['word'],
    'yazdir': ['yazdir'],
    'cihazafarklikaydet': ['farklikaydet', 'kaydet'],
    'paylas': ['paylas'],
  };

  static String _nz(String s) {
    const m = {'ı': 'i', 'İ': 'i', 'ğ': 'g', 'Ğ': 'g', 'ü': 'u', 'Ü': 'u', 'ş': 's', 'Ş': 's', 'ö': 'o', 'Ö': 'o', 'ç': 'c', 'Ç': 'c'};
    final b = StringBuffer();
    for (final r in s.runes) {
      var c = String.fromCharCode(r);
      c = m[c] ?? c.toLowerCase();
      if (RegExp(r'^[a-z0-9]$').hasMatch(c)) b.write(c);
    }
    return b.toString();
  }

  String? _moreVal(String t) {
    final k = _nz(t);
    for (final e in _moreOld) {
      if (_nz(e[1]) == k) return e[0];
    }
    for (final f in (_moreKeys[k] ?? const <String>[])) {
      for (final e in _moreOld) {
        if (_nz(e[1]).contains(f)) return e[0];
      }
    }
    return null;
  }

  void _moreByTitle(String t) {
    final v = _moreVal(t);
    if (v == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Bu özellik bu sürümde yok.')));
    } else {
      _menu(v);
    }
  }

  void _openMore() {
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Kapat',
      barrierColor: Colors.black26,
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, a1, a2) => SafeArea(
        child: Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 56, 12, 12),
            child: PdfMoreMenu(
              onClose: () => Navigator.pop(ctx),
              onAction: (t) {
                Navigator.pop(ctx);
                _moreByTitle(t);
              },
            ),
          ),
        ),
      ),
      transitionBuilder: (c, a, b, child) => FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          alignment: Alignment.topRight,
          child: child,
        ),
      ),
    );
  }

  void _penToolEvent(String n) {
    switch (n) {
      case 'Geri Al':
        if (_hist.isNotEmpty) _undo();
        break;
      case 'Yinele':
        if (_redo.isNotEmpty) _redoAct();
        break;
      case 'Dolma Kalem':
        setState(() => _penStyle = 1);
        _setTool(_Tool.pen);
        break;
      case 'Kurşun Kalem':
      case 'Tükenmez Kalem':
        setState(() => _penStyle = 0);
        _setTool(_Tool.pen);
        break;
      case 'Fırça':
        setState(() => _penStyle = 2);
        _setTool(_Tool.pen);
        break;
      case 'Fosforlu Kalem':
      case 'Fosforlu':
        _setTool(_Tool.hl);
        break;
      case 'Silgi':
        _setTool(_Tool.eraser);
        break;
      case 'Metin':
        _setTool(_Tool.text);
        break;
      case 'Şekiller':
        _setTool(_Tool.line);
        break;
      case 'Seçim':
        _setTool(_Tool.off);
        break;
      case 'Özel Renk':
        _pickCustomColor();
        break;
      case 'Resim':
        _moreByTitle('Resim Ekle / Değiştir');
        break;
      case 'Diğer':
        _openMore();
        break;
      default:
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Bu araç bu sürümde yok.')));
    }
  }

  Widget _drawBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_dirty)
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFF7661D8)),
                    onPressed: () => _saveInk(),
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Kaydet'),
                  ),
                ),
              ),
            PdfPenToolbar(
              panelFirst: true,
              onToolChanged: _penToolEvent,
              onColorChanged: (c) => setState(() {
                final old = _toolColor[_tool];
                _toolColor[_tool] = _tool == _Tool.hl ? c.withValues(alpha: old?.a ?? 0.4) : c;
              }),
              onWidthChanged: (v) => setState(() => _wMul = 0.5 + (v - 0.5) / 19.5 * 2.5),
              onOpacityChanged: (v) => setState(() {
                _penOp = v;
                if (_tool == _Tool.hl) {
                  _toolColor[_tool] = (_toolColor[_tool] ?? Colors.yellow).withValues(alpha: v);
                }
              }),
            ),
          ],
        ),
      ),
    );
  }

""".replace('@@TABLE@@', table)
        s = s.replace('  Widget _drawBar(BuildContext context) {', methods + '  Widget _drawBarOld(BuildContext context) {', 1)
        s = "import 'pdf_more_menu.dart';\nimport 'pdf_pen_toolbar.dart';\n" + s
        for need in ['_penStyle', '_pickCustomColor', '_redoAct', '_saveInk', '_dirty', '_toolColor', '_wMul']:
            if need not in s:
                print('exact: eksik uye ->', need)
                ok = False
    if ok:
        wr('big_viewer.dart', s)
        print('exact: viewer tamam, menu oge:', len(items))
    else:
        print('exact: viewer degismedi')
except Exception as e:
    print('exact: viewer atlandi', e)
