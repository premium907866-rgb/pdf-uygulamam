# Araclar ekrani: gruplar kapali acilir liste olur, ise yaramayan 'Duzenle' grubu kalkar.
# Her adim tolerant; tutmayan adim atlanir.
import re
import sys

P = sys.argv[1]
s = open(P, encoding='utf-8').read()

NEW = '''  Widget _fold(String title, Widget child, {bool open = false}) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        initiallyExpanded: open,
        tilePadding: EdgeInsets.zero,
        childrenPadding: EdgeInsets.zero,
        shape: const Border(),
        collapsedShape: const Border(),
        title: Text(
          title,
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        children: [child],
      ),
    );
  }

  Widget _section(String title, List<_ToolItem> items) {
    return _fold(
      '$title (${items.length})',
      GridView.count(
        crossAxisCount: 4,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 0.72,
        children: items.map(_tile).toList(),
      ),
      open: title.startsWith('Dönüştür'),
    );
  }

'''

try:
    a = s.index('  Widget _section(String title, List<_ToolItem> items) {')
    b = s.index('  @override\n  Widget build(BuildContext context) {', a)
    assert b - a < 2000
    s = s[:a] + NEW + s[b:]
    print('ok: gruplar kapali liste')
except Exception as e:
    print('atlandi: gruplar', e)

try:
    n = len(s)
    s2 = re.sub(r"\n              _section\('Düzenle', \[.*?\n              \]\),", '', s, count=1, flags=re.S)
    assert len(s2) < n
    s = s2
    print('ok: duzenle grubu kaldirildi')
except Exception as e:
    print('atlandi: duzenle', e)

for cls, title in (('ProConvertersSection', 'Gelişmiş Dönüştürücüler'), ('CamScannerSection', 'Belge Tarama')):
    try:
        old = 'const %s(),' % cls
        assert s.count(old) == 1
        s = s.replace(old, "_fold('%s', const %s())," % (title, cls))
        print('ok:', cls)
    except Exception as e:
        print('atlandi:', cls, e)

open(P, 'w', encoding='utf-8').write(s)
