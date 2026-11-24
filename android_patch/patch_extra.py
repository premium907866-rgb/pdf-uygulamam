# 'Gelismis Donusturuculer' bolumune PDF->PowerPoint, PDF->Excel(.xlsx), PDF->JPG ekler.
import sys

p = sys.argv[1]
s = open(p, encoding='utf-8').read()

if 'convert_extra.dart' in s:
    print('zaten eklenmis')
    sys.exit(0)

anchor = "            _tile(Icons.verified_outlined, 'PDF → PDF/A', Colors.blueGrey.shade700, _pdfToPdfA),\n"
if s.count(anchor) != 1:
    print('PDF/A kutusu bulunamadi, atlandi')
    sys.exit(0)
new = (
    anchor
    + "            _tile(Icons.slideshow, 'PDF → PowerPoint', Colors.orange.shade800, () => ConvertExtra.pdfToPptx(context)),\n"
    + "            _tile(Icons.table_view, 'PDF → Excel (.xlsx)', Colors.green.shade800, () => ConvertExtra.pdfToXlsx(context)),\n"
    + "            _tile(Icons.image_outlined, 'PDF → JPG', Colors.pink.shade400, () => ConvertExtra.pdfToJpg(context)),\n"
)
s = s.replace(anchor, new)

imp = "import 'docx_utils.dart';\n"
if imp not in s:
    print('import noktasi yok, atlandi')
    sys.exit(0)
s = s.replace(imp, imp + "import 'convert_extra.dart';\n", 1)

open(p, 'w', encoding='utf-8').write(s)
print('ek donusturuculer eklendi')
