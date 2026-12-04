# Ayarlar + okuma ekrani onizleme seridi cilasi. Her dosya kendi icinde tolerant (eksik adim varsa dosya degismez).
import os
import sys

L = sys.argv[1]


def patch(name, steps, prefix=''):
    try:
        P = os.path.join(L, name)
        s = open(P, encoding='utf-8').read()
        for old, new in steps:
            if s.count(old) != 1:
                print('cila2: bulunamadi ->', name, old[:50].replace('\n', ' '))
                return
            s = s.replace(old, new)
        open(P, 'w', encoding='utf-8').write(prefix + s)
        print('cila2: tamam ->', name)
    except Exception as e:
        print('cila2 atlandi:', name, e)


patch('settings_page.dart', [
    ('      child: InkWell(\n        borderRadius: BorderRadius.circular(18),\n        onTap: () {\n          AppSettings.themeMode.value = i;\n          AppSettings.save();\n        },\n        child: Container(\n          padding: const EdgeInsets.symmetric(vertical: 16),',
     '      child: GestureDetector(\n        behavior: HitTestBehavior.opaque,\n        onTap: () {\n          HapticFeedback.selectionClick();\n          AppSettings.themeMode.value = i;\n          AppSettings.save();\n        },\n        child: AnimatedContainer(\n          duration: const Duration(milliseconds: 260),\n          curve: Curves.easeOutCubic,\n          padding: const EdgeInsets.symmetric(vertical: 16),'),
    ('              Icon(icon, size: 28, color: on ? accent : AppTheme.sub(context)),\n',
     '              AnimatedScale(\n                scale: on ? 1.18 : 1.0,\n                duration: const Duration(milliseconds: 300),\n                curve: Curves.easeOutBack,\n                child: Icon(icon, size: 28, color: on ? accent : AppTheme.sub(context)),\n              ),\n'),
    ('                    ChoiceChip(\n                      label: Text(_names[i]),\n                      selected: p == i,\n                      onSelected: (_) {\n                        setState(() {\n                          AppSettings.profile = i;\n                          AppSettings.scrollMul = AppSettings.profileMul[i];\n                        });\n                        AppSettings.save();\n                      },\n                    ),\n',
     '                    PillChip(_names[i], p == i, () {\n                      setState(() {\n                        AppSettings.profile = i;\n                        AppSettings.scrollMul = AppSettings.profileMul[i];\n                      });\n                      AppSettings.save();\n                    }),\n'),
], prefix="import 'package:flutter/services.dart' show HapticFeedback;\n")

patch('big_viewer.dart', [
    ('              return GestureDetector(\n                onTap: () => _go(i + 1),\n                child: Container(\n                  margin: const EdgeInsets.symmetric(horizontal: 3),\n                  decoration: BoxDecoration(\n                    border: Border.all(color: Colors.white24),\n                    borderRadius: BorderRadius.circular(4),\n                  ),\n',
     '              return ValueListenableBuilder<int>(\n                valueListenable: _page,\n                builder: (context, cp, _) => GestureDetector(\n                onTap: () => _go(i + 1),\n                child: AnimatedContainer(\n                  duration: const Duration(milliseconds: 220),\n                  curve: Curves.easeOutCubic,\n                  margin: EdgeInsets.symmetric(horizontal: 3, vertical: cp == i + 1 ? 0 : 3),\n                  decoration: BoxDecoration(\n                    border: Border.all(\n                      color: cp == i + 1 ? AppTheme.accent(context) : Colors.white24,\n                      width: cp == i + 1 ? 2.5 : 1,\n                    ),\n                    borderRadius: BorderRadius.circular(8),\n                  ),\n                  clipBehavior: Clip.antiAlias,\n'),
    ('              );\n            },\n          ),\n        );\n      },\n    );\n  }\n\n  Widget _hb(',
     '              ));\n            },\n          ),\n        );\n      },\n    );\n  }\n\n  Widget _hb('),
])
