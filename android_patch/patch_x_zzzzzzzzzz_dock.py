# Cizim cubugu: tamamen yeni tasarim (kalem dock'u). Eski _drawBar govdesi komple degisir. Tolerant.
import os
import sys

P = os.path.join(sys.argv[1], 'big_viewer.dart')

NEW = r'''  Widget _drawBar(BuildContext context) {
    final isErase = _tool == _Tool.eraser;
    final isRedact = _tool == _Tool.redact;
    final big = _fileLen > kEditMaxBytes;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, 40 * (1 - v)), child: child),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
        child: Material(
          color: AppTheme.card(context).withValues(alpha: 0.98),
          elevation: 14,
          shadowColor: const Color(0x66402E96),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(30),
            side: BorderSide(color: AppTheme.line(context)),
          ),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _barTop(context),
                AnimatedSize(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: (_optOpen && !isRedact)
                      ? _optRow(context)
                      : const SizedBox(width: double.infinity),
                ),
                _hintLine(context, big, isRedact, isErase),
                _dock(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _miniBtn(IconData icon, VoidCallback? tap) {
    return IconButton(
      visualDensity: VisualDensity.compact,
      icon: Icon(icon, size: 22),
      onPressed: tap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              tap();
            },
    );
  }

  Widget _barTop(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 8, 8, 0),
      child: Row(
        children: [
          _miniBtn(Icons.undo_rounded, _hist.isEmpty ? null : _undo),
          _miniBtn(Icons.redo_rounded, _redo.isEmpty ? null : _redoAct),
          const Spacer(),
          _navSeg(context),
          const Spacer(),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            onPressed: () {
              HapticFeedback.mediumImpact();
              _saveInk();
            },
            icon: Badge(
              smallSize: 8,
              isLabelVisible: _dirty,
              child: const Icon(Icons.check_rounded, size: 18),
            ),
            label: const Text('Kaydet'),
          ),
          _miniBtn(Icons.close_rounded, () => _setTool(_Tool.off)),
        ],
      ),
    );
  }

  Widget _navSeg(BuildContext context) {
    Widget half(String label, bool target) {
      final on = _nav == target;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (_nav != target) {
              HapticFeedback.selectionClick();
              _toggleNav();
            }
          },
          child: Center(
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 220),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                color: on ? AppTheme.accent(context) : AppTheme.sub(context),
              ),
              child: Text(label),
            ),
          ),
        ),
      );
    }

    return Container(
      width: 124,
      height: 34,
      decoration: BoxDecoration(
        color: AppTheme.accentSoft(context).withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutBack,
            alignment: _nav ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 58,
              height: 28,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: AppTheme.card(context),
                borderRadius: BorderRadius.circular(14),
                boxShadow: const [
                  BoxShadow(color: Color(0x33402E96), blurRadius: 8, offset: Offset(0, 2)),
                ],
              ),
            ),
          ),
          Row(children: [half('Çiz', false), half('Kaydır', true)]),
        ],
      ),
    );
  }

  Widget _seg(BuildContext context, String label, bool on, VoidCallback tap, {IconData? icon}) {
    final accent = AppTheme.accent(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        tap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.only(right: 8, top: 8, bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: on ? AppTheme.accentSoft(context) : Colors.transparent,
          border: Border.all(color: on ? accent : AppTheme.line(context)),
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: on ? accent : AppTheme.sub(context)),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                color: on ? accent : AppTheme.text2(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dot(BuildContext context, Color c, bool on) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _toolColor[_tool] = c);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutBack,
        width: on ? 34 : 28,
        height: on ? 34 : 28,
        margin: EdgeInsets.only(right: 8, top: on ? 8 : 11, bottom: on ? 8 : 11),
        decoration: BoxDecoration(
          color: c,
          shape: BoxShape.circle,
          border: Border.all(
            color: on ? AppTheme.text(context) : AppTheme.line(context),
            width: on ? 3 : 1,
          ),
        ),
        child: on
            ? Icon(
                Icons.check_rounded,
                size: 16,
                color: c.computeLuminance() > 0.6 ? Colors.black : Colors.white,
              )
            : null,
      ),
    );
  }

  Widget _optRow(BuildContext context) {
    final isErase = _tool == _Tool.eraser;
    final cur = _toolColor[_tool];
    final usesSize = _tool != _Tool.fix;
    return SizedBox(
      height: 50,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          if (isErase) ...[
            _seg(context, 'Çizgi Sil', _eraseMode == 0, () => setState(() => _eraseMode = 0)),
            _seg(context, 'Alan Sil', _eraseMode == 1, () => setState(() => _eraseMode = 1)),
            _seg(context, 'Sayfayı Temizle', false, _clearPage, icon: Icons.delete_sweep_rounded),
          ] else
            for (final c in _palette) _dot(context, c, c == cur),
          if (usesSize) ...[
            const SizedBox(width: 4),
            _penExtras(context),
          ],
        ],
      ),
    );
  }

  Widget _hintLine(BuildContext context, bool big, bool isRedact, bool isErase) {
    final String txt;
    if (big) {
      txt = 'Bu dosya 100 MB üstü: çizimler ekranda görünür ama PDF dosyasına kaydedilemez.';
    } else if (isRedact) {
      txt = 'Gizlenecek yeri sürükle. Kaydedince sayfa resme çevrilir, yazı geri okunamaz.';
    } else if (_tool == _Tool.fix) {
      txt = 'Yazının üzerine dokun veya sürükle: mevcut yazı düzenlenir.';
    } else if (!_drawing) {
      txt = 'Kaydır modu açık: sayfayı gezebilirsin. Çizmek için Çiz sekmesine dokun.';
    } else if (_tool == _Tool.pen) {
      txt = 'Bir şekli çizip sonunda bekle: düzelir. Üzerini karalayınca silinir.';
    } else {
      txt = 'Çizerken sayfa kaymaz. Gezinmek için Kaydır sekmesine dokun.';
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 2),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 240),
        child: Align(
          key: ValueKey(txt),
          alignment: Alignment.centerLeft,
          child: Text(
            txt,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: big ? Colors.orangeAccent : AppTheme.sub(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dock(BuildContext context) {
    final items = <(int, _Tool, String)>[
      (0, _Tool.pen, 'Kalem'),
      (1, _Tool.hl, 'Vurgu'),
      (2, _Tool.line, 'Altı Çiz'),
      (4, _Tool.fix, 'Yazı Düzelt'),
      (5, _Tool.text, 'Metin'),
      (6, _Tool.redact, 'Karart'),
      (3, _Tool.eraser, 'Silgi'),
    ];
    return SizedBox(
      height: 74,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        children: [for (final it in items) _dockItem(context, it.$1, it.$2, it.$3)],
      ),
    );
  }

  Widget _dockItem(BuildContext context, int kind, _Tool t, String label) {
    final on = _tool == t;
    final Color col;
    if (kind == 3) {
      col = const Color(0xFFFF8FAB);
    } else if (kind == 6) {
      col = const Color(0xFF2A2A33);
    } else {
      col = _toolColor[t] ?? const Color(0xFF6D4AFF);
    }
    return Tooltip(
      message: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          if (on) {
            setState(() => _optOpen = !_optOpen);
          } else {
            setState(() => _optOpen = true);
            _setTool(t);
          }
        },
        child: SizedBox(
          width: 54,
          height: 74,
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 340),
                curve: Curves.easeOutBack,
                left: 7,
                bottom: on ? -4 : -30,
                child: SizedBox(
                  width: 40,
                  height: 70,
                  child: Stack(
                    children: [
                      CustomPaint(
                        size: const Size(40, 70),
                        painter: _ToolPainter(kind, col),
                      ),
                      if (kind >= 5)
                        Positioned(
                          top: 18,
                          left: 0,
                          right: 0,
                          child: Icon(
                            kind == 5 ? Icons.title_rounded : Icons.visibility_off_rounded,
                            size: 20,
                            color: Colors.white,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

'''

