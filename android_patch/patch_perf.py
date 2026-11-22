# Agir PDF islemlerini arka plan isolate'ina tasir (arayuz donmasin).
# Yama tutmazsa dosya oldugu gibi birakilir.
import sys

p = sys.argv[1]
s = open(p, encoding='utf-8').read()


def rep(old, new):
    global s
    assert s.count(old) == 1, 'Yama yeri bulunamadi: ' + old[:50]
    s = s.replace(old, new)


if 'mergePdfsSync' in s:
    print('perf yamasi zaten var')
    sys.exit(0)

rep("import 'dart:io';\n", "import 'dart:io';\nimport 'dart:isolate';\n")

for old, new in [
    ("static Future<Uint8List> mergePdfs(", "static Future<Uint8List> mergePdfsSync("),
    ("static Future<Uint8List> splitOrExtractPages(", "static Future<Uint8List> splitOrExtractPagesSync("),
    ("static Future<Uint8List> compressPdf(", "static Future<Uint8List> compressPdfSync("),
    ("static Future<Uint8List> protectWithPassword(", "static Future<Uint8List> protectWithPasswordSync("),
    ("static Future<Uint8List> removePassword(", "static Future<Uint8List> removePasswordSync("),
    ("static Future<String> extractText(", "static Future<String> extractTextSync("),
    ("static Future<Uint8List> imagesToPdf(", "static Future<Uint8List> imagesToPdfSync("),
]:
    rep(old, new)

WRAPPERS = """  static Future<Uint8List> mergePdfs(List<Uint8List> pdfBytesList) =>
      Isolate.run(() => mergePdfsSync(pdfBytesList));

  static Future<Uint8List> splitOrExtractPages({
    required Uint8List bytes,
    required int startPage,
    required int endPage,
    String? password,
  }) =>
      Isolate.run(
        () => splitOrExtractPagesSync(
          bytes: bytes,
          startPage: startPage,
          endPage: endPage,
          password: password,
        ),
      );

  static Future<Uint8List> compressPdf(Uint8List bytes, {String? password}) =>
      Isolate.run(() => compressPdfSync(bytes, password: password));

  static Future<Uint8List> protectWithPassword({
    required Uint8List bytes,
    required String newPassword,
    String? currentPassword,
  }) =>
      Isolate.run(
        () => protectWithPasswordSync(
          bytes: bytes,
          newPassword: newPassword,
          currentPassword: currentPassword,
        ),
      );

  static Future<Uint8List> removePassword({
    required Uint8List bytes,
    required String currentPassword,
  }) =>
      Isolate.run(
        () => removePasswordSync(bytes: bytes, currentPassword: currentPassword),
      );

  static Future<String> extractText(Uint8List bytes, {String? password}) =>
      Isolate.run(() => extractTextSync(bytes, password: password));

  static Future<Uint8List> imagesToPdf(List<Uint8List> imagesBytes) =>
      Isolate.run(() => imagesToPdfSync(imagesBytes));

"""

rep(
    "  static Future<void> printPdf(Uint8List bytes, String title) async {\n",
    WRAPPERS + "  static Future<void> printPdf(Uint8List bytes, String title) async {\n",
)

open(p, 'w', encoding='utf-8').write(s)
print('perf yamasi uygulandi')
