import sys
bv = open(sys.argv[1], encoding='utf-8').read()
pm = open(sys.argv[3], encoding='utf-8').read()
ok = True


def rep(s, a, b):
    global ok
    if s.count(a) != 1:
        print('BULUNAMADI', a[:70].replace('\n', ' '))
        ok = False
        return s
    return s.replace(a, b)


bv = rep(bv, "            if (_tool == _Tool.off && !_searchOpen)\n              Positioned(\n                left: 0,\n                right: 0,\n                bottom: 0,\n", "            if (false)\n              Positioned(\n                left: 0,\n                right: 0,\n                bottom: 0,\n")
bv = rep(bv, "bottom: (_tool == _Tool.off && !_searchOpen) ? 62.0 + MediaQuery.of(context).padding.bottom : 0,", "bottom: 0,")
bv = rep(bv, "        ('exporthl', Icons.format_quote_rounded,", "        ('thumbs', Icons.grid_view_rounded, _showStrip ? 'Küçük resimleri gizle' : 'Küçük resimleri göster', () => setState(() => _showStrip = !_showStrip)),\n        ('exporthl', Icons.format_quote_rounded,")
bv = rep(bv, "['search', 'jump', 'marks', 'notes'], Icons.menu_book_outlined)", "['search', 'jump', 'marks', 'notes', 'thumbs'], Icons.menu_book_outlined)")
pm = rep(pm, "  'exporthl', 'snaphl', 'hideink', 'inklock',\n", "  'exporthl', 'snaphl', 'hideink', 'inklock', 'thumbs',\n")
if not ok:
    print('HATA')
    sys.exit(0)
open(sys.argv[2], 'w', encoding='utf-8').write(bv)
open(sys.argv[4], 'w', encoding='utf-8').write(pm)
print('OK')
