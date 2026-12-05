import os
import sys

L = sys.argv[1]


def edit(name, pairs, tag):
    path = os.path.join(L, name)
    try:
        s = open(path, encoding='utf-8').read()
    except Exception as e:
        print(tag, ': dosya yok', e)
        return
    for a, b in pairs:
        if s.count(a) != 1:
            print(tag, ': isaret yok ->', a[:60].replace('\n', ' '))
            return
    for a, b in pairs:
        s = s.replace(a, b, 1)
    open(path, 'w', encoding='utf-8').write(s)
    print(tag, ': tamam')


# ---- 1) Derleme hatasi: PointerDeviceKind ----
V = 'big_viewer.dart'
s0 = open(os.path.join(L, V), encoding='utf-8').read()
if "show PointerDeviceKind" not in s0:
    open(os.path.join(L, V), 'w', encoding='utf-8').write("import 'package:flutter/gestures.dart' show PointerDeviceKind;\n" + s0)
    print('gestures: eklendi')

# ---- 2) Kalem cubugu: Sekiller, aux satiri, Diger menusu ----
AUX = """          if (_aux != 0 && !(_aux == 1 && _sel.isNotEmpty))
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(18),
              ),
              child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: _auxRow()),
            ),
"""
MORE = """                item(Icons.emoji_emotions_outlined, 'Çıkartma ve Damga', () {
                  Navigator.pop(ctx);
                  _setAux(2);
                }),
                item(Icons.touch_app_outlined, 'Lazer İşaretçi', () {
                  Navigator.pop(ctx);
                  _setAux(3);
                }),
                item(Icons.format_underlined, 'Alt Çizgi', () {
                  Navigator.pop(ctx);
                  _setTool(_Tool.line);
                }),
                item(Icons.border_color_outlined, 'Bant Fosforlu', () {
                  Navigator.pop(ctx);
                  _setTool(_Tool.hl);
                  setState(() => _tape = true);
                }),
                item(Icons.auto_fix_normal_outlined, 'Silgi Modu: ${_eraseMode == 0 ? 'Çizgi sil' : 'Alan sil'}', () {
                  Navigator.pop(ctx);
                  setState(() => _eraseMode = _eraseMode == 0 ? 1 : 0);
                  _snack(_eraseMode == 0 ? 'Silgi: dokunduğun çizgi tamamen silinir.' : 'Silgi: sadece sürttüğün yer silinir.');
                  _setTool(_Tool.eraser);
                }),
                item(Icons.spellcheck, 'Metni Düzelt', () {
                  Navigator.pop(ctx);
                  _setTool(_Tool.fix);
                }),
                item(Icons.visibility_off_outlined, 'Karartma', () {
                  Navigator.pop(ctx);
                  _setTool(_Tool.redact);
                }),
"""
edit(V, [
    ("      case 'Şekiller':\n        _setTool(_Tool.line);\n        break;\n",
     "      case 'Şekiller':\n        _setTool(_Tool.pen);\n        setState(() => _shapeFix = !_shapeFix);\n        _snack(_shapeFix ? 'Şekil düzeltme açık: çizdiğin daire, kare ve çizgi düzgünleşir.' : 'Şekil düzeltme kapalı.');\n        break;\n"),
    ("(_tool == _Tool.text ? 'Metin' : (_tool == _Tool.line ? 'Şekiller' : 'Kalem'))",
     "(_tool == _Tool.text ? 'Metin' : (_shapeFix ? 'Şekiller' : 'Kalem'))"),
    ("          child: PdfPenToolbar(\n",
     "          child: Column(\n            mainAxisSize: MainAxisSize.min,\n            crossAxisAlignment: CrossAxisAlignment.start,\n            children: [\n          PdfPenToolbar(\n"),
    ("            }),\n          ),\n        ),\n      ),\n    );\n  }\n\n  Widget _drawTop(BuildContext context) {",
     "            }),\n          ),\n" + AUX + "        ],\n          ),\n        ),\n      ),\n    );\n  }\n\n  Widget _drawTop(BuildContext context) {"),
    ("                item(Icons.assignment_outlined, 'Formu Doldur', () => run('form')),\n",
     "                item(Icons.assignment_outlined, 'Formu Doldur', () => run('form')),\n" + MORE),
], 'kalem menusu')

