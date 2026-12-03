# Kalem menusu: serbest kalinlik kaydiricisi, canli onizleme, ozel renk secici. Tolerant, her adim bagimsiz.
import os
import sys

L = sys.argv[1]
P = os.path.join(L, 'big_viewer.dart')

try:
    s = open(P, encoding='utf-8').read()
    n = 0

    def rep(old, new, label):
        global s, n
        if s.count(old) != 1:
            print('kalem: bulunamadi ->', label)
            return False
        s = s.replace(old, new)
        n += 1
        print('kalem: tamam ->', label)
        return True

    ok_state = rep('  int _sizeIdx = 1;\n', '  int _sizeIdx = 1;\n  double _wMul = 1.0;\n', 'alan')
    if ok_state:
        rep('return _hlW[_sizeIdx];', 'return _hlW[_sizeIdx] * _wMul;', 'vurgu kalinlik')
        rep('return _lineW[_sizeIdx];', 'return _lineW[_sizeIdx] * _wMul;', 'cizgi kalinlik')
        rep('return _penW[_sizeIdx];', 'return _penW[_sizeIdx] * _wMul;', 'kalem kalinlik')
        rep('final rad = _eraseR[_sizeIdx] * size.width;', 'final rad = _eraseR[_sizeIdx] * _wMul * size.width;', 'silgi')
        rep('final fs = _textFs[_sizeIdx];', 'final fs = _textFs[_sizeIdx] * _wMul;', 'metin boyu')

        chips = ("                    _sizeChip(0, 'İnce'),\n"
                 "                    _sizeChip(1, 'Orta'),\n"
                 "                    _sizeChip(2, 'Kalın'),\n")
        ok_ui = rep(chips, '                    _penExtras(context),\n', 'arayuz')
        methods = '''  Widget _penExtras(BuildContext context) {
    final isErase = _tool == _Tool.eraser;
    final col = _toolColor[_tool] ?? Colors.black;
    final w = (_widthFor(_tool) * 380).clamp(2.0, 22.0).toDouble();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!isErase)
          GestureDetector(
            onTap: _pickCustomColor,
            child: Container(
              width: 30,
              height: 30,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const SweepGradient(colors: [
                  Colors.red,
                  Colors.yellow,
                  Colors.green,
                  Colors.cyan,
                  Colors.blue,
                  Colors.purple,
                  Colors.red,
                ]),
                border: Border.all(color: Colors.white54),
              ),
              child: const Icon(Icons.add, size: 16, color: Colors.white),
            ),
          ),
        if (!isErase)
          Container(
            width: 44,
            height: 30,
            alignment: Alignment.center,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 36,
              height: w,
              decoration: BoxDecoration(
                color: _tool == _Tool.hl ? col.withValues(alpha: 0.35) : col,
                borderRadius: BorderRadius.circular(w / 2),
              ),
            ),
          ),
        SizedBox(
          width: 160,
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(trackHeight: 3),
            child: Slider(
              value: _wMul,
              min: 0.5,
              max: 3.0,
              onChanged: (v) => setState(() => _wMul = v),
            ),
          ),
        ),
      ],
    );
  }

  void _pickCustomColor() {
    HSVColor hsv = HSVColor.fromColor(_toolColor[_tool] ?? Colors.black);
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          void upd(HSVColor h) {
            setS(() => hsv = h);
            setState(() => _toolColor[_tool] = h.toColor());
          }

          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 44,
                  decoration: BoxDecoration(
                    color: hsv.toColor(),
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                const SizedBox(height: 8),
                Slider(
                  value: hsv.hue,
                  min: 0,
                  max: 359.9,
                  onChanged: (v) => upd(hsv.withHue(v)),
                ),
                Slider(
                  value: hsv.saturation,
                  min: 0,
                  max: 1,
                  onChanged: (v) => upd(hsv.withSaturation(v)),
                ),
                Slider(
                  value: hsv.value,
                  min: 0,
                  max: 1,
                  onChanged: (v) => upd(hsv.withValue(v)),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

'''
        if ok_ui:
            rep('  Widget _sizeChip(int i, String label) {', methods + '  Widget _sizeChip(int i, String label) {', 'yontemler')

    if n >= 8:
        open(P, 'w', encoding='utf-8').write(s)
    else:
        print('kalem: eksik adim, dosya degismedi')
except Exception as e:
    print('kalem atlandi:', e)
