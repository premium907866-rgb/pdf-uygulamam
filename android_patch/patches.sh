#!/bin/bash
# Tek seferlik: PowerPoint slayt gosterisi modu.
python3 - <<'PYEOF'
import os
p = 'build_proj/lib/pptx_view.dart'
if not os.path.exists(p):
    print('YOK')
else:
    t = open(p, encoding='utf-8').read()
    K = 'class _FullSlides extends StatefulWidget'
    A = "import 'dart:convert';"
    B = '        actions: <Widget>[\n          if (d != null)\n            IconButton(\n              tooltip: _textMode'
    if K not in t or A not in t or B not in t or '_FullSlidesState' not in t or 'autoPlay' in t:
        print('ATLANDI/BULUNAMADI')
    else:
        new = '''class _FullSlides extends StatefulWidget {
  final _PDeck deck;
  final int start;
  final bool autoPlay;
  const _FullSlides({required this.deck, required this.start, this.autoPlay = false});

  @override
  State<_FullSlides> createState() => _FullSlidesState();
}

class _FullSlidesState extends State<_FullSlides> {
  late final PageController _pc = PageController(initialPage: widget.start);
  late int _cur = widget.start;
  bool _ui = true;
  bool _play = false;
  bool _notes = false;
  int _secs = 5;
  Timer? _timer;

  int get _n => widget.deck.slides.length;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (widget.deck.w > widget.deck.h) {
      SystemChrome.setPreferredOrientations(<DeviceOrientation>[DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    }
    if (widget.autoPlay) {
      _play = true;
      _startTimer();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pc.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(<DeviceOrientation>[]);
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(Duration(seconds: _secs), (_) {
      if (!mounted) return;
      if (_cur >= _n - 1) {
        _timer?.cancel();
        setState(() => _play = false);
      } else {
        _go(_cur + 1);
      }
    });
  }

  void _togglePlay() {
    setState(() => _play = !_play);
    if (_play) {
      _startTimer();
    } else {
      _timer?.cancel();
    }
  }

  void _cycleSecs() {
    const opts = <int>[3, 5, 10, 15];
    final i = opts.indexOf(_secs);
    setState(() => _secs = opts[(i + 1) % opts.length]);
    if (_play) _startTimer();
  }

  void _go(int i) {
    if (i < 0 || i >= _n) return;
    _pc.animateToPage(i, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
  }

  Widget _btn(IconData ic, VoidCallback f, {String? tip}) => IconButton(
        tooltip: tip,
        color: Colors.white,
        iconSize: 30,
        icon: Icon(ic),
        onPressed: f,
      );

  @override
  Widget build(BuildContext context) {
    final d = widget.deck;
    final aspect = d.w / d.h;
    final note = d.slides[_cur].notes;
    return Scaffold(
      backgroundColor: Colors.black,
      body: LayoutBuilder(
        builder: (ctx, box) => GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTapUp: (e) {
            final x = e.localPosition.dx / box.maxWidth;
            if (x < 0.25) {
              _go(_cur - 1);
            } else if (x > 0.75) {
              _go(_cur + 1);
            } else {
              setState(() => _ui = !_ui);
            }
          },
          child: Stack(
            children: <Widget>[
              PageView.builder(
                controller: _pc,
                itemCount: d.slides.length,
                onPageChanged: (i) => setState(() => _cur = i),
                itemBuilder: (ctx, i) => LayoutBuilder(builder: (ctx, c) {
                  var w = c.maxWidth;
                  if (w / aspect > c.maxHeight) w = c.maxHeight * aspect;
                  return Center(
                    child: InteractiveViewer(
                      minScale: 1,
                      maxScale: 5,
                      child: _SlideView(slide: d.slides[i], deck: d, width: w),
                    ),
                  );
                }),
              ),
              if (_notes && note.isNotEmpty)
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: _ui ? 78 : 16,
                  child: Container(
                    constraints: const BoxConstraints(maxHeight: 130),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: const Color(0xCC000000), borderRadius: BorderRadius.circular(14)),
                    child: SingleChildScrollView(child: Text(note, style: const TextStyle(color: Colors.white, fontSize: 14))),
                  ),
                ),
              if (_ui) ...<Widget>[
                Positioned(
                  top: 8,
                  left: 8,
                  child: _btn(Icons.close_rounded, () => Navigator.pop(context), tip: 'Kapat'),
                ),
                Positioned(
                  top: 20,
                  right: 20,
                  child: Text('${_cur + 1} / $_n', style: const TextStyle(color: Colors.white70, fontSize: 15)),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 10,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(color: const Color(0xB3000000), borderRadius: BorderRadius.circular(30)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          _btn(Icons.skip_previous_rounded, () => _go(_cur - 1), tip: 'Önceki'),
                          _btn(_play ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded, _togglePlay, tip: _play ? 'Durdur' : 'Otomatik oynat'),
                          _btn(Icons.skip_next_rounded, () => _go(_cur + 1), tip: 'Sonraki'),
                          TextButton(
                            onPressed: _cycleSecs,
                            child: Text('${_secs} sn', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                          ),
                          _btn(_notes ? Icons.sticky_note_2_rounded : Icons.sticky_note_2_outlined, () => setState(() => _notes = !_notes), tip: 'Konuşmacı notu'),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
'''
        t = t[:t.index(K)] + new
        t = t.replace(A, "import 'dart:async';\n" + A, 1)
        btn = '''        actions: <Widget>[
          if (d != null && d.slides.isNotEmpty)
            IconButton(
              tooltip: 'Slayt gösterisi',
              icon: const Icon(Icons.play_circle_outline_rounded),
              onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => _FullSlides(deck: d, start: 0, autoPlay: false))),
            ),
          if (d != null)
            IconButton(
              tooltip: _textMode'''
        t = t.replace(B, btn, 1)
        open(p, 'w', encoding='utf-8').write(t)
        print('slayt gosterisi eklendi')
PYEOF
