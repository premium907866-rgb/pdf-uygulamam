# Normal okuyucu menusune 'Sayfalari Kirp' ekler.
import sys

p = sys.argv[1]
s = open(p, encoding='utf-8').read()
if 'CropScreen' in s:
    print('kirpma yamasi zaten var')
    sys.exit(0)


def rep(old, new):
    global s
    assert s.count(old) == 1, 'Yama yeri bulunamadi: ' + old[:60]
    s = s.replace(old, new)


rep("import 'pro_tools.dart' show ProPageOrganizerScreen;\n",
    "import 'crop_screen.dart' show CropScreen;\nimport 'pro_tools.dart' show ProPageOrganizerScreen;\n")

rep("  Future<void> _openPageStudio() async {\n",
    "  Future<void> _openCropEditor() async {\n"
    "    _setTool(_ProTool.none);\n"
    "    setState(() => _isBusy = true);\n"
    "    Uint8List base;\n"
    "    try {\n"
    "      base = await _ensureBytes();\n"
    "    } catch (e) {\n"
    "      if (mounted) setState(() => _isBusy = false);\n"
    "      _showSnack('Hata: $e');\n"
    "      return;\n"
    "    }\n"
    "    if (!mounted) return;\n"
    "    setState(() => _isBusy = false);\n"
    "    final pageNum = _pageNotifier.value;\n"
    "    final out = await Navigator.push<Uint8List?>(\n"
    "      context,\n"
    "      MaterialPageRoute(\n"
    "        builder: (_) => CropScreen(\n"
    "          bytes: base,\n"
    "          pageIndex: (pageNum - 1).clamp(0, 9999).toInt(),\n"
    "          password: _knownPassword,\n"
    "        ),\n"
    "      ),\n"
    "    );\n"
    "    if (out != null && mounted) {\n"
    "      await _reloadViewerWith(out, targetPage: pageNum);\n"
    "      _showSnack('Kırpma uygulandı.');\n"
    "    }\n"
    "  }\n\n"
    "  Future<void> _openPageStudio() async {\n")

rep("                  case 'rotate':\n                    await _rotateCurrentPage();\n",
    "                  case 'rotate':\n                    await _rotateCurrentPage();\n"
    "                  case 'crop':\n                    await _openCropEditor();\n")

rep("                _menuRow('rotate', Icons.rotate_right, 'Bu Sayfayı 90° Döndür'),\n",
    "                _menuRow('rotate', Icons.rotate_right, 'Bu Sayfayı 90° Döndür'),\n"
    "                _menuRow('crop', Icons.crop, 'Sayfaları Kırp'),\n")

open(p, 'w', encoding='utf-8').write(s)
print('kirpma menusu eklendi')
