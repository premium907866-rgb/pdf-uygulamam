# Pro araclar + sayfa studyosu + resim ekle cilasi. Tolerant, dosya basina hep-ya-hic.
import os
import sys

ROOT = sys.argv[1]


def patch(name, steps):
    p = os.path.join(ROOT, name)
    try:
        s = open(p, encoding='utf-8').read()
        for old, new in steps:
            if s.count(old) != 1:
                print(name, ': bulunamadi ->', old[:50].replace('\n', ' '))
                return
            s = s.replace(old, new)
        open(p, 'w', encoding='utf-8').write(s)
        print(name, ': tamam')
    except Exception as e:
        print(name, 'atlandi:', e)


PRO = [
    ("import 'main.dart' show PdfService;", "import 'app_theme.dart';\nimport 'main.dart' show PdfService;"),
    ('        child: AlertDialog(\n          content: Row(',
     '        child: AlertDialog(\n          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),\n          content: Row('),
    ('              const CircularProgressIndicator(),',
     '              const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3, strokeCap: StrokeCap.round)),'),
    ('      borderRadius: BorderRadius.circular(14),\n      onTap: onTap,',
     '      borderRadius: BorderRadius.circular(20),\n      onTap: () {\n        HapticFeedback.selectionClick();\n        onTap();\n      },'),
    ('            CircleAvatar(radius: 26, backgroundColor: color.withValues(alpha: 0.15), child: Icon(icon, color: color)),',
     '            Container(\n              width: 54,\n              height: 54,\n              decoration: BoxDecoration(\n                borderRadius: BorderRadius.circular(19),\n                gradient: LinearGradient(\n                  begin: Alignment.topLeft,\n                  end: Alignment.bottomRight,\n                  colors: [color.withValues(alpha: 0.24), color.withValues(alpha: 0.10)],\n                ),\n              ),\n              child: Icon(icon, color: color, size: 26),\n            ),'),
    ('      backgroundColor: const Color(0xFF1E1E1E),', '      backgroundColor: AppTheme.bg(context),'),
    ('                color: const Color(0xFF141414),', '                color: AppTheme.card(context),'),
    ('                        style: OutlinedButton.styleFrom(foregroundColor: Colors.white),\n                        onPressed: _addBlankPage,',
     '                        onPressed: _addBlankPage,'),
    ('textAlign: TextAlign.center, style: const TextStyle(color: Colors.white))', 'textAlign: TextAlign.center)'),
    ('icon: _saving ? const CircularProgressIndicator(color: Colors.white) : const Icon(Icons.check),',
     'icon: _saving ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)) : const Icon(Icons.check),'),
    ('      shape: RoundedRectangleBorder(\n        borderRadius: BorderRadius.circular(10),\n        side: BorderSide(',
     '      shape: RoundedRectangleBorder(\n        borderRadius: BorderRadius.circular(18),\n        side: BorderSide('),
    ('borderRadius: const BorderRadius.vertical(bottom: Radius.circular(10))',
     'borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18))'),
]

IMG = [
    ("import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;", "import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;\n\nimport 'app_theme.dart';"),
    ('    final src = await showModalBottomSheet<String>(\n      context: context,\n      builder: (ctx) => SafeArea(',
     '    final src = await showModalBottomSheet<String>(\n      context: context,\n      showDragHandle: true,\n      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),\n      builder: (ctx) => SafeArea('),
    ('style: const TextStyle(color: Colors.white60, fontSize: 12.5),',
     'style: TextStyle(color: AppTheme.sub(context), fontSize: 12.5),'),
]

patch('pro_tools.dart', PRO)
patch('image_place.dart', IMG)
