# Okuyucu: yeni more-menu gorunumu + hap seklinde cizim cubugu (islevlere dokunmaz).
# Tolerant: eksik isaret varsa ilgili dosya degismez.
import os
import sys

P = os.path.join(sys.argv[1], 'big_viewer.dart')

MI_NEW = '''  PopupMenuItem<String> _mi(String v, IconData ic, String t, {Color? color}) {
    final c = color ?? Theme.of(context).colorScheme.onSurface;
    return PopupMenuItem<String>(
      value: v,
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Icon(ic, size: 22, color: c),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              t,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: c),
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 20, color: Theme.of(context).hintColor),
        ],
      ),
    );
  }

'''

MENU_OLD = """                tooltip: 'Menü',
                icon: const Icon(Icons.more_vert, size: 22),
                padding: EdgeInsets.zero,
                onSelected: _menu,
                itemBuilder: (_) => [
"""

MENU_NEW = """                tooltip: 'Menü',
                icon: const Icon(Icons.more_horiz_rounded, size: 24),
                padding: EdgeInsets.zero,
                onSelected: _menu,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                elevation: 12,
                offset: const Offset(0, 52),
                surfaceTintColor: Colors.transparent,
                constraints: const BoxConstraints(minWidth: 300, maxWidth: 340),
                menuPadding: const EdgeInsets.symmetric(vertical: 8),
                itemBuilder: (_) => [
                  PopupMenuItem<String>(
                    enabled: false,
                    height: 78,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(17),
                            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.13),
                          ),
                          child: Icon(Icons.description_rounded, size: 28, color: Theme.of(context).colorScheme.primary),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'PDF Master',
                                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'İşlemlerinizi daha verimli yapın',
                                style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
"""

BAR_NEW = '''  Widget _cardDeco(BuildContext c, double r) {
    return const SizedBox.shrink();
  }

'''  # kullanilmiyor (asagida BoxDecoration yardimcisi var)

DRAW_NEW = r'''  BoxDecoration _pillDeco(BuildContext c, double r) {
    return BoxDecoration(
      color: AppTheme.card(c),
      borderRadius: BorderRadius.circular(r),
      border: Border.all(color: AppTheme.line(c)),
      boxShadow: const [
        BoxShadow(color: Color(0x24101D43), blurRadius: 26, offset: Offset(0, 8)),
      ],
    );
  }

  Widget _drawBar(BuildContext context) {
    final isErase = _tool == _Tool.eraser;
    final isRedact = _tool == _Tool.redact;
    final big = _fileLen > kEditMaxBytes;
    final showPanel = _optOpen && !isRedact;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, 40 * (1 - v)), child: child),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutCubic,
                alignment: Alignment.bottomCenter,
                child: showPanel
                    ? Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        decoration: _pillDeco(context, 28),
                        child: _optRow(context),
                      )
                    : const SizedBox(width: double.infinity),
              ),
              _hintLine(context, big, isRedact, isErase),
              const SizedBox(height: 4),
              _dock(context),
            ],
          ),
        ),
      ),
    );
  }

'''

