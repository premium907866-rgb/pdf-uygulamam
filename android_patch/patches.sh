#!/bin/bash
# Tek seferlik: Acik belgeler + eksik islemler + okuma cubugu + silgi.
python3 - <<'PYEOF'
import os, re
B = os.environ.get('BV', 'build_proj/lib/big_viewer.dart')
if not os.path.exists(B):
    print('YOK')
    raise SystemExit
t = open(B, encoding='utf-8').read()
if 'OpenDocs' in t or 'PdfTabs' not in t:
    print('ZATEN UYGULANMIS')
    raise SystemExit

def cut(t, start, end, keep_end=True):
    i = t.index(start)
    j = t.index(end, i)
    return t[:i] + (t[j:] if keep_end else t[j + len(end):])

try:
    t = t.replace("import 'pdf_tabs.dart';\n", '', 1)
    t = cut(t, "    PdfTabs.register(", "    _controller = PdfViewerController();\n")
    t = t.replace("    if (_tabsL != null) PdfTabs.tabs.removeListener(_tabsL!);\n", '', 1)
    t = t.replace("    if (!_tabSwitching) PdfTabs.removeLater(widget.file.path);\n", '', 1)
    t = t.replace("    // Sekme, kullanici kapatana kadar acik kalir.\n", '', 1)
    t = cut(t, "  bool _tabSwitching = false;\n", "  Future<void> _confirmLeave() async {\n")
    t = re.sub(r"        appBar: PdfTabs\.bar\([^\n]*\),\n", '', t, count=1)
    t = re.sub(r", 'newtab'(?=[\],])", '', t)
    t = re.sub(r"        \('newtab', Icons\.tab_rounded[^\n]*\n", '', t, count=1)
except ValueError as e:
    print('BULUNAMADI', e)
    raise SystemExit
t = t.replace("import 'resume_store.dart';\n", "import 'resume_store.dart';\nimport 'pdf_tabs.dart';\n", 1)
A_RE = "    RecentStore.add(widget.file.path, widget.title);\n"
HEAD = re.compile(r"              _hb\(Icons\.more_vert_rounded, '[^']*', _docMenu\),\n")
CF = "  Future<void> _confirmLeave() async {\n"
if t.count(A_RE) != 1 or t.count(CF) != 1 or len(HEAD.findall(t)) != 1:
    print('BULUNAMADI (yeni)')
    raise SystemExit
t = t.replace(A_RE, A_RE + "    OpenDocs.register(widget.file.path, widget.title);\n", 1)
BTN = '''              ValueListenableBuilder<List<OpenDoc>>(
                valueListenable: OpenDocs.list,
                builder: (_, docs, __) => IconButton(
                  tooltip: 'A\\u00e7\\u0131k belgeler',
                  icon: Badge(
                    isLabelVisible: docs.length > 1,
                    label: Text('${docs.length}'),
                    child: const Icon(Icons.layers_outlined),
                  ),
                  onPressed: _openDocs,
                ),
              ),
'''
t = HEAD.sub(lambda m: BTN + m.group(0), t, count=1)
METH = '''  Future<void> _openDocs() async {
    final r = await OpenDocs.sheet(context, widget.file.path);
    if (r == null || !mounted) return;
    if (r.$1 == 'go' && r.$2 != null) {
      await _goDoc(r.$2!);
    } else if (r.$1 == 'close') {
      if (_dirty) {
        await _saveInk();
        if (!mounted || _dirty) return;
      }
      final cur = widget.file.path;
      final rest = OpenDocs.list.value.where((e) => e.path != cur).toList();
      OpenDocs.remove(cur);
      if (rest.isEmpty) {
        Navigator.pop(context);
      } else {
        await _goDoc(rest.first);
      }
    }
  }

  Future<void> _goDoc(OpenDoc d) async {
    if (!await File(d.path).exists()) {
      OpenDocs.remove(d.path);
      _snack('Dosya bulunamad\\u0131.');
      return;
    }
    if (_dirty) {
      await _saveInk();
      if (!mounted || _dirty) return;
    }
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => BigPdfViewerScreen(file: File(d.path), title: d.title)),
    );
  }

'''
t = t.replace(CF, METH + CF, 1)
left = [k for k in ('PdfTabs', '_tabsL', '_tabSwitching', '_tabGo', '_switchTab', '_closeTab', '_addTab', 'newtab') if k in t]
if left:
    print('ARTIK VAR', left)
    raise SystemExit
