import os
import sys

L = sys.argv[1]


def edit(name, pairs, tag):
    p = os.path.join(L, name)
    try:
        s = open(p, encoding='utf-8').read()
    except Exception as e:
        print(tag, ': dosya yok', e)
        return
    for a, b in pairs:
        if s.count(a) != 1:
            print(tag, ': isaret yok ->', a[:70].replace('\n', ' '), s.count(a))
            return
    for a, b in pairs:
        s = s.replace(a, b)
    open(p, 'w', encoding='utf-8').write(s)
    print(tag, ': tamam')


def count_in(name, needle):
    try:
        return open(os.path.join(L, name), encoding='utf-8').read().count(needle)
    except Exception:
        return -1


if count_in('pro_viewer.dart', '_onAnnotChanged') != 0:
    print('isaretleme kaydi', ': zaten uygulanmis / dosya yok')
else:
    edit('pro_viewer.dart', [
        ("  void _showSnack(String msg) {\n",
         "  void _onAnnotChanged(Annotation a) {\n"
         "    _hasViewerEdits = true;\n"
         "  }\n"
         "\n"
         "  void _onAnnotRemoved(Annotation a) {\n"
         "    _hasViewerEdits = true;\n"
         "    if (mounted && _selectedAnnotation != null) {\n"
         "      setState(() => _selectedAnnotation = null);\n"
         "    }\n"
         "  }\n"
         "\n"
         "  void _onAnnotSelected(Annotation a) {\n"
         "    if (!mounted) return;\n"
         "    setState(() => _selectedAnnotation = a);\n"
         "  }\n"
         "\n"
         "  void _onAnnotDeselected(Annotation a) {\n"
         "    if (!mounted) return;\n"
         "    setState(() => _selectedAnnotation = null);\n"
         "  }\n"
         "\n"
         "  void _showSnack(String msg) {\n"),
        ("        _activeDisplayFile!,\n        key: _pdfViewerKey,\n",
         "        _activeDisplayFile!,\n        key: _pdfViewerKey,\n"
         "        onAnnotationAdded: _onAnnotChanged,\n"
         "        onAnnotationEdited: _onAnnotChanged,\n"
         "        onAnnotationRemoved: _onAnnotRemoved,\n"
         "        onAnnotationSelected: _onAnnotSelected,\n"
         "        onAnnotationDeselected: _onAnnotDeselected,\n"),
        ("        _pdfBytes!,\n        key: _pdfViewerKey,\n",
         "        _pdfBytes!,\n        key: _pdfViewerKey,\n"
         "        onAnnotationAdded: _onAnnotChanged,\n"
         "        onAnnotationEdited: _onAnnotChanged,\n"
         "        onAnnotationRemoved: _onAnnotRemoved,\n"
         "        onAnnotationSelected: _onAnnotSelected,\n"
         "        onAnnotationDeselected: _onAnnotDeselected,\n"),
    ], 'isaretleme kaydi')

edit('pro_viewer.dart', [
    ("      _deleteTempQuiet(old);\n    } catch (_) {}\n",
     "      _deleteTempQuiet(old);\n"
     "    } catch (_) {\n"
     "      if (!mounted) return;\n"
     "      final old = _tempViewFile;\n"
     "      setState(() {\n"
     "        _tempViewFile = null;\n"
     "        _activeDisplayFile = null;\n"
     "        _pdfBytes = bytes;\n"
     "        _hasViewerEdits = false;\n"
     "        _selectedAnnotation = null;\n"
     "        _viewerRevision++;\n"
     "        if (targetPage != null) _pageNotifier.value = targetPage;\n"
     "      });\n"
     "      _deleteTempQuiet(old);\n"
     "    }\n"),
], 'gecici dosya hatasinda bellege dus')

