# Okuyucu: yer imi/icindekiler, form doldurma, kaldigi yeri hatirlama. Araclar'a 'Form Doldur'. Tolerant.
import os
import sys

L = sys.argv[1]

# ---------- big_viewer.dart ----------
try:
    P = os.path.join(L, 'big_viewer.dart')
    s = open(P, encoding='utf-8').read()
    assert 'resume_store.dart' not in s

    def one(old, new):
        global s
        assert s.count(old) == 1, old[:60]
        s = s.replace(old, new)

    one("_mi('jump', Icons.pin_outlined, 'Sayfaya Git'),\n",
        "_mi('jump', Icons.pin_outlined, 'Sayfaya Git'),\n"
        "                  _mi('marks', Icons.bookmarks_outlined, 'İçindekiler / Yer İmleri'),\n"
        "                  _mi('form', Icons.edit_document, 'Formu Doldur'),\n")
    one("    if (v == 'jump') {\n      await _jumpDialog();\n      return;\n    }\n",
        "    if (v == 'jump') {\n      await _jumpDialog();\n      return;\n    }\n"
        "    if (v == 'marks') {\n"
        "      await ViewerExtras.marks(\n"
        "        context,\n        widget.file.path,\n        _page.value,\n        _controller,\n"
        "        (p) => _controller.goToPage(pageNumber: p),\n      );\n      return;\n    }\n"
        "    if (v == 'form') {\n"
        "      if (_dirty) {\n        _snack('Önce çizimleri kaydedin (✓ Kaydet).');\n        return;\n      }\n"
        "      final formOut = await ViewerExtras.fillForm(context, widget.file);\n"
        "      if (formOut != null) await _applyBytes(formOut, 'Form kaydedildi.');\n"
        "      return;\n    }\n")
    one("  void dispose() {\n    _controller.removeListener(_syncPage);\n",
        "  void dispose() {\n    ResumeStore.saveFrom(widget.file.path, _controller);\n    _controller.removeListener(_syncPage);\n")
    one("  void _onPage(int? p) {\n    if (p == null || !mounted) return;\n    _setPage(p);\n    _syncPage();\n",
        "  void _onPage(int? p) {\n    if (p == null || !mounted) return;\n    _setPage(p);\n    _syncPage();\n    ResumeStore.saveFrom(widget.file.path, _controller);\n")
    one("  bool get _drawing => _tool != _Tool.off && !_nav;\n",
        "  late final Future<List<double>?> _resumeF = ResumeStore.get(widget.file.path);\n"
        "  bool _resumed = false;\n\n"
        "  bool get _drawing => _tool != _Tool.off && !_nav;\n")
    one("                    onPageChanged: _onPage,\n",
        "                    onViewerReady: (doc, c) async {\n"
        "                      if (_resumed) return;\n"
        "                      _resumed = true;\n"
        "                      final m = await _resumeF;\n"
        "                      if (m == null || m.length != 16) return;\n"
        "                      await Future.delayed(const Duration(milliseconds: 300));\n"
        "                      try {\n"
        "                        await c.goTo(Matrix4.fromList(m), duration: Duration.zero);\n"
        "                      } catch (_) {}\n"
        "                    },\n"
        "                    onPageChanged: _onPage,\n")
    s = "import 'resume_store.dart';\nimport 'viewer_extras.dart';\n" + s
    open(P, 'w', encoding='utf-8').write(s)
    print('okuyucu: yer imi, form, kaldigi yer eklendi')
except Exception as e:
    print('okuyucu atlandi:', e)

# ---------- tools_screen.dart: 'Form Doldur' kutusu ----------
try:
    P = os.path.join(L, 'tools_screen.dart')
    s = open(P, encoding='utf-8').read()
    assert 'viewer_extras.dart' not in s

    def one2(old, new):
        global s
        assert s.count(old) == 1, old[:60]
        s = s.replace(old, new)

    one2("import 'tool_registry.dart';\n", "import 'tool_registry.dart';\nimport 'viewer_extras.dart';\n")
    one2("    final byKey = <String, RegTool>{};\n",
         "    ToolRegistry.reg(Icons.edit_document, 'Form Doldur', Colors.indigo, () => ViewerExtras.fillFormPick(context));\n    final byKey = <String, RegTool>{};\n")
    one2("        ('İmzala', 'İmzala', false),\n",
         "        ('İmzala', 'İmzala', false),\n        ('FormDoldur', 'Form Doldur', false),\n")
    open(P, 'w', encoding='utf-8').write(s)
    print('araclar: Form Doldur eklendi')
except Exception as e:
    print('araclar Form Doldur atlandi:', e)