open(B, 'w', encoding='utf-8').write(t)
print('sekmeler yeniden yazildi')
PYEOF
python3 - <<'PYEOF'
import os, re
B = os.environ.get('BV', 'build_proj/lib/big_viewer.dart')
if not os.path.exists(B):
    print('YOK')
    raise SystemExit
t = open(B, encoding='utf-8').read()
if "'exttext'" in t:
    print('ZATEN UYGULANMIS')
    raise SystemExit
G1 = "['studio', 'addpage', 'crop', 'rotate', 'delete']"
G2 = "['form', 'imgplace', 'fixtext', 'redact', 'editink', 'pdfinfo']"
ACT = re.compile(r"        \('pdfinfo', Icons\.info_outline_rounded, [^\n]*\n")
CASE = "        case 'print':\n          await PdfService.printPdf(base, widget.title);\n"
JD = "  Future<void> _jumpDialog() async {\n"
ER = re.compile(r"        \('erasemode', Icons\.auto_fix_normal_outlined, [^\n]*\n(?:(?!        \('[a-z]+', Icons).*\n)*?        \}\),\n")
if t.count(G1) != 1 or t.count(G2) != 1 or len(ACT.findall(t)) != 1 or t.count(CASE) != 1 or t.count(JD) != 1 or len(ER.findall(t)) != 1:
    print('BULUNAMADI', t.count(G1), t.count(G2), len(ACT.findall(t)), t.count(CASE), t.count(JD), len(ER.findall(t)))
    raise SystemExit
