# Kalem cubugu ust kisimda: big_viewer.dart'a baglar. Tolerant, hep-ya-hic.
import os
import sys

L = sys.argv[1]
P = os.path.join(L, 'big_viewer.dart')
s = open(P, encoding='utf-8').read()

CALL = '? _drawTop(context)'
MARK = '  Widget _drawTop(BuildContext context) {'
if 'PdfPenToolbar' in s:
    print('viewer: zaten yapilmis')
    sys.exit(0)
if s.count(CALL) != 1 or s.count(MARK) != 1:
    print('viewer: isaret yok, atlandi')
    sys.exit(0)
for need in ['_setTool(', '_toggleNav()', '_addPostIt', '_saveInk', '_undo()', '_redoAct()', '_hist', '_redo', '_dirty', '_toolColor', '_wMul', 'kPaper', 'kPaperNames']:
    if need not in s:
        print('viewer: eksik uye ->', need)
        sys.exit(0)

METHODS = r"""  double _penOp = 1.0;

  Future<void> _penCustomColor() async {
    final cur = _toolColor[_tool] ?? Colors.black;
    var r = (cur.r * 255).roundToDouble();
    var g = (cur.g * 255).roundToDouble();
    var b = (cur.b * 255).roundToDouble();
    final pick = await showDialog<Color>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Özel Renk'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 36,
                decoration: BoxDecoration(
                  color: Color.fromARGB(255, r.round(), g.round(), b.round()),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              Slider(value: r, min: 0, max: 255, activeColor: Colors.red, onChanged: (v) => set(() => r = v)),
              Slider(value: g, min: 0, max: 255, activeColor: Colors.green, onChanged: (v) => set(() => g = v)),
              Slider(value: b, min: 0, max: 255, activeColor: Colors.blue, onChanged: (v) => set(() => b = v)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, Color.fromARGB(255, r.round(), g.round(), b.round())),
              child: const Text('Tamam'),
            ),
          ],
        ),
      ),
    );
    if (pick != null) _penColor(pick);
  }

  void _penColor(Color c) {
    setState(() {
      final old = _toolColor[_tool];
      _toolColor[_tool] = c.withValues(alpha: _tool == _Tool.hl ? (old?.a ?? 0.35) : _penOp);
    });
  }

  void _penMore() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.pan_tool_alt_outlined),
              title: Text(_nav ? 'Çizime dön' : 'Kaydır'),
              onTap: () {
                Navigator.pop(ctx);
                _toggleNav();
              },
            ),
            ListTile(
              leading: const Icon(Icons.sticky_note_2_outlined),
              title: const Text('Post-it ekle'),
              onTap: () {
                Navigator.pop(ctx);
                showModalBottomSheet<void>(
                  context: context,
                  builder: (c2) => SafeArea(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < kPaper.length; i++)
                          ListTile(
                            leading: CircleAvatar(radius: 10, backgroundColor: kPaper[i]),
                            title: Text(kPaperNames[i]),
                            onTap: () {
                              Navigator.pop(c2);
                              _addPostIt(i);
                            },
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.close),
              title: const Text('Çizimi kapat'),
              onTap: () {
                Navigator.pop(ctx);
                _setTool(_Tool.off);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _penEvent(String n) {
    switch (n) {
      case 'Geri Al':
        if (_hist.isNotEmpty) _undo();
        break;
      case 'Yinele':
        if (_redo.isNotEmpty) _redoAct();
        break;
      case 'Dolma Kalem':
      case 'Kurşun Kalem':
      case 'Tükenmez Kalem':
      case 'Fırça':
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
        _toggleNav();
        break;
      case 'Özel Renk':
        _penCustomColor();
        break;
      case 'Diğer':
        _penMore();
        break;
      default:
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$n yakında.')));
    }
  }

  Widget _penTop(BuildContext context) {
    final active = _nav
        ? 'Seçim'
        : (_tool == _Tool.hl
            ? 'Fosforlu'
            : (_tool == _Tool.eraser
                ? 'Silgi'
                : (_tool == _Tool.text ? 'Metin' : (_tool == _Tool.line ? 'Şekiller' : 'Kalem'))));
    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
          child: PdfPenToolbar(
            activeName: active,
            dirty: _dirty,
            canUndo: _hist.isNotEmpty,
            canRedo: _redo.isNotEmpty,
            onSave: _saveInk,
            onToolChanged: _penEvent,
            onColorChanged: _penColor,
            onWidthChanged: (v) => setState(() => _wMul = 0.5 + (v - 0.5) / 19.5 * 2.5),
            onOpacityChanged: (v) => setState(() {
              _penOp = v;
              final cur = _toolColor[_tool] ?? Colors.black;
              _toolColor[_tool] = cur.withValues(alpha: v);
            }),
          ),
        ),
      ),
    );
  }

"""

s = s.replace(CALL, '? _penTop(context)', 1)
s = s.replace(MARK, METHODS + MARK, 1)
s = "import 'pdf_pen_toolbar.dart';\n" + s
open(P, 'w', encoding='utf-8').write(s)
print('viewer: kalem cubugu ustte baglandi')
