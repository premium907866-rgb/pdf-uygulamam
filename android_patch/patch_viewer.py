# pro_viewer.dart icinde eksik olan _compressCurrentPdf metodunu ekler.
import sys

p = sys.argv[1]
s = open(p, encoding='utf-8').read()
if '_compressCurrentPdf() async' in s:
    print('compress metodu zaten var')
    sys.exit(0)

METHOD = """  Future<void> _compressCurrentPdf() async {
    final res = await _runBytesOp((base, pass) async {
      final comp = await PdfService.compressPdf(base, password: pass);
      return (before: base.length, bytes: comp);
    });
    if (res != null) {
      final beforeKb = (res.before / 1024).toStringAsFixed(1);
      final afterKb = (res.bytes.length / 1024).toStringAsFixed(1);
      await _reloadViewerWith(res.bytes, targetPage: _pageNotifier.value);
      _showSnack('Optimize edildi: $beforeKb KB -> $afterKb KB');
    }
  }

"""
ANCHOR = "  Future<void> _jumpToPageDialog() async {\n"
assert s.count(ANCHOR) == 1, 'Yama yeri bulunamadi'
s = s.replace(ANCHOR, METHOD + ANCHOR)
open(p, 'w', encoding='utf-8').write(s)
print('compress metodu eklendi')
