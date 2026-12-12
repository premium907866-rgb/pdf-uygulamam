#!/bin/bash
# Tek seferlik: PDF bilgisi, PDF->resim, notlarda sayfaya git/paylas, yeni damgalar.
python3 - <<'PYEOF'
import os
B = os.environ.get('BV', 'build_proj/lib/big_viewer.dart')
N = os.environ.get('NL', 'build_proj/lib/notes_list.dart')
if not (os.path.exists(B) and os.path.exists(N)):
    print('YOK')
    raise SystemExit
tb = open(B, encoding='utf-8').read()
tn = open(N, encoding='utf-8').read()
if 'PdfToImages' in tb:
    print('ZATEN UYGULANMIS')
    raise SystemExit

bv = [
 ("import 'pdf_tabs.dart';",
  "import 'pdf_tabs.dart';\nimport 'pdf_info.dart';\nimport 'pdf_to_images.dart';"),
 ("0xFF1565C0),\n  ];",
  "0xFF1565C0),\n    ('REDDED\\u0130LD\\u0130', 0xFFC62828),\n    ('\\u00d6DEND\\u0130', 0xFF2E7D32),\n    ('\\u00d6DENMED\\u0130', 0xFFC62828),\n    ('BEKLEMEDE', 0xFFEF6C00),\n    ('KONTROL ED\\u0130LD\\u0130', 0xFF1565C0),\n    ('ASLI G\\u0130B\\u0130D\\u0130R', 0xFF6A1B9A),\n  ];"),
 ("        case 'compress':\n          final out4 =",
  "        case 'pdfinfo':\n          if (!mounted) return;\n          final outInfo = await Navigator.push<Uint8List?>(\n            context,\n            MaterialPageRoute(builder: (_) => PdfInfoScreen(bytes: base, name: widget.title)),\n          );\n          if (outInfo != null) await _applyBytes(outInfo, 'PDF bilgileri g\\u00fcncellendi.');\n        case 'toimg':\n          if (!mounted) return;\n          await PdfToImages.run(context, base, widget.title, pIdx, _total.value);\n        case 'compress':\n          final out4 ="),
 ("        ('compress', Icons.compress_rounded,",
  "        ('pdfinfo', Icons.info_outline_rounded, 'PDF Bilgisi ve Temizleme', () => _menu('pdfinfo')),\n        ('toimg', Icons.image_outlined, 'Sayfalar\\u0131 Resim Yap', () => _menu('toimg')),\n        ('compress', Icons.compress_rounded,"),
 ("('Belge', ['search', 'jump', 'marks', 'notes', 'form', 'editink']),",
  "('Belge', ['search', 'jump', 'marks', 'notes', 'form', 'editink', 'pdfinfo']),"),
 ("('\\u00c7\\u0131kt\\u0131', ['share', 'print', 'saveas', 'word', 'compress']),".replace('\\u00c7','\u00c7').replace('\\u0131','\u0131'),
  "('\\u00c7\\u0131kt\\u0131', ['share', 'print', 'saveas', 'word', 'toimg', 'compress']),".replace('\\u00c7','\u00c7').replace('\\u0131','\u0131')),
 ("await NotesList.showFile(context, widget.file, widget.title);",
  "await NotesList.showFile(context, widget.file, widget.title, onGo: (p) => _controller.goToPage(pageNumber: p));"),
]
nl = [
 ("import 'package:flutter/material.dart';",
  "import 'package:flutter/material.dart';\nimport 'package:share_plus/share_plus.dart';"),
 ("  static Future<void> showFile(BuildContext context, File f, String title) async {\n    final bytes = await f.readAsBytes();\n    if (!context.mounted) return;\n    await show(context, bytes, title);\n  }",
  "  static Future<void> showFile(BuildContext context, File f, String title, {void Function(int)? onGo}) async {\n    final bytes = await f.readAsBytes();\n    if (!context.mounted) return;\n    await show(context, bytes, title, onGo: onGo);\n  }"),
 ("  static Future<void> show(BuildContext context, Uint8List bytes, String title) {\n    return Navigator.push(\n      context,\n      MaterialPageRoute(builder: (_) => _NotesScreen(bytes: bytes, title: title)),\n    );\n  }",
  "  static Future<void> show(BuildContext context, Uint8List bytes, String title, {void Function(int)? onGo}) {\n    return Navigator.push(\n      context,\n      MaterialPageRoute(builder: (_) => _NotesScreen(bytes: bytes, title: title, onGo: onGo)),\n    );\n  }"),
 ("  final String title;\n  const _NotesScreen({required this.bytes, required this.title});",
  "  final String title;\n  final void Function(int)? onGo;\n  const _NotesScreen({required this.bytes, required this.title, this.onGo});"),
 ("            onTap: () async {\n              HapticFeedback.selectionClick();\n              await Clipboard.setData(ClipboardData(text: e.text.isEmpty ? e.kind : e.text));",
  "            onLongPress: widget.onGo == null\n                ? null\n                : () async {\n                    HapticFeedback.selectionClick();\n                    await Clipboard.setData(ClipboardData(text: e.text.isEmpty ? e.kind : e.text));\n                    if (!context.mounted) return;\n                    ScaffoldMessenger.of(context).showSnackBar(\n                      const SnackBar(content: Text('Kopyaland\u0131.')),\n                    );\n                  },\n            onTap: () async {\n              if (widget.onGo != null) {\n                HapticFeedback.selectionClick();\n                Navigator.pop(context);\n                widget.onGo!(e.page);\n                return;\n              }\n              HapticFeedback.selectionClick();\n              await Clipboard.setData(ClipboardData(text: e.text.isEmpty ? e.kind : e.text));"),
 ("        actions: [\n          if (_items.isNotEmpty)\n            IconButton(\n              tooltip: 'Hepsini kopyala',",
  "        actions: [\n          if (_items.isNotEmpty)\n            IconButton(\n              tooltip: 'Payla\u015f',\n              icon: const Icon(Icons.share_rounded),\n              onPressed: () => SharePlus.instance.share(ShareParams(text: _all, subject: widget.title)),\n            ),\n          if (_items.isNotEmpty)\n            IconButton(\n              tooltip: 'Hepsini kopyala',"),
]
def check(t, lst, name):
    bad = [o[:50] for o, _ in lst if t.count(o) != 1]
    if bad:
        print('BULUNAMADI', name, bad)
    return not bad
if check(tb, bv, 'bv') and check(tn, nl, 'nl'):
    for o, n in bv: tb = tb.replace(o, n, 1)
    for o, n in nl: tn = tn.replace(o, n, 1)
    open(B, 'w', encoding='utf-8').write(tb)
    open(N, 'w', encoding='utf-8').write(tn)
    print('pdf bilgisi, resim, notlar, damgalar baglandi')
PYEOF