DOCK_NEW = r'''  Widget _pillSep(BuildContext context) {
    return Container(
      width: 1,
      height: 30,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: AppTheme.line(context),
    );
  }

  Widget _tbBtn(
    BuildContext context,
    IconData icon,
    String tip,
    bool on,
    VoidCallback? tap, {
    Widget? iconWidget,
    bool chevron = false,
  }) {
    final accent = AppTheme.accent(context);
    final col = tap == null
        ? AppTheme.sub(context).withValues(alpha: 0.4)
        : (on ? accent : AppTheme.text(context));
    return Tooltip(
      message: tip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: tap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                tap();
              },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.symmetric(horizontal: 1.5, vertical: 8),
          padding: EdgeInsets.symmetric(horizontal: chevron ? 11 : 10, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17),
            color: on ? AppTheme.accentSoft(context) : Colors.transparent,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedScale(
                scale: on ? 1.08 : 1.0,
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutBack,
                child: iconWidget ?? Icon(icon, size: 25, color: col),
              ),
              if (chevron) ...[
                const SizedBox(width: 4),
                Icon(
                  _optOpen ? Icons.keyboard_arrow_down_rounded : Icons.keyboard_arrow_up_rounded,
                  size: 20,
                  color: col,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _dock(BuildContext context) {
    Widget tool(_Tool t, IconData ic, String tip, {bool chev = false}) {
      final on = _tool == t;
      return _tbBtn(
        context,
        ic,
        tip,
        on,
        () {
          if (on) {
            setState(() => _optOpen = !_optOpen);
          } else {
            setState(() => _optOpen = true);
            _setTool(t);
          }
        },
        chevron: chev && on,
      );
    }

    return Container(
      height: 62,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: _pillDeco(context, 32),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _tbBtn(context, Icons.undo_rounded, 'Geri Al', false, _hist.isEmpty ? null : _undo),
            _tbBtn(context, Icons.redo_rounded, 'Yinele', false, _redo.isEmpty ? null : _redoAct),
            _pillSep(context),
            tool(_Tool.pen, Icons.edit_rounded, 'Kalem', chev: true),
            tool(_Tool.eraser, Icons.cleaning_services_outlined, 'Silgi'),
            tool(_Tool.hl, Icons.highlight_rounded, 'Vurgu'),
            tool(_Tool.line, Icons.format_underlined_rounded, 'Altı Çiz'),
            tool(_Tool.fix, Icons.edit_note_rounded, 'Yazı Düzelt'),
            tool(_Tool.text, Icons.text_fields_rounded, 'Metin'),
            tool(_Tool.redact, Icons.hide_source_rounded, 'Karart'),
            _pillSep(context),
            _tbBtn(
              context,
              _nav ? Icons.edit_outlined : Icons.pan_tool_alt_outlined,
              _nav ? 'Çiz' : 'Kaydır',
              _nav,
              _toggleNav,
            ),
            _pillSep(context),
            _tbBtn(
              context,
              Icons.check_rounded,
              'Kaydet',
              false,
              _saveInk,
              iconWidget: Badge(
                smallSize: 8,
                isLabelVisible: _dirty,
                child: Icon(Icons.check_rounded, size: 25, color: AppTheme.accent(context)),
              ),
            ),
            _tbBtn(context, Icons.close_rounded, 'Kapat', false, () => _setTool(_Tool.off)),
          ],
        ),
      ),
    );
  }

'''

try:
    s = open(P, encoding='utf-8').read()
    done = []

    # 1) menu gorunumu
    mi_a = '  PopupMenuItem<String> _mi(String v, IconData ic, String t, {Color? color}) {'
    mi_b = '  // Arama cubugu: yazip klavyedeki ara tusuna bas;'
    if s.count(mi_a) == 1 and s.count(mi_b) == 1 and s.find(mi_a) < s.find(mi_b) and s.count(MENU_OLD) == 1:
        a = s.find(mi_a)
        b = s.find(mi_b)
        s = s[:a] + MI_NEW + s[b:]
        s = s.replace(MENU_OLD, MENU_NEW)
        done.append('menu')
    else:
        print('menu: isaret bulunamadi')

    # 2) cizim cubugu
    d1 = '  Widget _drawBar(BuildContext context) {'
    d2 = '  Widget _miniBtn(IconData icon, VoidCallback? tap) {'
    k1 = '  Widget _dock(BuildContext context) {'
    k2 = '  Future<void> _confirmLeave() async {'
    ok = all(s.count(x) == 1 for x in (d1, d2, k1, k2))
    if ok and s.find(d1) < s.find(d2) < s.find(k1) < s.find(k2) and 'bool _optOpen' in s \
            and 'Widget _optRow(' in s and 'Widget _hintLine(' in s and '_toggleNav' in s:
        a = s.find(d1)
        b = s.find(d2)
        s = s[:a] + DRAW_NEW + s[b:]
        a = s.find(k1)
        b = s.find(k2)
        s = s[:a] + DOCK_NEW + s[b:]
        done.append('cubuk')
    else:
        print('cubuk: isaret bulunamadi')

    if done:
        if "import 'app_theme.dart';" not in s:
            s = "import 'app_theme.dart';\n" + s
        if 'package:flutter/services.dart' not in s:
            s = "import 'package:flutter/services.dart';\n" + s
        open(P, 'w', encoding='utf-8').write(s)
    print('menu yamasi:', done)
except Exception as e:
    print('menu yamasi atlandi:', e)
