import os
import sys

L = sys.argv[1]


def edit(name, pairs, tag):
    p = os.path.join(L, name)
    try:
        s = open(p, encoding='utf-8').read()
    except Exception as e:
        print(tag, ': dosya yok', e)
        return False
    for a, b in pairs:
        if s.count(a) != 1:
            print(tag, ': isaret yok ->', a[:70].replace('\n', ' '), s.count(a))
            return False
    for a, b in pairs:
        s = s.replace(a, b, 1)
    open(p, 'w', encoding='utf-8').write(s)
    print(tag, ': tamam')
    return True


OLD_EXTRAS = (
    "            for (final e in widget.extras)\n"
    "              IconButton(\n"
    "                tooltip: e.label,\n"
    "                onPressed: e.onTap,\n"
    "                icon: Icon(e.icon, size: 25, color: const Color(0xFF25232D)),\n"
    "              ),\n"
    "            _separator(),\n"
    "            _toolButton(Icons.more_horiz_rounded, 'Diğer'),\n"
)
NEW_END = (
    "            _separator(),\n"
    "            _toolButton(Icons.more_horiz_rounded, 'Diğer'),\n"
    "            IconButton(\n"
    "              tooltip: 'Çizimi kapat',\n"
    "              onPressed: () => widget.onToolChanged?.call('Çizimi kapat'),\n"
    "              icon: const Icon(Icons.close_rounded, size: 24, color: Color(0xFF25232D)),\n"
    "            ),\n"
)
NEW_PEN = (
    "            _penSelector(),\n"
    "            ...widget.extras.map((e) => IconButton(\n"
    "                  tooltip: e.label,\n"
    "                  onPressed: e.onTap,\n"
    "                  icon: Icon(e.icon, size: 24, color: const Color(0xFF25232D)),\n"
    "                )),\n"
)
OLD_DIV = (
    "          const SizedBox(height: 10),\n"
    "          const Divider(height: 1),\n"
    "          const SizedBox(height: 12),\n"
    "          _colorPicker(),\n"
    "          const SizedBox(height: 12),\n"
    "          const Divider(height: 1),\n"
    "          const SizedBox(height: 12),\n"
)
NEW_DIV = (
    "          const SizedBox(height: 4),\n"
    "          const Divider(height: 1),\n"
    "          const SizedBox(height: 6),\n"
    "          _colorPicker(),\n"
    "          const SizedBox(height: 6),\n"
    "          const Divider(height: 1),\n"
    "          const SizedBox(height: 6),\n"
)

OK = edit('pdf_pen_toolbar.dart', [
    (OLD_EXTRAS, NEW_END),
    ('            _penSelector(),\n', NEW_PEN),
    ("            _toolButton(Icons.image_outlined, 'Resim'),\n", ''),
], 'cubuk duzeni')

edit('pdf_pen_toolbar.dart', [
    ('math.min(300.0, MediaQuery.of(context).size.width - 28)', 'math.min(264.0, MediaQuery.of(context).size.width - 28)'),
    ('padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),', 'padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),'),
    ('              height: 46,\n', '              height: 38,\n'),
    ('Icon(penIcons[index], size: 24, color: penTints[index]),', 'Icon(penIcons[index], size: 21, color: penTints[index]),'),
    ('                  width: 28,\n                  height: 28,\n                  padding: const EdgeInsets.all(2),',
     '                  width: 22,\n                  height: 22,\n                  padding: const EdgeInsets.all(1.5),'),
    ('SizedBox(width: 40, height: 26, child: CustomPaint', 'SizedBox(width: 30, height: 22, child: CustomPaint'),
    ('SizedBox(width: 40, height: 26, child: Align', 'SizedBox(width: 30, height: 22, child: Align'),
    (OLD_DIV, NEW_DIV),
    ('          width: 58,\n          child: Text(\n            label,', '          width: 48,\n          child: Text(\n            label,'),
], 'kucuk panel 2')

if OK:
    edit('big_viewer.dart', [
        ("      case 'Diğer':\n        _penMore();\n        break;",
         "      case 'Diğer':\n        _penMore();\n        break;\n      case 'Çizimi kapat':\n        _setTool(_Tool.off);\n        break;"),
    ], 'cizimi kapat')
