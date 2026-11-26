# Tema ince ayar: arac kartlari kompakt/ortali, ana ekrandaki sekmeler (chip) cam gorunum. Tolerant.
import os
import sys

L = sys.argv[1]

try:
    P = os.path.join(L, 'tools_screen.dart')
    s = open(P, encoding='utf-8').read()

    def one(old, new):
        global s
        assert s.count(old) == 1, old[:60]
        s = s.replace(old, new)

    one("      margin: const EdgeInsets.all(3),\n",
        "      margin: const EdgeInsets.all(3),\n      alignment: Alignment.center,\n")
    one("        childAspectRatio: 0.72,\n", "        childAspectRatio: 0.8,\n")
    open(P, 'w', encoding='utf-8').write(s)
    print('tema2: arac kartlari kompakt')
except Exception as e:
    print('tema2 araclar atlandi:', e)

try:
    P = os.path.join(L, 'app_main.dart')
    s = open(P, encoding='utf-8').read()
    assert 'chipTheme' not in s
    a = "      cardTheme: CardThemeData(\n"
    assert s.count(a) == 1
    s = s.replace(a,
        "      chipTheme: ChipThemeData(\n"
        "        backgroundColor: Colors.white.withValues(alpha: 0.06),\n"
        "        selectedColor: const Color(0xFFB388FF).withValues(alpha: 0.30),\n"
        "        side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),\n"
        "        labelStyle: const TextStyle(color: Colors.white),\n"
        "        checkmarkColor: Colors.white,\n"
        "        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),\n"
        "      ),\n" + a)
    open(P, 'w', encoding='utf-8').write(s)
    print('tema2: sekmeler cam oldu')
except Exception as e:
    print('tema2 chip atlandi:', e)