t = t.replace(G1, "['studio', 'addpage', 'crop', 'rotate', 'split', 'delete']", 1)
t = t.replace(G2, "['form', 'imgplace', 'fixtext', 'redact', 'editink', 'flatten', 'watermark', 'exttext', 'pdfinfo']", 1)
ACTS = (
    "        ('flatten', Icons.layers_clear_outlined, 'PDF\\u2019i d\\u00fczle\\u015ftir', () => _menu('flatten')),\n"
    "        ('watermark', Icons.branding_watermark_outlined, 'Filigran ekle', () => _menu('watermark')),\n"
    "        ('split', Icons.content_cut, 'Sayfa aral\\u0131\\u011f\\u0131n\\u0131 ay\\u0131r', () => _menu('split')),\n"
    "        ('exttext', Icons.text_snippet_outlined, 'Metni \\u00e7\\u0131kar', () => _menu('exttext')),\n"
)
t = ACT.sub(lambda m: m.group(0) + ACTS, t, count=1)
t = ER.sub('', t, count=1)
NEWCASE = r'''        case 'flatten':
          final outF = await ProViewerOps.flatten(base, null);
          await _applyBytes(outF, 'PDF düzleştirildi.');
        case 'watermark':
          final wm = await _askLine('Filigran ekle', 'Örnek: GİZLİ');
          if (wm == null || wm.trim().isEmpty) return;
          Uint8List? fb;
          try {
            fb = (await rootBundle.load('assets/fonts/Roboto-Regular.ttf')).buffer.asUint8List();
          } catch (_) {}
          final outW = await ProViewerOps.watermark(base, wm.trim(), fb, null);
          await _applyBytes(outW, 'Filigran eklendi.');
        case 'split':
          final rg = await _askLine('Sayfa aralığı (1-${_total.value})', 'Örnek: 3-7');
          final mm = RegExp(r'^\s*(\d+)\s*-\s*(\d+)\s*$').firstMatch(rg ?? '');
          if (mm == null) {
            _snack('Geçerli bir aralık yazın. Örnek: 3-7');
            return;
          }
          final ra = int.parse(mm.group(1)!);
          final rb = int.parse(mm.group(2)!);
          if (ra < 1 || rb < ra || rb > _total.value) {
            _snack('Aralık 1 ile ${_total.value} arasında olmalı.');
            return;
          }
          final outS = await ProViewerOps.split(base, ra, rb, null);
          final nmS = '${widget.title.replaceAll('.pdf', '')}_s$ra-$rb.pdf';
          await PdfService.saveBytesToLibrary(outS, nmS);
          _snack('Kaydedildi: $nmS');
        case 'exttext':
          final tx = await ProViewerOps.extractText(base, null);
          if (!mounted) return;
          await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Çıkarılan metin'),
              content: SizedBox(
                width: double.maxFinite,
                height: 320,
                child: SingleChildScrollView(
                  child: SelectableText(tx.trim().isEmpty ? 'Metin bulunamadı.' : tx),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: tx));
                    Navigator.pop(ctx);
                    _snack('Kopyalandı.');
                  },
                  child: const Text('Kopyala'),
                ),
                FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat')),
              ],
            ),
          );
'''
t = t.replace(CASE, NEWCASE + CASE, 1)
HELP = r'''  Future<String?> _askLine(String title, String hint) async {
    final c = TextEditingController();
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true, decoration: InputDecoration(hintText: hint)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Tamam')),
        ],
      ),
    );
    return r;
  }

'''
t = t.replace(JD, HELP + JD, 1)
open(B, 'w', encoding='utf-8').write(t)
print('eksik islemler eklendi, silgi modu kaldirildi')
PYEOF
python3 - <<'PYEOF'
import os, re
B = os.environ.get('BV', 'build_proj/lib/big_viewer.dart')
T = os.environ.get('PT', 'build_proj/lib/pdf_pen_toolbar.dart')
if not (os.path.exists(B) and os.path.exists(T)):
    print('YOK')
    raise SystemExit
b = open(B, encoding='utf-8').read()
p = open(T, encoding='utf-8').read()
if '_readBar' in b:
    print('ZATEN UYGULANMIS')
    raise SystemExit

E1 = "    for (final it in list) {\n      if (it is _BText) {\n"
E2 = "setState(() => _eraseMode = n.endsWith('1') ? 1 : 0);"
E3 = "if (_eraseMode == 0 || it.kind == 2) {"
S1 = "                bottom: 0,\n                left: 0,\n                right: 0,\n                child: IgnorePointer(\n                  ignoring: _fs,\n"
S2 = "            Positioned(\n              left: 0,\n              right: 0,\n              bottom: 18 + MediaQuery.of(context).padding.bottom,\n"
S3 = "  Widget _thumbStrip() {\n"
STRIP = re.compile(r"              _hb\(\n                _showStrip \? Icons\.view_carousel : Icons\.view_carousel_outlined,\n[^\n]*\n                \(\) => setState\(\(\) => _showStrip = !_showStrip\),\n              \),\n")
P1 = "_em = ((m['emode'] as num?) ?? 0).toInt() == 1 ? 1 : 0;"
P2 = "              widget.onToolChanged?.call('SilgiMod:1');\n              _persist();\n            }),\n"

bad = []
for k, a in (('E1', E1), ('E2', E2), ('E3', E3), ('S1', S1), ('S2', S2), ('S3', S3)):
    if b.count(a) != 1: bad.append(k)
if len(STRIP.findall(b)) != 1: bad.append('STRIP')
for k, a in (('P1', P1), ('P2', P2)):
    if p.count(a) != 1: bad.append(k)