PAINTER = r'''
class _ToolPainter extends CustomPainter {
  final int kind;
  final Color color;
  const _ToolPainter(this.kind, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final p = Paint()..style = PaintingStyle.fill;
    const body = Color(0xFFEDE9FF);
    const edge = Color(0xFFB9A8FF);
    void rr(double l, double t, double r, double b, double rad, Color c) {
      p.color = c;
      canvas.drawRRect(RRect.fromLTRBR(l, t, r, b, Radius.circular(rad)), p);
    }

    void poly(List<Offset> pts, Color c) {
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (final o in pts.skip(1)) {
        path.lineTo(o.dx, o.dy);
      }
      path.close();
      p.color = c;
      canvas.drawPath(path, p);
    }

    switch (kind) {
      case 0:
        poly([Offset(cx, 2), Offset(cx + 5, 20), Offset(cx - 5, 20)], color);
        rr(cx - 7, 20, cx + 7, 25, 2, edge);
        rr(cx - 8, 25, cx + 8, h + 4, 6, body);
        rr(cx + 5, 30, cx + 7.5, 50, 1, edge);
        rr(cx - 5, 28, cx - 3, h, 1, const Color(0x66FFFFFF));
      case 1:
        poly([Offset(cx - 6, 7), Offset(cx + 6, 2), Offset(cx + 8, 22), Offset(cx - 8, 22)],
            color.withValues(alpha: 0.92));
        rr(cx - 9, 22, cx + 9, 27, 2, edge);
        rr(cx - 9, 27, cx + 9, h + 4, 6, body);
        rr(cx - 9, 40, cx + 9, 46, 0, color);
        rr(cx - 6, 30, cx - 4, h, 1, const Color(0x66FFFFFF));
      case 2:
        poly([Offset(cx, 2), Offset(cx + 3, 16), Offset(cx - 3, 16)], color);
        rr(cx - 5, 16, cx + 5, h + 4, 4, body);
        rr(cx - 5, 32, cx + 5, 38, 0, color);
        rr(cx - 3, 20, cx - 1.5, h, 1, const Color(0x66FFFFFF));
      case 3:
        rr(cx - 9, 8, cx + 9, 36, 7, color);
        rr(cx - 9, 36, cx + 9, h + 4, 3, body);
        rr(cx - 9, 36, cx + 9, 40, 0, edge);
        rr(cx - 6, 12, cx - 4, 32, 1, const Color(0x55FFFFFF));
      case 4:
        poly([Offset(cx, 2), Offset(cx + 7, 22), Offset(cx - 7, 22)], const Color(0xFFF0C48A));
        poly([Offset(cx, 2), Offset(cx + 2.4, 9), Offset(cx - 2.4, 9)], const Color(0xFF3A3A44));
        rr(cx - 7, 22, cx + 7, h + 4, 3, color);
        rr(cx - 4, 26, cx - 2.5, h, 1, const Color(0x55FFFFFF));
      default:
        rr(cx - 10, 8, cx + 10, h + 4, 10, color);
        rr(cx - 6, 14, cx - 4, h, 1, const Color(0x44FFFFFF));
    }
  }

  @override
  bool shouldRepaint(covariant _ToolPainter old) =>
      old.kind != kind || old.color != color;
}
'''

try:
    s = open(P, encoding='utf-8').read()
    a = '  Widget _drawBar(BuildContext context) {'
    b = '  Future<void> _confirmLeave() async {'
    f = '  double _wMul = 1.0;\n'
    if s.count(a) == 1 and s.count(b) == 1 and s.count(f) == 1 and s.find(a) < s.find(b) \
            and '_penExtras' in s and 'void _setTool' in s:
        i = s.find(a)
        j = s.find(b)
        s = s[:i] + NEW + s[j:]
        s = s.replace(f, f + '  bool _optOpen = true;\n')
        s = s + PAINTER
        if "package:flutter/services.dart" not in s:
            s = "import 'package:flutter/services.dart';\n" + s
        if "import 'app_theme.dart';" not in s:
            s = "import 'app_theme.dart';\n" + s
        open(P, 'w', encoding='utf-8').write(s)
        print('dock: tamam')
    else:
        print('dock: bulunamadi, dosya degismedi')
except Exception as e:
    print('dock atlandi:', e)