# ---- 3) Araclar: 6 araci kaydet ----
edit('tools_screen.dart', [
    ("  @override\n  Widget build(BuildContext context) {\n    return Scaffold(\n      body: Stack(\n        children: [\n          Offstage(",
     "  @override\n  Widget build(BuildContext context) {\n"
     "    ToolRegistry.reg(Icons.edit_document, 'Form Doldur', Colors.indigo, () => ViewerExtras.fillFormPick(context));\n"
     "    ToolRegistry.reg(Icons.format_list_numbered, 'Gelişmiş Sayfa Numarası', Colors.deepPurple, () => PageNumberTool.run(context));\n"
     "    ToolRegistry.reg(Icons.compare, 'PDF Karşılaştır', Colors.teal, () => CompareTool.run(context));\n"
     "    ToolRegistry.reg(Icons.sticky_note_2_outlined, 'Vurgu ve Notlar', Colors.amber.shade800, () => NotesList.pick(context));\n"
     "    ToolRegistry.reg(Icons.note_add_outlined, 'Boş Defter', Colors.indigo, () => PaperTool.run(context));\n"
     "    ToolRegistry.reg(Icons.manage_search, 'OCR (Metin Tanıma)', Colors.teal, () => OcrTool.pick(context));\n"
     "    return Scaffold(\n      body: Stack(\n        children: [\n          Offstage("),
], 'araclar')

# ---- 4) Ana sayfa: Gecmis ----
HIST = """  Future<void> _showRecentAll() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.75),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Text('Geçmiş (${_recent.length})', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              if (_recent.isEmpty)
                const Padding(padding: EdgeInsets.fromLTRB(20, 8, 20, 24), child: Text('Henüz dosya açmadın.'))
              else
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final r in _recent)
                        ListTile(
                          leading: PdfThumb(File(r.path), width: 38, height: 50, radius: 8),
                          title: Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(_recentDetails(r)),
                          onTap: () {
                            Navigator.pop(ctx);
                            _openFile(File(r.path), r.name);
                          },
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

"""
edit('home_hero.dart', [
    ("_qaTile(Icons.access_time_filled_rounded, 'Geçmiş', const Color(0xFFE3F1EF), const Color(0xFF168A7C), widget.onFiles),",
     "_qaTile(Icons.access_time_filled_rounded, 'Geçmiş', const Color(0xFFE3F1EF), const Color(0xFF168A7C), _showRecentAll),"),
    ("  Future<void> _moreHome(String v) async {", HIST + "  Future<void> _moreHome(String v) async {"),
], 'ana sayfa')

# ---- 5) Uygulama: mesaj anahtarlari + geri tusu ----
edit('app_main.dart', [
    ("import 'files_screen.dart';\n", "import 'files_screen.dart';\nimport 'main.dart' show pdfMessengerKey, pdfNavKey;\n"),
    ("      scrollBehavior: const IosScrollBehavior(),\n",
     "      scrollBehavior: const IosScrollBehavior(),\n      scaffoldMessengerKey: pdfMessengerKey,\n      navigatorKey: pdfNavKey,\n"),
    ("      child: Scaffold(\n        backgroundColor: AppTheme.bg(context),",
     "      child: PopScope(\n        canPop: _index == 0,\n        onPopInvokedWithResult: (didPop, _) {\n          if (!didPop) setState(() => _index = 0);\n        },\n        child: Scaffold(\n        backgroundColor: AppTheme.bg(context),"),
    ("        bottomNavigationBar: _bottomBar(),\n      ),\n    );",
     "        bottomNavigationBar: _bottomBar(),\n      ),\n      ),\n    );"),
], 'uygulama')
