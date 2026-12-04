# Post-it duzenleyici: yeni tasarim. Tolerant: eksik adim varsa dosya degismez.
import os
import sys

P = os.path.join(sys.argv[1], 'postit.dart')

NEW = r'''  Widget _dot(Color c, bool sel, VoidCallback onTap) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutBack,
        width: sel ? 36 : 30,
        height: sel ? 36 : 30,
        margin: EdgeInsets.only(right: 8, top: sel ? 0 : 3, bottom: sel ? 0 : 3),
        decoration: BoxDecoration(
          color: c,
          shape: BoxShape.circle,
          border: Border.all(
            color: sel ? const Color(0xFFB388FF) : Colors.white24,
            width: sel ? 3 : 1,
          ),
        ),
        child: sel
            ? Icon(
                Icons.check_rounded,
                size: 17,
                color: c.computeLuminance() > 0.6 ? Colors.black87 : Colors.white,
              )
            : null,
      ),
    );
  }

  Widget _toolPill(int id, IconData icon, String label) {
    final on = _mode == id;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _mode = id);
        if (id == 0) {
          _fn.requestFocus();
        } else {
          _fn.unfocus();
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          color: on ? const Color(0xFF6D4AFF) : Colors.white10,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 19, color: on ? Colors.white : Colors.white70),
            AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              child: on
                  ? Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Text(
                        label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.n;
    final mq = MediaQuery.of(context);
    final side = (mq.size.width - 32).clamp(240.0, 360.0).toDouble();
    final inkMode = _mode >= 1 && _mode <= 3;
    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 4,
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Row(
                children: [
                  const Text(
                    'Post-it',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Geri al',
                    color: Colors.white,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.undo_rounded),
                    onPressed: _hi > 0 ? _undo : null,
                  ),
                  IconButton(
                    tooltip: 'Yinele',
                    color: Colors.white,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.redo_rounded),
                    onPressed: _hi < _hist.length - 1 ? _redo : null,
                  ),
                  IconButton(
                    tooltip: 'Temizle',
                    color: Colors.white,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.delete_sweep_rounded),
                    onPressed: _clear,
                  ),
                  const SizedBox(width: 4),
                  FilledButton(
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      Navigator.pop(context);
                    },
                    child: const Text('Kaydet'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _toolPill(0, Icons.keyboard_rounded, 'Klavye'),
                    _toolPill(1, Icons.edit_rounded, 'Kalem'),
                    _toolPill(2, Icons.create_rounded, 'Kurşun'),
                    _toolPill(3, Icons.highlight_rounded, 'Fosforlu'),
                    _toolPill(4, Icons.cleaning_services_rounded, 'Silgi'),
                  ],
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: inkMode
                    ? Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (var i = 0; i < kInk.length; i++)
                                _dot(Color(kInk[i]), _ci == i, () => setState(() => _ci = i)),
                              SizedBox(
                                width: 150,
                                child: Slider(
                                  value: _tw,
                                  min: 1,
                                  max: 16,
                                  onChanged: (v) => setState(() => _tw = v),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : const SizedBox(width: double.infinity),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: side,
                height: side,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(painter: _PaperPainter(kPaper[n.ci])),
                    ),
                    Positioned.fill(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(side * 0.07, side * 0.12, side * 0.07, side * 0.1),
                        child: _mode == 0
                            ? TextField(
                                controller: _tc,
                                focusNode: _fn,
                                maxLines: null,
                                expands: true,
                                textAlignVertical: TextAlignVertical.top,
                                style: TextStyle(
                                  fontSize: side * 0.085,
                                  height: 1.2,
                                  color: const Color(0xFF2B2B2B),
                                ),
                                cursorColor: const Color(0xFF2B2B2B),
                                decoration: const InputDecoration.collapsed(
                                  hintText: 'Notunu yaz…',
                                ),
                                onChanged: (t) {
                                  n.text = t;
                                  widget.c.changed();
                                  _ht?.cancel();
                                  _ht = Timer(const Duration(milliseconds: 700), () {
                                    if (_hist[_hi].text != n.text) _push();
                                    if (mounted) setState(() {});
                                  });
                                },
                              )
                            : IgnorePointer(
                                child: ClipRect(
                                  child: Text(
                                    n.text,
                                    style: TextStyle(
                                      fontSize: side * 0.085,
                                      height: 1.2,
                                      color: const Color(0xFF2B2B2B),
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _InkPainter(n.strokes, _live, repaint: _tick),
                        ),
                      ),
                    ),
                    if (_mode != 0)
                      Positioned.fill(
                        child: Listener(
                          behavior: HitTestBehavior.opaque,
                          onPointerDown: (e) => _down(e, side),
                          onPointerMove: (e) => _move(e, side),
                          onPointerUp: (_) => _up(),
                          onPointerCancel: (_) => _up(),
                          child: const SizedBox.expand(),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    const Text('Kâğıt', style: TextStyle(color: Colors.white70)),
                    const SizedBox(width: 10),
                    for (var i = 0; i < kPaper.length; i++)
                      _dot(kPaper[i], n.ci == i, () {
                        n.ci = i;
                        widget.c.changed();
                        setState(() {});
                      }),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

'''

try:
    s = open(P, encoding='utf-8').read()
    a = '  Widget _dot(Color c, bool sel, VoidCallback onTap) {'
    b = '// ---------------- Disaridan kullanilan islemler ----------------'
    imp = "import 'package:flutter/services.dart' show rootBundle;"
    if s.count(a) == 1 and s.count(b) == 1 and s.count(imp) == 1 and s.find(a) < s.find(b):
        i = s.find(a)
        j = s.find(b)
        s = s[:i] + NEW + s[j:]
        s = s.replace(imp, "import 'package:flutter/services.dart' show HapticFeedback, rootBundle;")
        open(P, 'w', encoding='utf-8').write(s)
        print('postit: tamam')
    else:
        print('postit: bulunamadi, dosya degismedi')
except Exception as e:
    print('postit atlandi:', e)
