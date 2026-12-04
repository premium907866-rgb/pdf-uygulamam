# Imza cizim ekrani + imza kasasi cilasi. Tolerant, dosya basina hep-ya-hic.
import os
import sys

ROOT = sys.argv[1]


def patch(name, steps):
    p = os.path.join(ROOT, name)
    try:
        s = open(p, encoding='utf-8').read()
        for old, new in steps:
            if s.count(old) != 1:
                print(name, ': bulunamadi ->', old[:50].replace('\n', ' '))
                return
            s = s.replace(old, new)
        open(p, 'w', encoding='utf-8').write(s)
        print(name, ': tamam')
    except Exception as e:
        print(name, 'atlandi:', e)


MAIN = [
    ('  Color _penColor = Colors.black;\n  late SignatureController _controller;',
     '  Color _penColor = Colors.black;\n  double _w = 3.5;\n  late SignatureController _controller;'),
    ('        points: existingPoints,\n        penStrokeWidth: 3.5,',
     '        points: existingPoints,\n        penStrokeWidth: _w,'),
    ('  @override\n  void dispose() {\n    _controller.dispose();\n    super.dispose();\n  }',
     '  void _setWidth(double v) {\n    final existingPoints = _controller.points;\n    _controller.dispose();\n    setState(() {\n      _w = v;\n      _controller = SignatureController(\n        points: existingPoints,\n        penStrokeWidth: _w,\n        penColor: _penColor,\n        exportBackgroundColor: Colors.transparent,\n      );\n    });\n  }\n\n  @override\n  void dispose() {\n    _controller.dispose();\n    super.dispose();\n  }'),
    ('                  onTap: () => _changeColor(Colors.red.shade700),\n                ),\n              ],',
     '                  onTap: () => _changeColor(Colors.red.shade700),\n                ),\n                const SizedBox(width: 12),\n                _ColorDot(\n                  color: Colors.blue.shade700,\n                  selected: _penColor == Colors.blue.shade700,\n                  onTap: () => _changeColor(Colors.blue.shade700),\n                ),\n              ],'),
    ('            const SizedBox(height: 12),\n            Container(\n              height: 200,',
     '            const SizedBox(height: 4),\n            Row(\n              children: [\n                const Icon(Icons.edit_outlined, size: 18),\n                Expanded(\n                  child: Slider(\n                    value: _w,\n                    min: 1.5,\n                    max: 7,\n                    onChanged: _setWidth,\n                  ),\n                ),\n              ],\n            ),\n            Container(\n              height: 200,'),
    ('                borderRadius: BorderRadius.circular(12),\n              ),\n              child: ClipRRect(\n                borderRadius: BorderRadius.circular(12),',
     '                borderRadius: BorderRadius.circular(22),\n              ),\n              child: ClipRRect(\n                borderRadius: BorderRadius.circular(22),'),
    ('                child: Signature(\n                  controller: _controller,\n                  backgroundColor: Colors.grey.shade100,\n                ),',
     '                child: Stack(\n                  children: [\n                    Signature(\n                      controller: _controller,\n                      backgroundColor: Colors.grey.shade100,\n                    ),\n                    Positioned(\n                      left: 18,\n                      right: 18,\n                      bottom: 48,\n                      child: IgnorePointer(\n                        child: Container(height: 1.2, color: Colors.black26),\n                      ),\n                    ),\n                  ],\n                ),'),
    ("    return AlertDialog(\n      title: const Text('Imza Ciz'),",
     "    return AlertDialog(\n      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),\n      title: const Text('İmza Çiz'),"),
    ("child: const Text('Iptal'),", "child: const Text('İptal'),"),
    ("const SnackBar(content: Text('Lutfen once imza cizin.')),",
     "const SnackBar(content: Text('Lütfen önce imza çizin.')),"),
    ('      child: Container(\n        width: 28,\n        height: 28,',
     '      child: AnimatedContainer(\n        duration: const Duration(milliseconds: 220),\n        curve: Curves.easeOutBack,\n        width: selected ? 36 : 28,\n        height: selected ? 36 : 28,'),
]

OPS = [
    ('      final choice = await showModalBottomSheet<String>(\n        context: context,',
     '      final choice = await showModalBottomSheet<String>(\n        context: context,\n        showDragHandle: true,\n        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),'),
    ('                  color: Colors.grey.shade100,\n                  borderRadius: BorderRadius.circular(10),\n                  border: Border.all(color: Colors.grey.shade300),',
     '                  color: Colors.white,\n                  borderRadius: BorderRadius.circular(18),\n                  border: Border.all(color: Colors.black12),'),
]

patch('main.dart', MAIN)
patch('pro_viewer_ops.dart', OPS)
