# Ana ekran Sikistir / Birlestir akislarina 'uygulama kutuphanesinden sec' ekler. Tolerant.
import os
import sys

P = os.path.join(sys.argv[1], 'home_page.dart')


def one(s, old, new):
    assert s.count(old) == 1, old[:70]
    return s.replace(old, new)


try:
    s = open(P, encoding='utf-8').read()
    assert 'library_picker.dart' not in s
    s = one(s, "  Future<void> _compressFlow() async {\n", """  Future<void> _compressFlow() async {
    final lf = await LibraryPicker.ask(context);
    if (lf != null) {
      if (lf.isEmpty) return;
      setState(() => _loading = true);
      try {
        final orig = await lf.first.readAsBytes();
        final comp = await ProViewerOps.compress(orig, null);
        final name = 'Sikistirilmis_${lf.first.uri.pathSegments.last}';
        final saved = await PdfService.saveBytesToLibrary(comp, name);
        if (!mounted) return;
        setState(() => _loading = false);
        _showMsg('Boyut: ${(orig.length / 1024).toStringAsFixed(1)} KB -> ${(comp.length / 1024).toStringAsFixed(1)} KB');
        await _openViewer(comp, name, sourceFile: saved);
      } catch (e) {
        _showMsg('Sikistirma hatasi: $e');
      } finally {
        if (mounted && _loading) setState(() => _loading = false);
      }
      return;
    }
""")
    s = one(s, "  Future<void> _mergePdfsFlow() async {\n", """  Future<void> _mergePdfsFlow() async {
    final lf = await LibraryPicker.ask(context, multi: true);
    if (lf != null) {
      if (lf.length < 2) {
        if (lf.isNotEmpty) _showMsg('Birlestirmek icin en az 2 PDF secmelisiniz.');
        return;
      }
      setState(() => _loading = true);
      try {
        final list = <Uint8List>[];
        for (final f in lf) {
          list.add(await f.readAsBytes());
        }
        final merged = await ProViewerOps.merge(list);
        final name = 'Birlestirilmis_${DateTime.now().millisecondsSinceEpoch}.pdf';
        final saved = await PdfService.saveBytesToLibrary(merged, name);
        if (!mounted) return;
        setState(() => _loading = false);
        _showMsg('${lf.length} PDF basariyla birlestirildi.');
        await _openViewer(merged, name, sourceFile: saved);
      } catch (e) {
        _showMsg('Birlestirme hatasi: $e');
      } finally {
        if (mounted && _loading) setState(() => _loading = false);
      }
      return;
    }
""")
    imp = "import 'open_handler.dart';\n"
    s = one(s, imp, imp + "import 'library_picker.dart';\n")
    open(P, 'w', encoding='utf-8').write(s)
    print('ana ekran: kutuphaneden sec eklendi')
except Exception as e:
    print('kutuphaneden sec atlandi:', e)
