# Derleme sirasinda build_proj/lib/main.dart dosyasina Kalem ve Yazi Duzelt
# dugmelerini ekler. Kodlari lib/page_editor.dart icindedir.
import sys

p = sys.argv[1]
s = open(p, encoding='utf-8').read()


def rep(old, new):
    global s
    assert s.count(old) == 1, 'Yama yeri bulunamadi: ' + old[:50]
    s = s.replace(old, new)


rep(
    "import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';\n",
    "import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';\nimport 'page_editor.dart';\n",
)

METHODS = """  Future<void> _openPenEditor() async {
    if (_totalPages == 0) return;
    final base = await _getLatestBytesFromViewer();
    if (!mounted) return;
    final result = await Navigator.push<Uint8List>(
      context,
      MaterialPageRoute(
        builder: (_) => PenEditorScreen(
          bytes: base,
          pageIndex: _currentPage - 1,
          password: _knownPassword,
        ),
      ),
    );
    if (result != null) {
      _reloadViewerWith(result, targetPage: _currentPage);
      _showSnack('Cizim sayfaya eklendi.');
    }
  }

  Future<void> _openTextFixer() async {
    if (_totalPages == 0) return;
    final base = await _getLatestBytesFromViewer();
    if (!mounted) return;
    final result = await Navigator.push<Uint8List>(
      context,
      MaterialPageRoute(
        builder: (_) => TextFixScreen(
          bytes: base,
          pageIndex: _currentPage - 1,
          password: _knownPassword,
        ),
      ),
    );
    if (result != null) {
      _reloadViewerWith(result, targetPage: _currentPage);
      _showSnack('Yazi duzeltildi.');
    }
  }

"""

rep(
    "  Future<void> _openSignaturePad() async {\n",
    METHODS + "  Future<void> _openSignaturePad() async {\n",
)

BUTTONS = """                onTap: _rotateCurrentPage,
              ),
              _ToolBtn(
                icon: Icons.edit,
                label: 'Kalem',
                active: false,
                onTap: _openPenEditor,
              ),
              _ToolBtn(
                icon: Icons.edit_note,
                label: 'Yazi Duzelt',
                active: false,
                onTap: _openTextFixer,
              ),
"""

rep(
    "                onTap: _rotateCurrentPage,\n              ),\n",
    BUTTONS,
)

open(p, 'w', encoding='utf-8').write(s)
