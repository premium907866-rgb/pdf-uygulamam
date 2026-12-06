import os
import sys

L = sys.argv[1]


def rd(n):
    return open(os.path.join(L, n), encoding='utf-8').read()


def wr(n, s):
    open(os.path.join(L, n), 'w', encoding='utf-8').write(s)


def edit(name, pairs, tag):
    try:
        s = rd(name)
    except Exception as e:
        print(tag, ': dosya yok', e)
        return False
    for a, b in pairs:
        if s.count(a) != 1:
            print(tag, ': isaret yok ->', a[:70].replace('\n', ' '))
            return False
    for a, b in pairs:
        s = s.replace(a, b, 1)
    wr(name, s)
    print(tag, ': tamam')
    return True


KIND = r"""Widget _kindBox(String name) {
  final l = name.toLowerCase();
  IconData ic = Icons.insert_drive_file_rounded;
  Color fg = const Color(0xFF6B7285);
  Color bg = const Color(0xFFECEEF5);
  if (l.endsWith('.pdf')) {
    ic = Icons.picture_as_pdf_rounded;
    fg = const Color(0xFFE5383B);
    bg = const Color(0xFFFFEBEC);
  } else if (l.endsWith('.doc') || l.endsWith('.docx')) {
    ic = Icons.description_rounded;
    fg = const Color(0xFF2B6CD9);
    bg = const Color(0xFFE4ECFF);
  } else if (l.endsWith('.xls') || l.endsWith('.xlsx')) {
    ic = Icons.table_chart_rounded;
    fg = const Color(0xFF1E8E4E);
    bg = const Color(0xFFE3F4EA);
  }
  return Container(
    width: 47,
    height: 53,
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(9)),
    child: Icon(ic, color: fg, size: 28),
  );
}

class DocumentRow extends StatelessWidget {"""

OLDBOX = """              Container(
                width: 47,
                height: 53,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEBEC),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(Icons.picture_as_pdf_rounded, color: Color(0xFFE5383B), size: 28),
              ),
"""

RENAME = r"""if (d.name.toLowerCase().endsWith('.pdf')) {
        await PdfService.renameSavedPdf(d.file, n);
      } else {
        final dot = d.name.lastIndexOf('.');
        final ext = dot >= 0 ? d.name.substring(dot) : '';
        var nn = n.trim().replaceAll(RegExp(r'[\\/]'), '_');
        if (ext.isNotEmpty && !nn.toLowerCase().endsWith(ext.toLowerCase())) nn = nn + ext;
        try {
          await d.file.rename('${d.file.parent.path}/$nn');
        } catch (_) {}
      }"""

IMPORT = r"""if (picked.name.toLowerCase().endsWith('.pdf')) {
        await PdfService.saveBytesToLibrary(bytes, picked.name);
      } else {
        final r = _root ?? await PdfService.getSavedPdfsDir();
        await File('${r.path}/${picked.name}').writeAsBytes(bytes);
      }"""

edit('files_screen.dart', [
    ("import 'main.dart' show PdfService;\n", "import 'main.dart' show PdfService;\nimport 'open_handler.dart';\n"),
    ('class DocumentRow extends StatelessWidget {', KIND),
    (OLDBOX, '              _kindBox(name),\n'),
    ("if (e is File && e.path.toLowerCase().endsWith('.pdf')) {", "if (e is File && _okExt(e.path)) {"),
    ("if (f is File && f.path.toLowerCase().endsWith('.pdf')) {", "if (f is File && _okExt(f.path)) {"),
    ("final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);",
     "final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf', 'docx', 'doc', 'xlsx', 'xls', 'txt']);"),
    ('await PdfService.saveBytesToLibrary(bytes, picked.name);', IMPORT),
    ('await PdfService.renameSavedPdf(d.file, n);', RENAME),
    ("    await Navigator.push(\n      context,\n      MaterialPageRoute(builder: (_) => ProPdfViewerScreen(title: d.name, sourceFile: d.file, displayFile: d.file)),\n    );\n    await _load();",
     "    if (!d.name.toLowerCase().endsWith('.pdf')) {\n      await OpenHandler.open(context, d.file.path, d.name);\n      return;\n    }\n    await Navigator.push(\n      context,\n      MaterialPageRoute(builder: (_) => ProPdfViewerScreen(title: d.name, sourceFile: d.file, displayFile: d.file)),\n    );\n    await _load();"),
    ('  Future<File> _favFile() async {',
     "  static String _sFilter = 'Tümü';\n  static String? _sFolder;\n\n  bool _okExt(String p) {\n    final l = p.toLowerCase();\n    return l.endsWith('.pdf') || l.endsWith('.doc') || l.endsWith('.docx') || l.endsWith('.xls') || l.endsWith('.xlsx') || l.endsWith('.txt');\n  }\n\n  bool _isFav(_Doc d) => _favs.contains(d.file.path) || _favs.contains(d.name);\n\n  Future<File> _favFile() async {"),
    ('      if (!_favs.add(d.name)) _favs.remove(d.name);',
     '      final k = d.file.path;\n      if (_favs.contains(k) || _favs.contains(d.name)) {\n        _favs.remove(k);\n        _favs.remove(d.name);\n      } else {\n        _favs.add(k);\n      }'),
    ('fav: _favs.contains(d.name),', 'fav: _isFav(d),'),
    ("child: Text(_favs.contains(d.name) ? 'Favorilerden çıkar' : 'Favorilere ekle')", "child: Text(_isFav(d) ? 'Favorilerden çıkar' : 'Favorilere ekle')"),
    ('    super.initState();\n    _load();\n  }', '    super.initState();\n    _filter = _sFilter;\n    _folder = _sFolder;\n    _load();\n  }'),
    ('    final txt = AppTheme.text(context);\n    const chipBg = Color(0xFFECEEFA);', '    final txt = AppTheme.text(context);\n    _sFilter = _filter;\n    _sFolder = _folder;\n    const chipBg = Color(0xFFECEEFA);'),
], 'dosyalar')

edit('home_hero.dart', [
    ('if (favNames.contains(base)) favFiles.add(e);', 'if (favNames.contains(e.path) || favNames.contains(base)) favFiles.add(e);'),
    ('if (favNames.contains(_base(f.path))) favFiles.add(f);', 'if (favNames.contains(f.path) || favNames.contains(_base(f.path))) favFiles.add(f);'),
    ("Text('${(pct * 100).round()}%', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: txt)),",
     "Text(_homeSz(_libBytes), style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: txt)),"),
    ("'${_homeSz(_libBytes)} / 500 MB'", "'${_homeSz(_libBytes)} kullanılıyor'"),
    ('value: pct,', 'value: 1.0,'),
], 'ana sayfa')

edit('paper_tool.dart', [
    ("import 'main.dart' show PdfService;\n", "import 'main.dart' show PdfService;\nimport 'pro_viewer.dart' show ProPdfViewerScreen;\n"),
    ("    await PdfService.saveBytesToLibrary(out.bytes, out.name);\n    if (!context.mounted) return;\n    ScaffoldMessenger.of(context).showSnackBar(\n      SnackBar(content: Text('${out.name} kütüphaneye kaydedildi.')),\n    );",
     "    final saved = await PdfService.saveBytesToLibrary(out.bytes, out.name);\n    if (!context.mounted) return;\n    await Navigator.push(\n      context,\n      MaterialPageRoute(builder: (_) => ProPdfViewerScreen(initialBytes: out.bytes, title: out.name, sourceFile: saved, displayFile: saved)),\n    );"),
], 'bos defter')
