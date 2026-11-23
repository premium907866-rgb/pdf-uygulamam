# Kutuphaneye her kayittan sonra: 'Kaydedildi' cubugu + Paylas + Ad Degistir.
# Merkezi nokta PdfService.saveBytesToLibrary oldugu icin tum araclar otomatik kapsanir.
import sys

p = sys.argv[1]
s = open(p, encoding='utf-8').read()
if 'pdfMessengerKey' in s:
    print('paylas yamasi zaten var')
    sys.exit(0)


def rep(old, new):
    global s
    assert s.count(old) == 1, 'Yama yeri bulunamadi: ' + old[:60]
    s = s.replace(old, new)


rep("void main() {\n",
    "final GlobalKey<ScaffoldMessengerState> pdfMessengerKey =\n"
    "    GlobalKey<ScaffoldMessengerState>();\n"
    "final GlobalKey<NavigatorState> pdfNavKey = GlobalKey<NavigatorState>();\n\n"
    "void main() {\n")

rep("      home: const AppShell(),\n",
    "      scaffoldMessengerKey: pdfMessengerKey,\n"
    "      navigatorKey: pdfNavKey,\n"
    "      home: const AppShell(),\n")

rep("    await file.writeAsBytes(bytes, flush: true);\n    return file;\n  }\n",
    "    await file.writeAsBytes(bytes, flush: true);\n"
    "    _announceSaved(file);\n"
    "    return file;\n  }\n\n"
    "  static void _announceSaved(File file) {\n"
    "    final m = pdfMessengerKey.currentState;\n"
    "    if (m == null) return;\n"
    "    final name = file.path.split('/').last;\n"
    "    m.hideCurrentSnackBar();\n"
    "    m.showSnackBar(\n"
    "      SnackBar(\n"
    "        duration: const Duration(seconds: 9),\n"
    "        content: Row(\n"
    "          children: [\n"
    "            Expanded(\n"
    "              child: Text(\n"
    "                'Kaydedildi: $name',\n"
    "                maxLines: 1,\n"
    "                overflow: TextOverflow.ellipsis,\n"
    "              ),\n"
    "            ),\n"
    "            TextButton(\n"
    "              onPressed: () => _renameAfterSave(file),\n"
    "              child: const Text('Ad Değiştir'),\n"
    "            ),\n"
    "          ],\n"
    "        ),\n"
    "        action: SnackBarAction(\n"
    "          label: 'Paylaş',\n"
    "          onPressed: () {\n"
    "            SharePlus.instance.share(\n"
    "              ShareParams(files: [XFile(file.path)], subject: name),\n"
    "            );\n"
    "          },\n"
    "        ),\n"
    "      ),\n"
    "    );\n"
    "  }\n\n"
    "  static Future<void> _renameAfterSave(File file) async {\n"
    "    final ctx = pdfNavKey.currentContext;\n"
    "    if (ctx == null) return;\n"
    "    pdfMessengerKey.currentState?.hideCurrentSnackBar();\n"
    "    final oldName = file.path.split('/').last.replaceAll(RegExp(r'\\.pdf$', caseSensitive: false), '');\n"
    "    final ctrl = TextEditingController(text: oldName);\n"
    "    final name = await showDialog<String>(\n"
    "      context: ctx,\n"
    "      builder: (dctx) => AlertDialog(\n"
    "        title: const Text('Ad Değiştir'),\n"
    "        content: TextField(\n"
    "          controller: ctrl,\n"
    "          autofocus: true,\n"
    "          decoration: const InputDecoration(\n"
    "            labelText: 'Yeni dosya adı',\n"
    "            border: OutlineInputBorder(),\n"
    "          ),\n"
    "          onSubmitted: (v) => Navigator.pop(dctx, v),\n"
    "        ),\n"
    "        actions: [\n"
    "          TextButton(\n"
    "            onPressed: () => Navigator.pop(dctx),\n"
    "            child: const Text('İptal'),\n"
    "          ),\n"
    "          FilledButton(\n"
    "            onPressed: () => Navigator.pop(dctx, ctrl.text),\n"
    "            child: const Text('Kaydet'),\n"
    "          ),\n"
    "        ],\n"
    "      ),\n"
    "    );\n"
    "    final n = (name ?? '').trim();\n"
    "    if (n.isEmpty || n == oldName) return;\n"
    "    try {\n"
    "      final renamed = await renameSavedPdf(file, n);\n"
    "      pdfMessengerKey.currentState?.showSnackBar(\n"
    "        SnackBar(content: Text('Yeni ad: ${renamed.path.split('/').last}')),\n"
    "      );\n"
    "    } catch (e) {\n"
    "      pdfMessengerKey.currentState?.showSnackBar(\n"
    "        SnackBar(content: Text('Ad değiştirilemedi: $e')),\n"
    "      );\n"
    "    }\n"
    "  }\n")

open(p, 'w', encoding='utf-8').write(s)
print('paylas/ad degistir cubugu eklendi')