edit('pro_viewer.dart', [
    ("                  case 'print':\n"
     "                    final latest = await _ensureBytes();\n"
     "                    await PdfService.printPdf(latest, _fileName);\n",
     "                  case 'print':\n"
     "                    try {\n"
     "                      final latest = await _ensureBytes();\n"
     "                      await PdfService.printPdf(latest, _fileName);\n"
     "                    } catch (e) {\n"
     "                      _showSnack('Hata: $e');\n"
     "                    }\n"),
    ("                  case 'share':\n"
     "                    final latest = await _ensureBytes();\n"
     "                    await PdfService.sharePdf(latest, _fileName);\n",
     "                  case 'share':\n"
     "                    try {\n"
     "                      final latest = await _ensureBytes();\n"
     "                      await PdfService.sharePdf(latest, _fileName);\n"
     "                    } catch (e) {\n"
     "                      _showSnack('Hata: $e');\n"
     "                    }\n"),
], 'yazdir/paylas hata yakalama')

if count_in('pro_viewer.dart', '_openPenEditor') == 1:
    edit('pro_viewer.dart', [
        ("                onTap: _openTextFixEditor,\n              ),\n",
         "                onTap: _openTextFixEditor,\n"
         "              ),\n"
         "              _ProToolBtn(\n"
         "                icon: Icons.brush,\n"
         "                label: 'Çiz',\n"
         "                active: false,\n"
         "                onTap: _openPenEditor,\n"
         "              ),\n"),
    ], 'Ciz dugmesi')
else:
    print('Ciz dugmesi', ': atlandi')

edit('ocr_tool.dart', [
    ("        final res = await rec.processImage(InputImage.fromFilePath(f.path));\n",
     "        final RecognizedText res;\n"
     "        try {\n"
     "          res = await rec.processImage(InputImage.fromFilePath(f.path));\n"
     "        } catch (_) {\n"
     "          try {\n"
     "            await f.delete();\n"
     "          } catch (_) {}\n"
     "          rethrow;\n"
     "        }\n"),
], 'OCR gecici dosya temizligi')

edit('camscanner_tool.dart', [
    ("final bytes = await picked.readAsBytes();\n"
     "    final doc = sfpdf.PdfDocument(inputBytes: bytes);\n"
     "    final currentTitle = doc.documentInformation.title;\n"
     "    final currentAuthor = doc.documentInformation.author;\n"
     "    doc.dispose();\n",
     "final bytes = await picked.readAsBytes();\n"
     "    if (!mounted) return;\n"
     "    String? currentTitle;\n"
     "    String? currentAuthor;\n"
     "    try {\n"
     "      final doc = sfpdf.PdfDocument(inputBytes: bytes);\n"
     "      try {\n"
     "        currentTitle = doc.documentInformation.title;\n"
     "        currentAuthor = doc.documentInformation.author;\n"
     "      } finally {\n"
     "        doc.dispose();\n"
     "      }\n"
     "    } catch (e) {\n"
     "      _msg('Hata: $e');\n"
     "      return;\n"
     "    }\n"),
], 'metadata hata yakalama')

SHARE_DIR = (
    "    final tmpBase = await getTemporaryDirectory();\n"
    "    final dir = Directory('${tmpBase.path}/share_out');\n"
    "    try {\n"
    "      if (await dir.exists()) await dir.delete(recursive: true);\n"
    "    } catch (_) {}\n"
    "    await dir.create(recursive: true);\n"
)
edit('convert_extra.dart', [
    ("    final dir = await getTemporaryDirectory();\n", SHARE_DIR),
], 'convert_extra share_out')
edit('camscanner_tool.dart', [
    ("    final dir = await getTemporaryDirectory();\n", SHARE_DIR),
], 'camscanner share_out')

edit('scan_studio.dart', [
    ("      for (final p in _pages) {\n        p.f = f;\n",
     "      for (final p in List<_Pg>.of(_pages)) {\n        p.f = f;\n"),
], 'scan_studio _applyAll kopya liste')