if bad:
    print('BULUNAMADI', bad)
    raise SystemExit

# 1) Silgi: Sadece fosforlu (mod 2)
ins = "    for (final it in list) {\n      if (_eraseMode == 2 && !(it is _BStroke && it.kind == 1)) {\n        out.add(it);\n        continue;\n      }\n      if (it is _BText) {\n"
b = b.replace(E1, ins, 1)
b = b.replace(E2, "setState(() => _eraseMode = n.endsWith('2') ? 2 : (n.endsWith('1') ? 1 : 0));", 1)
b = b.replace(E3, "if (_eraseMode != 1 || it.kind == 2) {", 1)
p = p.replace(P1, "_em = ((m['emode'] as num?) ?? 0).toInt().clamp(0, 2).toInt();", 1)
p = p.replace(P2, P2 + (
    "            const SizedBox(width: 8),\n"
    "            _toggle(Icons.border_color, 'Sadece fosforlu', widget.eraseMode == 2, () {\n"
    "              _em = 2;\n"
    "              widget.onToolChanged?.call('SilgiMod:2');\n"
    "              _persist();\n"
    "            }),\n"
), 1)

# 2) Okuma modu alt cubugu
b = b.replace(S1, S1.replace("                bottom: 0,\n", "                bottom: (_tool == _Tool.off && !_searchOpen) ? 56.0 + MediaQuery.of(context).padding.bottom : 0,\n"), 1)
BAR = '''            if (_tool == _Tool.off && !_searchOpen)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: IgnorePointer(
                  ignoring: _fs,
                  child: AnimatedSlide(
                    offset: _fs ? const Offset(0, 1.3) : Offset.zero,
                    duration: dur,
                    curve: curve,
                    child: AnimatedOpacity(
                      opacity: _fs ? 0.0 : 1.0,
                      duration: dur,
                      child: _readBar(context),
                    ),
                  ),
                ),
              ),
'''
b = b.replace(S2, BAR + S2, 1)
METH = r'''  Widget _readBar(BuildContext context) {
    final accent = AppTheme.accent(context);
    final txt = AppTheme.text(context);
    Widget item(IconData ic, String label, VoidCallback tap, {bool on = false}) => Expanded(
          child: InkWell(
            onTap: tap,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(ic, size: 22, color: on ? accent : txt),
                const SizedBox(height: 2),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, fontWeight: on ? FontWeight.w800 : FontWeight.w600, color: on ? accent : txt)),
              ],
            ),
          ),
        );
    return Material(
      color: AppTheme.card(context).withValues(alpha: 0.97),
      elevation: 6,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 56,
          child: Row(
            children: [
              item(Icons.bookmark_border_rounded, 'İçindekiler', () => _menu('marks')),
              item(Icons.comment_outlined, 'Notlar', () => _menu('notes')),
              item(Icons.search, 'Ara', _openSearch),
              item(_showStrip ? Icons.view_carousel : Icons.view_carousel_outlined, 'Sayfalar', () => setState(() => _showStrip = !_showStrip), on: _showStrip),
            ],
          ),
        ),
      ),
    );
  }

'''
b = b.replace(S3, METH + S3, 1)
b = STRIP.sub('', b, count=1)
open(B, 'w', encoding='utf-8').write(b)
open(T, 'w', encoding='utf-8').write(p)
print('asama 1 uygulandi')
PYEOF
#!/bin/bash
# Asama 2: Ana sayfa + Dosyalar + alt cubuk + Olustur menusu.
python3 - <<'PYEOF'
import os
H = os.environ.get('HH', 'build_proj/lib/home_hero.dart')
A = os.environ.get('AM', 'build_proj/lib/app_main.dart')
C = os.environ.get('CH', 'build_proj/lib/create_hub.dart')
F = os.environ.get('FS', 'build_proj/lib/files_screen.dart')
PH = os.environ.get('PH', 'android_patch/parts/home_part.dart')
PF = os.environ.get('PF', 'android_patch/parts/files_tail.dart')
for p in (H, A, C, F, PH, PF):
    if not os.path.exists(p):
        print('YOK', p)
        raise SystemExit
