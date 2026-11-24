# Araclar ekranindaki 'PDF'den Word'e' aracini yeni duzene sadik donusturucuye baglar.
import sys

p = sys.argv[1]
s = open(p, encoding='utf-8').read()

old = (
    "      final text = await PdfService.extractText(p.bytes);\n"
    "      if (text.trim().isEmpty) throw 'PDF içinde metin bulunamadı.';\n"
    "      return DocxUtils.textToDocx(text);\n"
)
new = (
    "      final out = await PdfToWord.convertBytes(p.bytes);\n"
    "      if (out == null) throw 'PDF içinde metin bulunamadı (taranmış olabilir).';\n"
    "      return out;\n"
)
if s.count(old) != 1:
    print('word blogu bulunamadi, atlandi')
    sys.exit(0)
s = s.replace(old, new)

imp_old = "import 'pro_converters.dart';\n"
if imp_old in s and "pdf_to_word.dart" not in s:
    s = s.replace(imp_old, imp_old + "import 'pdf_to_word.dart';\n", 1)
elif "pdf_to_word.dart" not in s:
    print('import eklenemedi, atlandi')
    sys.exit(0)

open(p, 'w', encoding='utf-8').write(s)
print('PDF->Word yeni donusturucuye baglandi')
