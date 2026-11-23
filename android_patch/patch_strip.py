# Hizli okuyucu: kaydirma sirasinda alt serit onizlemeleri cizilmez (ana sayfalara oncelik),
# kaydirma 250 ms durunca geri gelir.
import sys

p = sys.argv[1]
s = open(p, encoding='utf-8').read()
if '_idleTimer' in s:
    print('serit yamasi zaten var')
    sys.exit(0)


def rep(old, new):
    global s
    assert s.count(old) == 1, 'Yama yeri bulunamadi: ' + old[:60]
    s = s.replace(old, new)


rep("import 'dart:io';\n", "import 'dart:async';\nimport 'dart:io';\n")

rep("  void _syncPage() {\n    try {\n",
    "  void _syncPage() {\n    _noteScroll();\n    try {\n")

rep("  void _setPage(int p) {\n",
    "  Timer? _idleTimer;\n"
    "  bool _scrollQueued = false;\n"
    "  final ValueNotifier<bool> _scrolling = ValueNotifier<bool>(false);\n\n"
    "  void _noteScroll() {\n"
    "    if (!_showStrip) return;\n"
    "    if (!_scrolling.value && !_scrollQueued) {\n"
    "      _scrollQueued = true;\n"
    "      WidgetsBinding.instance.addPostFrameCallback((_) {\n"
    "        _scrollQueued = false;\n"
    "        if (mounted) _scrolling.value = true;\n"
    "      });\n"
    "    }\n"
    "    _idleTimer?.cancel();\n"
    "    _idleTimer = Timer(const Duration(milliseconds: 250), () {\n"
    "      if (mounted) _scrolling.value = false;\n"
    "    });\n"
    "  }\n\n"
    "  void _setPage(int p) {\n")

rep("    _tick.dispose();\n    super.dispose();\n",
    "    _idleTimer?.cancel();\n    _scrolling.dispose();\n    _tick.dispose();\n    super.dispose();\n")

rep("                        child: PdfPageView(\n"
    "                          document: document,\n"
    "                          pageNumber: i + 1,\n"
    "                          alignment: Alignment.center,\n"
    "                        ),\n",
    "                        child: ValueListenableBuilder<bool>(\n"
    "                          valueListenable: _scrolling,\n"
    "                          builder: (context, sc, _) => sc\n"
    "                              ? const SizedBox.expand()\n"
    "                              : PdfPageView(\n"
    "                                  document: document,\n"
    "                                  pageNumber: i + 1,\n"
    "                                  alignment: Alignment.center,\n"
    "                                ),\n"
    "                        ),\n")

open(p, 'w', encoding='utf-8').write(s)
print('serit erteleme eklendi')
