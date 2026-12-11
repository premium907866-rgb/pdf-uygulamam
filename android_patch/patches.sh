#!/bin/bash
# Tek seferlik: defter iyilestirmeleri kaynak koda islenir.
python3 - <<'PYEOF'
import os

def rep(path, old, new):
    p = 'build_proj/lib/' + path
    if not os.path.exists(p):
        print('YOK', path)
        return
    t = open(p, encoding='utf-8').read()
    if old not in t:
        print('BULUNAMADI', path, old[:50])
        return
    open(p, 'w', encoding='utf-8').write(t.replace(old, new, 1))

# ---- paper_tool.dart ----
rep('paper_tool.dart', 'bool _cover = false;', 'bool _cover = true;')
rep('paper_tool.dart', "import 'main.dart' show PdfService;", "import 'main.dart' show PdfService;\nimport 'big_viewer.dart' show BigPdfViewerScreen;")
rep('paper_tool.dart', 'ProPdfViewerScreen(initialBytes: out.bytes, title: out.name, sourceFile: saved, displayFile: saved)', 'BigPdfViewerScreen(file: saved!, title: out.name)')
OLDNAME = """        final name = 'Defter_${_fold(_kinds[_kind]).replaceAll(' ', '')}_${stamp.day}-${stamp.month}_${stamp.hour}${stamp.minute}.pdf'
            .replaceAll('(', '')
            .replaceAll(')', '');"""
NEWNAME = """        const mons = ['Oca', 'Şub', 'Mar', 'Nis', 'May', 'Haz', 'Tem', 'Ağu', 'Eyl', 'Eki', 'Kas', 'Ara'];
        final ct = _coverTitle.text.trim();
        final nm = (_cover && ct.isNotEmpty && ct != 'Defterim') ? ct : _kinds[_kind].split(' (').first;
        final hm = '${stamp.hour.toString().padLeft(2, '0')}.${stamp.minute.toString().padLeft(2, '0')}';
        final name = 'Defter ${nm.replaceAll(RegExp(r'[/:*?"<>|]'), '_')} ${stamp.day} ${mons[stamp.month - 1]} $hm.pdf';"""
rep('paper_tool.dart', OLDNAME, NEWNAME)

# ---- home_hero.dart ----
rep('home_hero.dart', "import 'main.dart' show PdfService;", "import 'main.dart' show PdfService;\nimport 'big_viewer.dart' show BigPdfViewerScreen;")
rep('home_hero.dart', 'MaterialPageRoute(builder: (_) => ProPdfViewerScreen(title: r.name, sourceFile: f, displayFile: f)),', 'MaterialPageRoute(builder: (_) => _isNb(r.name) ? BigPdfViewerScreen(file: f, title: r.name) : ProPdfViewerScreen(title: r.name, sourceFile: f, displayFile: f)),')
rep('home_hero.dart', 'MaterialPageRoute(builder: (_) => ProPdfViewerScreen(title: name, sourceFile: f, displayFile: f)),', 'MaterialPageRoute(builder: (_) => _isNb(name) ? BigPdfViewerScreen(file: f, title: name) : ProPdfViewerScreen(title: name, sourceFile: f, displayFile: f)),')
rep('home_hero.dart', '  int _trashCount = 0;\n', '  int _trashCount = 0;\n  List<File> _nbFiles = [];\n')
rep('home_hero.dart', '      var pdfs = 0;\n', '      var pdfs = 0;\n      final nbs = <File>[];\n')
rep('home_hero.dart', 'if (favNames.contains(e.path) || favNames.contains(base)) favFiles.add(e);', 'if (favNames.contains(e.path) || favNames.contains(base)) favFiles.add(e);\n          if (_isNb(base)) nbs.add(e);')
rep('home_hero.dart', 'if (favNames.contains(f.path) || favNames.contains(_base(f.path))) favFiles.add(f);', 'if (favNames.contains(f.path) || favNames.contains(_base(f.path))) favFiles.add(f);\n              if (_isNb(_base(f.path))) nbs.add(f);')
rep('home_hero.dart', '          _trashCount = trash;\n', '          _trashCount = trash;\n          _nbFiles = nbs;\n')
rep('home_hero.dart', "                _libRow('Favoriler',", "                _libRow('Defterler', '${_nbFiles.length} defter', Icons.menu_book_rounded, AppTheme.purple, () {\n                  if (_nbFiles.isEmpty) {\n                    _msg('Henüz defter yok.');\n                  } else {\n                    _showCol(_Col('Defterler', false, _nbFiles));\n                  }\n                }),\n                _libRow('Favoriler',")

# ---- big_viewer.dart: defter acilinca dogrudan kalem modu ----
rep('big_viewer.dart', '    _view = widget.file;\n    WidgetsBinding.instance.addPostFrameCallback((_) => _checkDraft());', "    _view = widget.file;\n    if (widget.title.startsWith('Defter ') || widget.title.startsWith('Defter_')) {\n      WidgetsBinding.instance.addPostFrameCallback((_) {\n        if (mounted && _tool == _Tool.off) _setTool(_Tool.pen);\n      });\n    }\n    WidgetsBinding.instance.addPostFrameCallback((_) => _checkDraft());")
PYEOF
