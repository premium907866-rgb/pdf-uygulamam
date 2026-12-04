# Yapiskan not + donusturucu ekranlari cilasi. Tolerant, her dosya kendi icinde hep-ya-hic.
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


STICKY = [
    ('  Color(0xFFBBDEFB), // mavi\n];',
     '  Color(0xFFBBDEFB), // mavi\n  Color(0xFFFFCC80), // turuncu\n  Color(0xFFD1C4E9), // mor\n  Color(0xFFE0E0E0), // gri\n];'),
    ("const _colorNames = ['Sarı', 'Beyaz', 'Bej', 'Pembe', 'Yeşil', 'Mavi'];",
     "const _colorNames = ['Sarı', 'Beyaz', 'Bej', 'Pembe', 'Yeşil', 'Mavi', 'Turuncu', 'Mor', 'Gri'];"),
    ("        builder: (ctx, setS) => AlertDialog(\n          title: Text(n == null ? 'Yeni not' : 'Notu düzenle'),",
     "        builder: (ctx, setS) => AlertDialog(\n          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),\n          title: Text(n == null ? 'Yeni not' : 'Notu düzenle'),"),
    ("                  decoration: const InputDecoration(\n                    hintText: 'Notunu yaz',\n                    border: OutlineInputBorder(),\n                  ),",
     "                  decoration: const InputDecoration(\n                    hintText: 'Notunu yaz',\n                    filled: true,\n                    border: OutlineInputBorder(\n                      borderRadius: BorderRadius.all(Radius.circular(18)),\n                      borderSide: BorderSide.none,\n                    ),\n                  ),"),
    ('                Wrap(\n                  spacing: 10,',
     '                Wrap(\n                  spacing: 10,\n                  runSpacing: 10,'),
    ('                        onTap: () => setS(() => ci = i),\n                        child: Container(\n                          width: 34,\n                          height: 34,\n                          decoration: BoxDecoration(\n                            color: _colors[i],\n                            borderRadius: BorderRadius.circular(4),\n                            border: Border.all(\n                              color: ci == i ? Colors.deepPurple : Colors.grey,\n                              width: ci == i ? 3 : 1,\n                            ),\n                          ),',
     '                        onTap: () {\n                          HapticFeedback.selectionClick();\n                          setS(() => ci = i);\n                        },\n                        child: AnimatedContainer(\n                          duration: const Duration(milliseconds: 220),\n                          curve: Curves.easeOutBack,\n                          width: ci == i ? 42 : 34,\n                          height: ci == i ? 42 : 34,\n                          decoration: BoxDecoration(\n                            color: _colors[i],\n                            shape: BoxShape.circle,\n                            border: Border.all(\n                              color: ci == i ? const Color(0xFF6D4AFF) : Colors.black12,\n                              width: ci == i ? 3 : 1,\n                            ),\n                          ),'),
    ('            boxShadow: const [\n              BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(2, 2)),\n            ],',
     '            boxShadow: [\n              BoxShadow(color: Colors.black.withValues(alpha: 0.22), blurRadius: 12, offset: const Offset(0, 5)),\n            ],'),
    ("import 'package:flutter/services.dart' show rootBundle;",
     "import 'package:flutter/services.dart' show rootBundle, HapticFeedback;"),
]

CONV = [
    ('        child: AlertDialog(\n          content: Row(',
     '        child: AlertDialog(\n          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),\n          content: Row('),
    ('              const CircularProgressIndicator(),',
     '              const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3, strokeCap: StrokeCap.round)),'),
    ('      borderRadius: BorderRadius.circular(14),\n      onTap: onTap,',
     '      borderRadius: BorderRadius.circular(20),\n      onTap: () {\n        HapticFeedback.selectionClick();\n        onTap();\n      },'),
    ('            CircleAvatar(radius: 26, backgroundColor: color.withValues(alpha: 0.15), child: Icon(icon, color: color)),',
     '            Container(\n              width: 54,\n              height: 54,\n              decoration: BoxDecoration(\n                borderRadius: BorderRadius.circular(19),\n                gradient: LinearGradient(\n                  begin: Alignment.topLeft,\n                  end: Alignment.bottomRight,\n                  colors: [color.withValues(alpha: 0.24), color.withValues(alpha: 0.10)],\n                ),\n              ),\n              child: Icon(icon, color: color, size: 26),\n            ),'),
]

patch('sticky_note.dart', STICKY)
patch('pro_converters.dart', CONV)
