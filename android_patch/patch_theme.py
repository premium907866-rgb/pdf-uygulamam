# Premium tema: Araclar kutulari cam kart, grup basliklarinda mor serit, ana ekranda cift baslik kalkar. Tolerant.
import os
import sys

L = sys.argv[1]

# ---------- tools_screen.dart ----------
try:
    P = os.path.join(L, 'tools_screen.dart')
    s = open(P, encoding='utf-8').read()
    assert '_glass(' not in s

    def one(old, new):
        global s
        assert s.count(old) == 1, old[:60]
        s = s.replace(old, new)

    one("  Widget _hubTile(RegTool t, String label, bool pro) {\n    return InkWell(",
        "  Widget _glass(Widget inner) {\n"
        "    return Container(\n"
        "      margin: const EdgeInsets.all(3),\n"
        "      decoration: BoxDecoration(\n"
        "        color: Colors.white.withValues(alpha: 0.06),\n"
        "        borderRadius: BorderRadius.circular(18),\n"
        "        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),\n"
        "      ),\n"
        "      child: Material(type: MaterialType.transparency, child: inner),\n"
        "    );\n"
        "  }\n\n"
        "  Widget _hubTile(RegTool t, String label, bool pro) {\n"
        "    return _glass(_hubTileInner(t, label, pro));\n"
        "  }\n\n"
        "  Widget _hubTileInner(RegTool t, String label, bool pro) {\n    return InkWell(")
    one("                CircleAvatar(\n                  radius: 26,\n                  backgroundColor: t.color.withValues(alpha: 0.15),\n                  child: Icon(t.icon, color: t.color),\n                ),\n",
        "                Container(\n"
        "                  width: 52,\n                  height: 52,\n"
        "                  decoration: BoxDecoration(\n"
        "                    color: t.color.withValues(alpha: 0.18),\n"
        "                    borderRadius: BorderRadius.circular(16),\n"
        "                  ),\n"
        "                  child: Icon(t.icon, color: t.color, size: 28),\n"
        "                ),\n")
    one("            Text(title, style: titleStyle),\n",
        "            Row(children: [\n"
        "              Container(\n"
        "                width: 4,\n                height: 20,\n"
        "                margin: const EdgeInsets.only(right: 8),\n"
        "                decoration: BoxDecoration(\n"
        "                  color: const Color(0xFFB388FF),\n"
        "                  borderRadius: BorderRadius.circular(2),\n"
        "                ),\n"
        "              ),\n"
        "              Expanded(child: Text(title, style: titleStyle)),\n"
        "            ]),\n")
    open(P, 'w', encoding='utf-8').write(s)
    print('tema: arac kutulari cam kart oldu')
except Exception as e:
    print('tema araclar atlandi:', e)

# ---------- home_page.dart: ust cubukta cift baslik olmasin ----------
try:
    P = os.path.join(L, 'home_page.dart')
    s = open(P, encoding='utf-8').read()
    a = "title: const Text('PDF Master'),"
    assert s.count(a) == 1
    s = s.replace(a, 'toolbarHeight: 0,')
    open(P, 'w', encoding='utf-8').write(s)
    print('tema: ana ekran cift baslik kaldirildi')
except Exception as e:
    print('tema ana ekran atlandi:', e)