h = open(H, encoding='utf-8').read()
a = open(A, encoding='utf-8').read()
c = open(C, encoding='utf-8').read()
f = open(F, encoding='utf-8').read()
hp = open(PH, encoding='utf-8').read()
fp = open(PF, encoding='utf-8').read()
fp = fp.replace('Çoğaltulamadı', 'Çoğaltılamadı')
if '_loadOrder' in h:
    print('ZATEN UYGULANMIS')
    raise SystemExit

def once(t, s):
    return t.count(s) == 1

HS = "  @override\n  Widget build(BuildContext context) {\n    final txt = AppTheme.text(context);\n    final recents = _recent.length"
HE = "  String _recentDetails(RecentEntry r) {"
H_IMP = "import 'recent_store.dart';\n"
H_INIT = "    _loadCols();\n    _loadQuick();\n  }"
A_NAV = "              _navItem(Icons.settings_outlined, Icons.settings_rounded, 'Ayarlar', 3),\n"
A_STACK = "                _TabFade(active: _index == 3, child: const SettingsPage()),\n"
A_SET = "                    onSettings: () => _go(3),\n"
A_TAP = "            onTap: _create,\n"
A_CREATE = "  Widget _navItem(IconData icon, IconData sel, String label, int tab) {"
C_SIG = "  static Future<void> show(BuildContext context) async {\n    var level = 'root';\n"
F_CLS = "class FilesScreen extends StatefulWidget {"
F_IMP1 = "import 'dart:io';\n"
F_IMP2 = "import 'package:path_provider/path_provider.dart';\n"

ok = (
    once(h, HS) and once(h, HE) and h.index(HS) < h.index(HE) and once(h, H_IMP) and once(h, H_INIT)
    and once(a, A_NAV) and once(a, A_STACK) and once(a, A_SET) and once(a, A_TAP) and once(a, A_CREATE)
    and once(c, C_SIG)
    and once(f, F_CLS) and once(f, F_IMP1) and once(f, F_IMP2)
)
if not ok:
    print('BULUNAMADI')
    raise SystemExit

i = h.index(HS)
j = h.index(HE)
h = h[:i] + hp + h[j:]
h = h.replace(H_IMP, H_IMP + "import 'settings_page.dart';\n", 1)
h = h.replace(H_INIT, "    _loadCols();\n    _loadQuick();\n    _loadOrder();\n  }", 1)

a = a.replace(A_NAV, '', 1)
a = a.replace(A_STACK, '', 1)
a = a.replace(A_SET, "                    onSettings: () {},\n", 1)
a = a.replace(A_TAP, "            onTap: _create,\n            onLongPress: _createImport,\n", 1)
a = a.replace(A_CREATE,
    "  Future<void> _createImport() async {\n    HapticFeedback.mediumImpact();\n    await CreateHub.show(context, initial: '_import');\n    if (mounted) setState(() => _version++);\n  }\n\n" + A_CREATE, 1)

c = c.replace(C_SIG, "  static Future<void> show(BuildContext context, {String initial = 'root'}) async {\n    var level = initial;\n", 1)

k = f.index(F_CLS)
f = f[:k] + fp
f = f.replace(F_IMP1, F_IMP1 + "import 'dart:typed_data';\n", 1)
f = f.replace(F_IMP2, F_IMP2 + "import 'package:syncfusion_flutter_pdf/pdf.dart' as sfpdf;\n", 1)

open(H, 'w', encoding='utf-8').write(h)
open(A, 'w', encoding='utf-8').write(a)
open(C, 'w', encoding='utf-8').write(c)
open(F, 'w', encoding='utf-8').write(f)
print('asama 2 uygulandi')
PYEOF
