#!/bin/bash
# Tek seferlik: sekmeli PDF goruntuleyiciye baglanir.
python3 - <<'PYEOF'
import os
p = 'build_proj/lib/big_viewer.dart'
if not os.path.exists(p):
    print('YOK')
else:
    t = open(p, encoding='utf-8').read()
    A_IMP = "import 'pen_more_sheet.dart';"
    A_INIT = "    RecentStore.add(widget.file.path, widget.title);\n"
    A_DISP = "    ResumeStore.saveFrom(widget.file.path, _controller);\n"
    A_LEAVE = "  Future<void> _confirmLeave() async {"
    A_SC = "      child: Scaffold(\n        body: Stack("
    miss = [x[:40] for x in (A_IMP, A_INIT, A_DISP, A_LEAVE, A_SC) if x not in t]
    if 'PdfTabs' in t or miss:
        print('ATLANDI/BULUNAMADI', miss)
    else:
        methods = """  bool _tabSwitching = false;
  VoidCallback? _tabsL;

  void _tabGo(TabEntry t) {
    _tabSwitching = true;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => BigPdfViewerScreen(file: File(t.path), title: t.title)),
    );
  }

  Future<void> _switchTab(TabEntry t) async {
    if (t.path == widget.file.path) return;
    if (_dirty) {
      await _saveInk();
      if (!mounted || _dirty) return;
    }
    _tabGo(t);
  }

  Future<void> _closeTab(TabEntry t) async {
    final list = PdfTabs.tabs.value;
    if (t.path != widget.file.path) {
      PdfTabs.remove(t.path);
      return;
    }
    if (_dirty) {
      await _saveInk();
      if (!mounted || _dirty) return;
    }
    final i = list.indexWhere((e) => e.path == t.path);
    final rest = list.where((e) => e.path != t.path).toList();
    if (rest.isEmpty) {
      Navigator.pop(context);
      return;
    }
    final nx = rest[math.min(i < 0 ? 0 : i, rest.length - 1)];
    PdfTabs.remove(t.path);
    _tabGo(nx);
  }

  Future<void> _addTab() async {
    final r = await PdfTabs.pickRecent(context);
    if (r == null || !mounted) return;
    await _switchTab(r);
  }

"""
        t = t.replace(A_IMP, A_IMP + "\nimport 'pdf_tabs.dart';", 1)
        t = t.replace(A_INIT, A_INIT + "    PdfTabs.register(widget.file.path, widget.title);\n    _tabsL = () {\n      if (mounted) setState(() {});\n    };\n    PdfTabs.tabs.addListener(_tabsL!);\n", 1)
        t = t.replace(A_DISP, A_DISP + "    if (_tabsL != null) PdfTabs.tabs.removeListener(_tabsL!);\n    if (!_tabSwitching) PdfTabs.removeLater(widget.file.path);\n", 1)
        t = t.replace(A_LEAVE, methods + A_LEAVE, 1)
        t = t.replace(A_SC, "      child: Scaffold(\n        appBar: PdfTabs.bar(context, widget.file.path, _switchTab, _closeTab, _addTab),\n        body: Stack(", 1)
        open(p, 'w', encoding='utf-8').write(t)
        print('sekmeler baglandi')
PYEOF
