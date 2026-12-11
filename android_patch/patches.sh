#!/bin/bash
# Tek seferlik: big_viewer.dart icindeki _penMore() yeni Diger Araclar izgarasina baglanir.
python3 - <<'PYEOF'
import os
p = 'build_proj/lib/big_viewer.dart'
if os.path.exists(p):
    t = open(p, encoding='utf-8').read()
    if 'showPenMoreSheet' not in t:
        a = t.index('  void _penMore() {')
        b = t.index('\n  }\n', a) + 5
        new = '''  void _penMore() {
    if (!_pinsLoaded) _loadPins();
    showPenMoreSheet(
      context,
      acts: _penActs(),
      pins: _pins,
      onPinsChanged: () {
        setState(() {});
        _savePins();
      },
      onReset: () {
        setState(() => _pins.clear());
        _savePins();
      },
      onCloseDrawing: () => _setTool(_Tool.off),
    );
  }
'''
        t = t[:a] + new + t[b:]
        t = "import 'pen_more_sheet.dart';\n" + t
        open(p, 'w', encoding='utf-8').write(t)
        print('big_viewer yamandi')
PYEOF
