# Derleme sirasinda build_proj/lib/tools_screen.dart icindeki Araclar ekraninin
# bolum duzenini degistirir: once PDF araclari, sonra donusturme, en sonda diger.
import sys

p = sys.argv[1]
s = open(p, encoding='utf-8').read()

IMP = "import 'pro_tools.dart';\n"
assert s.count(IMP) == 1, 'pro_tools importu bulunamadi'
s = s.replace(IMP, IMP + "import 'pro_converters.dart';\n")

START = "              _section('Dönüştür', [\n"
END = "            ],\n          ),\n          if (_loading)"
assert s.count(START) == 1, 'Baslangic yeri bulunamadi'
assert s.count(END) == 1, 'Bitis yeri bulunamadi'
i = s.index(START)
j = s.index(END)
assert i < j

NEW = r"""              _section('PDF Düzenle', [
                _ToolItem(
                  Icons.edit_note,
                  'Yazı düzelt',
                  Colors.cyan,
                  () => _openForEdit(
                    'Alt araç çubuğundan "Yazi Duzelt"i seçin, mavi kutuya dokunup yazıyı değiştirin.',
                  ),
                ),
                _ToolItem(
                  Icons.edit,
                  'Kalem',
                  Colors.pink,
                  () => _openForEdit('Alt araç çubuğundan "Kalem"i seçin ve sayfaya yazın.'),
                ),
                _ToolItem(
                  Icons.text_fields,
                  'Metin ekle',
                  Colors.blueAccent,
                  () => _openForEdit('Araç çubuğundan "Metin Ekle"yi seçin.'),
                ),
                _ToolItem(
                  Icons.sticky_note_2_outlined,
                  'Not ekle',
                  Colors.deepOrangeAccent,
                  () => _openForEdit('Araç çubuğundan "Not Ekle"yi seçin.'),
                ),
                _ToolItem(
                  Icons.draw_outlined,
                  'İmzalamak',
                  Colors.deepPurple,
                  () => _openForEdit('Araç çubuğundan "İmza"yı seçin.'),
                ),
                _ToolItem(Icons.pages_outlined, 'Sayfaları yönet',
                    Colors.deepPurple, _managePages),
              ]),
              _section('PDF Yönet', [
                _ToolItem(Icons.call_merge, 'PDF Birleştir',
                    Colors.amber.shade800, _mergePdfs),
                _ToolItem(Icons.call_split, 'PDF Böl', Colors.green, _splitPdf),
                _ToolItem(Icons.compress, 'Sıkıştır', Colors.orange,
                    _compressPdf),
                _ToolItem(Icons.lock_outline, 'PDF Kilitle', Colors.redAccent,
                    _lockPdf),
                _ToolItem(Icons.lock_open_outlined, 'PDF Kilidini Aç',
                    Colors.indigo, _unlockPdf),
                _ToolItem(Icons.print_outlined, 'Yazdır', Colors.deepOrange,
                    _printPdf),
              ]),
              _section('PDF\'den Dönüştür', [
                _ToolItem(Icons.article_outlined, 'PDF\'den Word\'e',
                    Colors.red, _pdfToWord),
                _ToolItem(Icons.photo_library_outlined, 'PDF\'yi resme dönüştür',
                    Colors.deepOrange, _pdfToImages),
                _ToolItem(Icons.view_day_outlined,
                    'PDF\'yi uzun resme dönüştür', Colors.indigo,
                    _pdfToLongImage),
              ]),
              _section('PDF\'ye Dönüştür', [
                _ToolItem(Icons.image_outlined, 'Resimden PDF\'ye',
                    Colors.blue, _imagesToPdf),
                _ToolItem(Icons.document_scanner_outlined, 'PDF\'ye tara',
                    Colors.green, _scanToPdf),
                _ToolItem(Icons.description_outlined, 'Word\'ten PDF\'e',
                    Colors.lightBlue, _wordToPdf),
                _ToolItem(Icons.text_snippet_outlined, 'Metinden PDF\'ye',
                    Colors.amber.shade800, _textToPdf),
              ]),
              const ProConvertersSection(),
              _section('Diğer', [
                _ToolItem(Icons.file_download_outlined, 'Dosyaları içe aktarın',
                    Colors.blue, _importFiles),
                _ToolItem(Icons.create_new_folder_outlined, 'Klasör oluştur',
                    Colors.indigoAccent, _createFolder),
                _ToolItem(Icons.delete_outline, 'Geri dönüşüm kutusu',
                    Colors.teal, _openTrash),
              ]),
"""

s = s[:i] + NEW + s[j:]
open(p, 'w', encoding='utf-8').write(s)
