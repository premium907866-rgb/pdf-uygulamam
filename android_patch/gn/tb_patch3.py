import sys
# kullanim: tb_patch3.py pdf_pen_toolbar.dart pen_more_sheet.dart out_tb out_pms
def load(p):
    s = open(p, encoding='utf-8').read()
    cut = s.rfind('successfully downloaded')
    if cut > 0:
        s = s[:cut].rstrip() + '\n'
    return s

ok = True


def mk(s):
    box = {'s': s}

    def rep(a, b, n=1):
        global ok
        c = box['s'].count(a)
        if c != n:
            print('BULUNAMADI', c, a[:70].replace('\n', ' '))
            ok = False
            return
        box['s'] = box['s'].replace(a, b)
    return box, rep


tb, rep = mk(load(sys.argv[1]))

# panel artik _toolbar() icinde (yuzen oval cubukla birlikte tasinir)
rep("""          _toolbar(),
          if (settingsOpen) ...[
            const SizedBox(height: 8),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 9), child: _settingsPanel()),
          ],
""", "          _toolbar(),\n")

# tekrar eden tuslar: hizli cubuktan Kaydir ve ayar tuslari kalkti
rep("""          if (paneled)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => widget.onToolChanged?.call('Kaydır'),
              child: SizedBox(width: 34, height: 30, child: Icon(widget.navOn ? Icons.edit_outlined : Icons.pan_tool_alt_outlined, size: 20, color: widget.navOn ? accent : AppTheme.text(context))),
            ),
""", "")
rep("""          if (paneled)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => settingsOpen = !settingsOpen),
              child: SizedBox(width: 34, height: 30, child: Icon(Icons.tune_rounded, size: 20, color: settingsOpen ? accent : AppTheme.text(context))),
            ),
""", "")
rep("""      left.add(TextButton(
        onPressed: () {
          final nx = _em == 0 ? 1 : (_em == 1 ? 3 : 0);
          setState(() => _em = nx);
          widget.onToolChanged?.call('SilgiMod:$nx');
          _persist();
        },
        child: Text('${_eName(_em)} silgi', style: const TextStyle(fontSize: 12)),
      ));
""", "      left.add(Text('${_eName(_em)} silgi · ayar için silgiye tekrar dokun', style: TextStyle(fontSize: 12, color: AppTheme.sub(context))));\n")
rep("          const SizedBox(height: 10),\n          _bittiBtn(),\n", "")

# yuzen, surukle-birak oval cubuk
s = tb['s']
a = s.find("  Widget _toolbar() {")
b = s.find("  Widget _plain(")
if a < 0 or b < 0 or b < a:
    print('BULUNAMADI _toolbar govdesi')
    ok = False
else:
    new = r"""  double _pdx = 0;
  double _pdy = 0;

  Widget _pillBtn(IconData? icon, String label, {String? call, bool panel = false, bool? active}) {
    final on = active ?? widget.activeName == label;
    final accent = AppTheme.accent(context);
    final c = on ? accent : AppTheme.text2(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (panel && on) {
          setState(() => settingsOpen = !settingsOpen);
        } else {
          if (call == 'DahaFazla') {
            _moreSheet();
          } else {
            widget.onToolChanged?.call(call ?? label);
          }
          if (settingsOpen) setState(() => settingsOpen = false);
        }
      },
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: on ? accent.withValues(alpha: 0.14) : Colors.transparent, shape: BoxShape.circle),
        child: Stack(
          alignment: Alignment.center,
          children: [
            icon == null ? CustomPaint(size: const Size(22, 22), painter: _Dashed(c)) : Icon(icon, size: 23, color: c),
            if (panel && on)
              Positioned(
                bottom: 1,
                child: Icon(settingsOpen ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 12, color: accent),
              ),
          ],
        ),
      ),
    );
  }

  Widget _toolbar() {
    final mq = MediaQuery.of(context).size;
    final sw = mq.width;
    final sh = mq.height;
    final paneled = const {'Kalem', 'Fosforlu', 'Silgi', 'Bant'}.contains(widget.activeName);
    final pill = Material(
      color: AppTheme.card(context),
      elevation: 10,
      shadowColor: Colors.black87,
      borderRadius: BorderRadius.circular(34),
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(34),
          border: Border.all(color: AppTheme.line(context)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanUpdate: (d) => setState(() {
                _pdx = (_pdx + d.delta.dx).clamp(-sw / 2 + 40, sw / 2 - 40).toDouble();
                _pdy = (_pdy + d.delta.dy).clamp(-8.0, sh - 220).toDouble();
              }),
              onDoubleTap: () => setState(() {
                _pdx = 0;
                _pdy = 0;
              }),
              child: SizedBox(width: 26, height: 54, child: Icon(Icons.drag_indicator_rounded, size: 20, color: AppTheme.sub(context))),
            ),
            GestureDetector(
              onLongPress: _editDock,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _pillBtn(penIcons[selectedPen], 'Kalem', call: penNames[selectedPen], panel: true),
                  if (!_hide.contains('Fosforlu')) _pillBtn(Icons.border_color, 'Fosforlu', panel: true),
                  if (!_hide.contains('Silgi')) _pillBtn(Icons.auto_fix_normal_rounded, 'Silgi', panel: true),
                  if (!_hide.contains('Seçim')) _pillBtn(null, 'Seçim'),
                  _pillBtn(Icons.text_fields_rounded, 'Metin'),
                  _pillBtn(widget.navOn ? Icons.edit_outlined : Icons.pan_tool_alt_outlined, 'Kaydır', call: 'Kaydır', active: widget.navOn),
                  _pillBtn(Icons.apps_rounded, 'Daha fazla', call: 'DahaFazla', active: const {'Şekiller', 'Bant', 'Lazer'}.contains(widget.activeName)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8, left: 9, right: 9),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: Transform.translate(offset: Offset(_pdx, _pdy), child: pill)),
          Transform.translate(
            offset: Offset(0, _pdy),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (settingsOpen) ...[
                  const SizedBox(height: 8),
                  _settingsPanel(),
                ] else if (paneled) ...[
                  const SizedBox(height: 8),
                  Material(
                    color: AppTheme.card(context),
                    elevation: 6,
                    shadowColor: Colors.black87,
                    borderRadius: BorderRadius.circular(24),
                    clipBehavior: Clip.antiAlias,
                    child: _quickBar(),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

"""
    tb['s'] = s[:a] + new + s[b:]

pb, rep2 = mk(load(sys.argv[2]))
rep2("  'tpl', 'stylusonly', 'flatten', 'watermark', 'split', 'exttext', 'clearpage',\n};",
     "  'tpl', 'stylusonly', 'flatten', 'watermark', 'split', 'exttext', 'clearpage',\n  'kaydir', 'postit', 'laser', 'tape',\n};")
rep2("                if (!_edit)\n                  InkWell(", "                if (false)\n                  InkWell(")

if not ok:
    print('HATA: dosya yazilmadi')
    sys.exit(0)
open(sys.argv[3], 'w', encoding='utf-8').write(tb['s'])
open(sys.argv[4], 'w', encoding='utf-8').write(pb['s'])
print('OK')
