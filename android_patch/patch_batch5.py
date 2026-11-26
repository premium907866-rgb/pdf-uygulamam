# 1) Sag ustteki ayarlar simgesini kaldir. 2) Excel/CSV donusturucu kutularini gizle.
# 3) Cop kutusuna tasima: rename olmazsa kopyala+sil, son kullanilanlar listesinden de dus. Tolerant.
import os
import re
import sys

L = sys.argv[1]

# ---------- 1) ayarlar simgesi ----------
try:
    P = os.path.join(L, 'app_main.dart')
    s = open(P, encoding='utf-8').read()
    n = re.subn(r"          IconButton\(\n            tooltip: 'Ayarlar',.*?\n          \),\n", "", s, flags=re.S)
    assert n[1] == 1
    open(P, 'w', encoding='utf-8').write(n[0])
    print('ayarlar simgesi kaldirildi')
except Exception as e:
    print('ayarlar simgesi atlandi:', e)

# ---------- 2) Excel/CSV kutulari ----------
try:
    P = os.path.join(L, 'tools_screen.dart')
    s = open(P, encoding='utf-8').read()
    lines = s.split('\n')
    out = [ln for ln in lines if "('PDFExcelCSV'" not in ln and "('ExcelCSVPDF'" not in ln]
    assert len(out) < len(lines)
    s = '\n'.join(out)
    a = "      if (!used.contains(e.key)) rest.add((e.key, e.value.label, false));"
    assert s.count(a) == 1
    s = s.replace(
        a,
        "      const hidden = {'PDFExcelCSV', 'ExcelCSVPDF'};\n"
        "      if (!used.contains(e.key) && !hidden.contains(e.key)) rest.add((e.key, e.value.label, false));")
    open(P, 'w', encoding='utf-8').write(s)
    print('Excel/CSV kutulari gizlendi')
except Exception as e:
    print('Excel/CSV gizleme atlandi:', e)

# ---------- 3) cop kutusu ----------
try:
    P = os.path.join(L, 'tools_screen.dart')
    s = open(P, encoding='utf-8').read()
    a = "    await file.rename('${trash.path}/$name');\n"
    assert s.count(a) == 1
    s = s.replace(
        a,
        "    final target = '${trash.path}/$name';\n"
        "    try {\n"
        "      await file.rename(target);\n"
        "    } catch (_) {\n"
        "      await file.copy(target);\n"
        "      await file.delete();\n"
        "    }\n"
        "    try {\n"
        "      await RecentStore.removePath(file.path);\n"
        "    } catch (_) {}\n")
    s = "import 'recent_store.dart';\n" + s
    open(P, 'w', encoding='utf-8').write(s)
    print('cop kutusu saglamlastirildi')
except Exception as e:
    print('cop kutusu atlandi:', e)
