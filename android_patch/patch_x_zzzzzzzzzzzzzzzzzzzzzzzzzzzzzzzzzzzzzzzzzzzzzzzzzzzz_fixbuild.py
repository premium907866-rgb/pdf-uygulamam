# Son derleme uyumluluk yamasi: exact toolbar'in kullandigi kalem durumunu garanti et.
import os
import sys

L = sys.argv[1]
P = os.path.join(L, 'big_viewer.dart')
s = open(P, encoding='utf-8').read()

if 'int _penStyle = 0;' not in s:
    anchor = 'class _BigPdfViewerScreenState extends State<BigPdfViewerScreen> {'
    assert s.count(anchor) == 1, 'viewer state sinifi bulunamadi'
    s = s.replace(anchor, anchor + '\n  int _penStyle = 0; // 0: kurşun/tükenmez, 1: dolma, 2: fırça\n', 1)

if 'void _pickCustomColor()' not in s:
    anchor = '  Widget _drawBarOld(BuildContext context) {'
    assert s.count(anchor) == 1, 'eski cizim cubugu bulunamadi'
    method = r'''
  void _pickCustomColor() {
    var selected = _toolColor[_tool] ?? Colors.black;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, refresh) {
          final hsv = HSVColor.fromColor(selected);
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Özel kalem rengi', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(height: 14),
                Container(
                  height: 42,
                  decoration: BoxDecoration(
                    color: selected,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                const SizedBox(height: 10),
                Slider(
                  value: hsv.hue,
                  min: 0,
                  max: 360,
                  onChanged: (v) {
                    refresh(() => selected = hsv.withHue(v).toColor());
                    if (mounted) setState(() => _toolColor[_tool] = selected);
                  },
                ),
                Slider(
                  value: hsv.saturation,
                  min: 0,
                  max: 1,
                  onChanged: (v) {
                    refresh(() => selected = hsv.withSaturation(v).toColor());
                    if (mounted) setState(() => _toolColor[_tool] = selected);
                  },
                ),
                Slider(
                  value: hsv.value,
                  min: 0,
                  max: 1,
                  onChanged: (v) {
                    refresh(() => selected = hsv.withValue(v).toColor());
                    if (mounted) setState(() => _toolColor[_tool] = selected);
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

'''
    s = s.replace(anchor, method + anchor, 1)

open(P, 'w', encoding='utf-8').write(s)
print('build fix: _penStyle ve _pickCustomColor eklendi')

T = os.path.join(L, 'pdf_pen_toolbar.dart')
if os.path.exists(T):
    t = open(T, encoding='utf-8').read()
    t2 = t.replace('Icons.lasso_outlined', 'Icons.gesture')
    if t2 != t:
        open(T, 'w', encoding='utf-8').write(t2)
        print('build fix: lasso ikonu Flutter uyumlu Icons.gesture ile degistirildi')
