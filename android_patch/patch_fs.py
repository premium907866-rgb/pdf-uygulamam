# Normal goruntuleyici: tam ekran (tek dokunus), dosya adi ve alt cubuk metni duzeltmeleri.
import sys

p = sys.argv[1]
s = open(p, encoding='utf-8').read()
if '_fs' in s and '_toggleFs' in s:
    print('tam ekran yamasi zaten var')
    sys.exit(0)


def rep(old, new):
    global s
    assert s.count(old) == 1, 'Yama yeri bulunamadi: ' + old[:50]
    s = s.replace(old, new)


rep("  File? _bigFile;\n", "  File? _bigFile;\n  bool _fs = false;\n")
rep("  void dispose() {\n    _searchResult.clear();",
    "  void dispose() {\n    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);\n    _searchResult.clear();")
rep("  Future<void> _jumpToPageDialog() async {\n",
    "  void _toggleFs() {\n"
    "    setState(() => _fs = !_fs);\n"
    "    SystemChrome.setEnabledSystemUIMode(\n"
    "      _fs ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,\n"
    "    );\n"
    "  }\n\n"
    "  Future<void> _jumpToPageDialog() async {\n")
rep("  Future<void> _handlePageTap(PdfGestureDetails details) async {\n",
    "  Future<void> _handlePageTap(PdfGestureDetails details) async {\n"
    "    if (_activeTool == _ProTool.none) {\n"
    "      _toggleFs();\n"
    "      return;\n"
    "    }\n")
rep("    return Scaffold(\n      appBar: AppBar(\n        title: _isSearching",
    "    return Scaffold(\n      appBar: _fs ? null : AppBar(\n        title: _isSearching")
rep("      bottomNavigationBar: SafeArea(\n        child: Container(\n          height: 64,",
    "      bottomNavigationBar: _fs ? null : SafeArea(\n        child: Container(\n          height: 64,")
rep("            IconButton(\n              tooltip: 'Ara',",
    "            IconButton(\n              tooltip: 'Tam Ekran',\n              icon: const Icon(Icons.fullscreen),\n              onPressed: _toggleFs,\n            ),\n            IconButton(\n              tooltip: 'Ara',")
rep("                    style: const TextStyle(fontSize: 16),\n                    overflow: TextOverflow.ellipsis,",
    "                    style: const TextStyle(fontSize: 14),\n                    maxLines: 1,\n                    overflow: TextOverflow.ellipsis,")
rep("              label,\n              style: TextStyle(\n                fontSize: 11,",
    "              label,\n              maxLines: 1,\n              softWrap: false,\n              overflow: TextOverflow.visible,\n              style: TextStyle(\n                fontSize: 11,")
open(p, 'w', encoding='utf-8').write(s)
print('tam ekran yamasi uygulandi')
