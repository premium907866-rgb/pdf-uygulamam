# Yedek + 'Onceki Surume Don': dosya uzerine yazilmadan once son hali yedeklenir.
# Kullanim: python3 patch_backup.py <lib klasoru>. Her dosya bagimsiz, tutmayan atlanir.
import os
import sys

L = sys.argv[1]


def patch(name, steps, must_have=None):
    p = os.path.join(L, name)
    try:
        s = open(p, encoding='utf-8').read()
        if 'backupPathFor' in s or 'PdfService.backupBeforeOverwrite' in s:
            print(name + ': yedek yamasi zaten var')
            return
        if must_have:
            assert must_have in s, 'on kosul yok: ' + must_have
        for old, new in steps:
            assert s.count(old) == 1, 'Yama yeri bulunamadi: ' + old[:60]
            s = s.replace(old, new)
        open(p, 'w', encoding='utf-8').write(s)
        print(name + ': yedek yamasi uygulandi')
    except Exception as e:
        print(name + ': yedek yamasi atlandi (' + str(e) + ')')


BACKUP_METHODS = """  static String backupPathFor(File f) {
    final name = f.path.split('/').last;
    return '${f.parent.parent.path}/pdf_backups/$name';
  }

  static Future<void> backupBeforeOverwrite(File f) async {
    try {
      if (!await f.exists()) return;
      if (await f.length() > 100 * 1024 * 1024) return;
      final b = File(backupPathFor(f));
      await b.parent.create(recursive: true);
      await f.copy(b.path);
    } catch (_) {}
  }

  // Dosya ile yedegin yerini degistirir (tekrar basinca geri doner).
  static Future<bool> restoreBackup(File f) async {
    try {
      final b = File(backupPathFor(f));
      if (!await b.exists()) return false;
      final keep = '${b.path}.new';
      await f.copy(keep);
      await b.copy(f.path);
      await File(keep).rename(b.path);
      return true;
    } catch (_) {
      return false;
    }
  }

"""

patch('main.dart', [
    ("  static Future<void> overwriteFile(File file, Uint8List bytes) async {\n    await file.writeAsBytes(bytes, flush: true);\n  }\n",
     BACKUP_METHODS
     + "  static Future<void> overwriteFile(File file, Uint8List bytes) async {\n"
     "    await backupBeforeOverwrite(file);\n"
     "    await file.writeAsBytes(bytes, flush: true);\n  }\n"),
    ("    final file = File('${dir.path}/$clean');\n",
     "    final file = File('${dir.path}/$clean');\n    await backupBeforeOverwrite(file);\n"),
])

patch('pro_viewer.dart', [
    ("        final tmp = File('${_sourceFile!.path}.tmp');\n",
     "        await PdfService.backupBeforeOverwrite(_sourceFile!);\n"
     "        final tmp = File('${_sourceFile!.path}.tmp');\n"),
])

patch('big_viewer.dart', [
    ("import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;\n",
     "import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;\n\nimport 'main.dart' show PdfService;\n"),
    ("      final tmp = File('${widget.file.path}.tmp');\n",
     "      await PdfService.backupBeforeOverwrite(widget.file);\n"
     "      final tmp = File('${widget.file.path}.tmp');\n"),
])

patch('home_page.dart', [
    ("            PopupMenuItem(\n              value: 'delete',\n",
     "            if (File(PdfService.backupPathFor(info.file)).existsSync())\n"
     "              const PopupMenuItem(\n"
     "                value: 'restore',\n"
     "                child: Text('Önceki Sürüme Dön'),\n"
     "              ),\n"
     "            PopupMenuItem(\n              value: 'delete',\n"),
    ("            } else if (action == 'rename') {\n",
     "            } else if (action == 'restore') {\n"
     "              await _restoreInfo(info);\n"
     "            } else if (action == 'rename') {\n"),
    ("  Widget _fileTile(_PdfInfo info) {\n",
     "  Future<void> _restoreInfo(_PdfInfo info) async {\n"
     "    final ok = await showDialog<bool>(\n"
     "      context: context,\n"
     "      builder: (ctx) => AlertDialog(\n"
     "        title: const Text('Önceki sürüme dönülsün mü?'),\n"
     "        content: const Text(\n"
     "          'Dosya, son kaydetmeden önceki haline döner. '\n"
     "          'Şimdiki hali yedek olarak saklanır; tekrar basıp geri dönebilirsiniz.',\n"
     "        ),\n"
     "        actions: [\n"
     "          TextButton(\n"
     "            onPressed: () => Navigator.pop(ctx, false),\n"
     "            child: const Text('Vazgeç'),\n"
     "          ),\n"
     "          FilledButton(\n"
     "            onPressed: () => Navigator.pop(ctx, true),\n"
     "            child: const Text('Dön'),\n"
     "          ),\n"
     "        ],\n"
     "      ),\n"
     "    );\n"
     "    if (ok != true) return;\n"
     "    final done = await PdfService.restoreBackup(info.file);\n"
     "    _showMsg(done ? 'Önceki sürüme dönüldü.' : 'Yedek bulunamadı.');\n"
     "    await _refreshLibrary();\n"
     "  }\n\n"
     "  Widget _fileTile(_PdfInfo info) {\n"),
], must_have='itemBuilder: (_) => [')
