# Normal goruntuleyici: tek dokunusla tam ekran. Ust ve alt cubuk PDF'in ustunde
# animasyonla kayar (PDF alani yeniden olculmez), dosya adi/alt cubuk metni duzeltmeleri.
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


DUR = "const Duration(milliseconds: 260)"

rep("  File? _bigFile;\n", "  File? _bigFile;\n  bool _fs = false;\n")
rep("  Future<void> _jumpToPageDialog() async {\n",
    "  void _toggleFs() {\n"
    "    setState(() => _fs = !_fs);\n"
    "    SystemChrome.setEnabledSystemUIMode(\n"
    "      _fs ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,\n"
    "    );\n"
    "  }\n\n"
    "  Future<void> _jumpToPageDialog() async {\n")
rep("    _deleteTempQuiet(_tempViewFile);\n    super.dispose();",
    "    _deleteTempQuiet(_tempViewFile);\n"
    "    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);\n"
    "    super.dispose();")
rep("  Future<void> _handlePageTap(PdfGestureDetails details) async {\n",
    "  Future<void> _handlePageTap(PdfGestureDetails details) async {\n"
    "    if (_activeTool == _ProTool.none) {\n"
    "      _toggleFs();\n"
    "      return;\n"
    "    }\n")

# Ust cubuk: sabit boyutlu, PDF'in ustunde kayar + solar.
# Kapanis: AppBar + AnimatedOpacity + AnimatedSlide + IgnorePointer + PreferredSize = 5 parantez.
rep("    return Scaffold(\n      appBar: AppBar(\n        title: _isSearching",
    "    return Scaffold(\n"
    "      extendBody: true,\n"
    "      extendBodyBehindAppBar: true,\n"
    "      appBar: PreferredSize(\n"
    "        preferredSize: const Size.fromHeight(kToolbarHeight),\n"
    "        child: IgnorePointer(\n"
    "          ignoring: _fs,\n"
    "          child: AnimatedSlide(\n"
    "            offset: _fs ? const Offset(0, -1.3) : Offset.zero,\n"
    "            duration: " + DUR + ",\n"
    "            curve: Curves.easeInOutCubic,\n"
    "            child: AnimatedOpacity(\n"
    "              opacity: _fs ? 0.0 : 1.0,\n"
    "              duration: " + DUR + ",\n"
    "              child: AppBar(\n"
    "        title: _isSearching")
rep("        ],\n      ),\n      body: Stack(\n",
    "        ],\n      ),\n            ),\n          ),\n        ),\n      ),\n      body: Stack(\n")

# Bant/secili isaret cubugu ust cubugun altinda kalmasin.
rep("          Column(\n            children: [\n              if (_activeBannerText != null)\n",
    "          Column(\n            children: [\n"
    "              if (_activeBannerText != null || _selectedAnnotation != null)\n"
    "                SizedBox(height: kToolbarHeight + MediaQuery.of(context).padding.top),\n"
    "              if (_activeBannerText != null)\n")

# Alt cubuk: kayar + solar.
rep("      bottomNavigationBar: SafeArea(\n        child: Container(\n          height: 64,",
    "      bottomNavigationBar: IgnorePointer(\n"
    "        ignoring: _fs,\n"
    "        child: AnimatedSlide(\n"
    "          offset: _fs ? const Offset(0, 1.3) : Offset.zero,\n"
    "          duration: " + DUR + ",\n"
    "          curve: Curves.easeInOutCubic,\n"
    "          child: AnimatedOpacity(\n"
    "            opacity: _fs ? 0.0 : 1.0,\n"
    "            duration: " + DUR + ",\n"
    "            child: SafeArea(\n        child: Container(\n          height: 64,")
rep("      ),\n    );\n  }\n}\n\nclass _ProToolBtn extends",
    "      ),\n          ),\n        ),\n      ),\n    );\n  }\n}\n\nclass _ProToolBtn extends")

rep("                    style: const TextStyle(fontSize: 16),\n                    overflow: TextOverflow.ellipsis,",
    "                    style: const TextStyle(fontSize: 14),\n                    maxLines: 1,\n                    overflow: TextOverflow.ellipsis,")
rep("              label,\n              style: TextStyle(\n                fontSize: 11,",
    "              label,\n              maxLines: 1,\n              softWrap: false,\n              overflow: TextOverflow.visible,\n              style: TextStyle(\n                fontSize: 11,")
open(p, 'w', encoding='utf-8').write(s)
print('tam ekran yamasi uygulandi')
