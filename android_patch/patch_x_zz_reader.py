# Okuma ekrani: alt arac cubugu yuzen ve yumusak, secili dugme yuvarlak vurgulu. Her adim bagimsiz ve tolerant.
import os
import re
import sys

P = os.path.join(sys.argv[1], 'pro_viewer.dart')

try:
    s = open(P, encoding='utf-8').read()
except Exception as e:
    print('okuma stili atlandi:', e)
    sys.exit(0)

changed = False

# 1) Arac cubugu kutusu: yuzen kart
bar = re.compile(
    r"height: (\d+),\s*decoration: BoxDecoration\(\s*color: Theme\.of\(context\)\.colorScheme\.surfaceContainerHighest,\s*border: Border\(top: BorderSide\(color: Colors\.grey\.shade300\)\),\s*\),",
    re.S,
)
m = bar.search(s)
if m:
    new = (
        "height: 64,\n"
        "          margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),\n"
        "          decoration: BoxDecoration(\n"
        "            color: AppTheme.card(context),\n"
        "            borderRadius: BorderRadius.circular(24),\n"
        "            border: Border.all(color: AppTheme.line(context)),\n"
        "            boxShadow: AppTheme.isDark(context) ? null : const [AppTheme.shadow],\n"
        "          ),"
    )
    s = s[:m.start()] + new + s[m.end():]
    changed = True
    print('okuma: arac cubugu yuzen kart')
else:
    print('okuma: arac cubugu bulunamadi')

# 2) Arac dugmesi: secili olan yuvarlak vurgulu
btn = re.compile(
    r"final color = active\s*\?\s*Theme\.of\(context\)\.colorScheme\.primary\s*:\s*Theme\.of\(context\)\.colorScheme\.onSurface;\s*return InkWell\(.*?\n  \}\n\}",
    re.S,
)
m = btn.search(s)
if m:
    new = (
        "final color = active ? AppTheme.accent(context) : AppTheme.text2(context);\n"
        "    return Padding(\n"
        "      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),\n"
        "      child: InkWell(\n"
        "        onTap: onTap,\n"
        "        borderRadius: BorderRadius.circular(16),\n"
        "        child: Container(\n"
        "          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),\n"
        "          decoration: BoxDecoration(\n"
        "            borderRadius: BorderRadius.circular(16),\n"
        "            color: active ? AppTheme.accentSoft(context) : Colors.transparent,\n"
        "          ),\n"
        "          child: Column(\n"
        "            mainAxisAlignment: MainAxisAlignment.center,\n"
        "            children: [\n"
        "              Icon(icon, color: color, size: 22),\n"
        "              const SizedBox(height: 2),\n"
        "              Text(\n"
        "                label,\n"
        "                style: TextStyle(\n"
        "                  fontSize: 10.5,\n"
        "                  color: color,\n"
        "                  fontWeight: active ? FontWeight.w800 : FontWeight.w600,\n"
        "                ),\n"
        "              ),\n"
        "            ],\n"
        "          ),\n"
        "        ),\n"
        "      ),\n"
        "    );\n"
        "  }\n}"
    )
    s = s[:m.start()] + new + s[m.end():]
    changed = True
    print('okuma: arac dugmeleri yenilendi')
else:
    print('okuma: arac dugmesi bulunamadi')

if changed:
    if "import 'app_theme.dart';" not in s:
        s = "import 'app_theme.dart';\n" + s
    open(P, 'w', encoding='utf-8').write(s)
