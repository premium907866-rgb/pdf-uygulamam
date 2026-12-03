# Not Defteri ekrani: yeni tasarim (canli onizleme, sablon karuseli). Tolerant.
import os
import sys

P = os.path.join(sys.argv[1], 'paper_tool.dart')

NEW = r'''  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Yeni Defter', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
              shape: const StadiumBorder(),
            ),
            onPressed: _busy
                ? null
                : () {
                    HapticFeedback.mediumImpact();
                    _make();
                  },
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.note_add_rounded),
            label: Text(_busy ? 'Hazırlanıyor' : 'Defteri Oluştur'),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          _previewBox(context),
          _label(context, 'ŞABLON'),
          SizedBox(
            height: 128,
            child: ListView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              children: [for (var i = 0; i < _kinds.length; i++) _thumb(context, i)],
            ),
          ),
          _label(context, 'KÂĞIT RENGİ'),
          Row(
            children: [for (var i = 0; i < _tones.length; i++) _toneDot(context, i)],
          ),
          _label(context, 'SEÇENEKLER'),
          _card(
            context,
            Column(
              children: [
                _switchRow(context, Icons.crop_landscape_rounded, 'Yatay sayfa', _landscape,
                    (v) => setState(() => _landscape = v)),
                Divider(height: 1, color: AppTheme.line(context)),
                _switchRow(context, Icons.menu_book_rounded, 'Kapak ekle', _cover,
                    (v) => setState(() => _cover = v)),
                AnimatedSize(
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: _cover
                      ? Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TextField(
                                controller: _coverTitle,
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(labelText: 'Kapak başlığı'),
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: [for (var i = 0; i < _covers.length; i++) _coverDot(context, i)],
                              ),
                            ],
                          ),
                        )
                      : const SizedBox(width: double.infinity),
                ),
              ],
            ),
          ),
          _label(context, 'SAYFA SAYISI'),
          _card(
            context,
            Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton.filledTonal(
                      onPressed: _pages > 1
                          ? () {
                              HapticFeedback.selectionClick();
                              setState(() => _pages--);
                            }
                          : null,
                      icon: const Icon(Icons.remove_rounded),
                    ),
                    SizedBox(
                      width: 120,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        transitionBuilder: (c, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: c)),
                        child: Text(
                          '$_pages',
                          key: ValueKey(_pages),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                            color: accent,
                          ),
                        ),
                      ),
                    ),
                    IconButton.filledTonal(
                      onPressed: _pages < 100
                          ? () {
                              HapticFeedback.selectionClick();
                              setState(() => _pages++);
                            }
                          : null,
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
                Slider(
                  value: _pages.toDouble(),
                  min: 1,
                  max: 100,
                  divisions: 99,
                  onChanged: (v) => setState(() => _pages = v.round()),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(BuildContext context, String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
        child: Text(
          t,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: AppTheme.sub(context),
          ),
        ),
      );

  Widget _card(BuildContext context, Widget child) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.card(context),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppTheme.line(context)),
        ),
        child: child,
      );

  Widget _switchRow(BuildContext context, IconData icon, String t, bool v, ValueChanged<bool> on) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, color: AppTheme.accent(context)),
          const SizedBox(width: 12),
          Expanded(child: Text(t, style: const TextStyle(fontWeight: FontWeight.w600))),
          Switch(
            value: v,
            onChanged: (x) {
              HapticFeedback.selectionClick();
              on(x);
            },
          ),
        ],
      ),
    );
  }

  Widget _previewBox(BuildContext context) {
    final pw = _landscape ? 250.0 : 178.0;
    final ph = _landscape ? 178.0 : 250.0;
    final c = _covers[_coverColor];
    return SizedBox(
      height: 290,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedOpacity(
            opacity: _cover ? 1 : 0,
            duration: const Duration(milliseconds: 300),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
              transform: Matrix4.translationValues(-16, 10, 0)..rotateZ(-0.07),
              transformAlignment: Alignment.center,
              width: pw,
              height: ph,
              decoration: BoxDecoration(
                color: Color.fromARGB(255, c[0], c[1], c[2]),
                borderRadius: BorderRadius.circular(10),
                boxShadow: const [
                  BoxShadow(color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 6)),
                ],
              ),
              alignment: Alignment.center,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  _coverTitle.text.trim().isEmpty ? 'Defter' : _coverTitle.text.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          ),
          AnimatedContainer(
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutCubic,
            width: pw,
            height: ph,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              boxShadow: const [
                BoxShadow(color: Color(0x44402E96), blurRadius: 24, offset: Offset(0, 10)),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: CustomPaint(
              painter: _PaperPreview(_kind, _toneColors[_tone], _landscape),
            ),
          ),
        ],
      ),
    );
  }

  Widget _thumb(BuildContext context, int i) {
    final on = _kind == i;
    final accent = AppTheme.accent(context);
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _kind = i);
      },
      child: AnimatedScale(
        scale: on ? 1.0 : 0.93,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutBack,
        child: Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                width: 76,
                height: 100,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: on ? accent : AppTheme.line(context),
                    width: on ? 2.5 : 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: CustomPaint(
                  painter: _PaperPreview(i, _toneColors[_tone], false),
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: 76,
                child: Text(
                  _kinds[i],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                    color: on ? accent : AppTheme.text2(context),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _toneDot(BuildContext context, int i) {
    final on = _tone == i;
    final t = _toneColors[i];
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _tone = i);
      },
      child: Padding(
        padding: const EdgeInsets.only(right: 16),
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutBack,
              width: on ? 50 : 44,
              height: on ? 50 : 44,
              margin: EdgeInsets.symmetric(vertical: on ? 0 : 3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Color.fromARGB(255, t[0], t[1], t[2]),
                border: Border.all(
                  color: on ? AppTheme.accent(context) : AppTheme.line(context),
                  width: on ? 3 : 1,
                ),
              ),
              child: on
                  ? Icon(Icons.check_rounded, color: AppTheme.accent(context))
                  : null,
            ),
            const SizedBox(height: 4),
            Text(_tones[i], style: TextStyle(fontSize: 11.5, color: AppTheme.text2(context))),
          ],
        ),
      ),
    );
  }

  Widget _coverDot(BuildContext context, int i) {
    final on = _coverColor == i;
    final c = _covers[i];
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _coverColor = i);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutBack,
        width: on ? 44 : 38,
        height: on ? 44 : 38,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Color.fromARGB(255, c[0], c[1], c[2]),
          border: Border.all(
            color: on ? AppTheme.text(context) : Colors.transparent,
            width: 3,
          ),
        ),
        child: on ? const Icon(Icons.check_rounded, color: Colors.white, size: 20) : null,
      ),
    );
  }
}

class _PaperPreview extends CustomPainter {
  final int kind;
  final List<int> tone;
  final bool land;
  const _PaperPreview(this.kind, this.tone, this.land);

  @override
  void paint(Canvas canvas, Size size) {
    final pw = land ? 842.0 : 595.0;
    final ph = land ? 595.0 : 842.0;
    final sc = size.width / pw;
    canvas.save();
    canvas.scale(sc);
    canvas.clipRect(Rect.fromLTWH(0, 0, pw, ph));
    final minW = 0.9 / sc;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, pw, ph),
      Paint()..color = Color.fromARGB(255, tone[0], tone[1], tone[2]),
    );
    void ln(double x1, double y1, double x2, double y2, Color c, double w) {
      canvas.drawLine(
        Offset(x1, y1),
        Offset(x2, y2),
        Paint()
          ..color = c
          ..strokeWidth = math.max(w, minW),
      );
    }

    const light = Color(0xFFAABED7);
    const dark = Color(0xFF7887A0);
    switch (kind) {
      case 0:
        for (var y = 60.0; y < ph - 20; y += 24) {
          ln(24, y, pw - 24, y, light, 0.5);
        }
      case 7:
        for (var y = 50.0; y < ph - 20; y += 18) {
          ln(24, y, pw - 24, y, light, 0.5);
        }
      case 1:
        for (var y = 24.0; y < ph - 10; y += 18) {
          ln(18, y, pw - 18, y, light, 0.5);
        }
        for (var x = 18.0; x < pw - 10; x += 18) {
          ln(x, 24, x, ph - 24, light, 0.5);
        }
      case 2:
        final dp = Paint()..color = const Color(0xFF96A0AF);
        for (var y = 30.0; y < ph - 20; y += 20) {
          for (var x = 30.0; x < pw - 20; x += 20) {
            canvas.drawCircle(Offset(x, y), math.max(1.0, minW), dp);
          }
        }
      case 4:
        ln(24, 70, pw - 24, 70, dark, 0.9);
        final cx = pw * 0.30;
        final sy = ph - 130;
        ln(cx, 70, cx, sy, dark, 0.9);
        ln(24, sy, pw - 24, sy, dark, 0.9);
        for (var y = 94.0; y < sy - 8; y += 24) {
          ln(cx + 6, y, pw - 24, y, light, 0.5);
        }
        for (var y = sy + 24; y < ph - 24; y += 24) {
          ln(24, y, pw - 24, y, light, 0.5);
        }
      case 5:
        const g1 = Color(0xFFD7E4D7);
        const g2 = Color(0xFF6EA06E);
        var n = 0;
        for (var x = 14.0; x < pw - 10; x += 14.173) {
          ln(x, 14, x, ph - 14, n % 2 == 0 ? g2 : g1, 0.4);
          n++;
        }
        n = 0;
        for (var y = 14.0; y < ph - 10; y += 14.173) {
          ln(14, y, pw - 14, y, n % 2 == 0 ? g2 : g1, 0.4);
          n++;
        }
      case 6:
        const sp = Color(0xFF5A5F6E);
        for (var y = 56.0; y < ph - 70; y += 78) {
          for (var k = 0; k < 5; k++) {
            ln(26, y + k * 8, pw - 26, y + k * 8, sp, 0.7);
          }
          ln(26, y, 26, y + 32, sp, 0.7);
          ln(pw - 26, y, pw - 26, y + 32, sp, 0.7);
        }
      default:
        break;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PaperPreview old) =>
      old.kind != kind || old.land != land || old.tone[0] != tone[0] || old.tone[1] != tone[1] || old.tone[2] != tone[2];
}
'''

try:
    s = open(P, encoding='utf-8').read()
    mark = "  @override\n  Widget build(BuildContext context) {\n    return Scaffold(\n      appBar: AppBar(title: const Text('Boş Defter')),"
    imp = "import 'main.dart' show PdfService;"
    if s.count(mark) == 1 and s.count(imp) == 1 and 'class _PaperScreenState' in s:
        i = s.find(mark)
        s = s[:i] + NEW
        s = s.replace(imp, imp + "\nimport 'app_theme.dart';")
        s = "import 'dart:math' as math;\nimport 'package:flutter/services.dart' show HapticFeedback;\n" + s
        open(P, 'w', encoding='utf-8').write(s)
        print('defter: tamam')
    else:
        print('defter: bulunamadi, dosya degismedi')
except Exception as e:
    print('defter atlandi:', e)
