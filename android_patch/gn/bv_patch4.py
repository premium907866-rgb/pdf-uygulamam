import sys
s = open(sys.argv[1], encoding='utf-8').read()
a = """      ('Sayfaları düzenle', ['studio', 'addpage', 'tpl', 'crop', 'rotate', 'split', 'delete'], Icons.dashboard_outlined),
      ('Dışa aktar ve paylaş', ['share', 'saveas', 'print'], Icons.ios_share_rounded),
      ('Gelişmiş', ['form', 'exttext', 'pdfinfo'], Icons.tune_rounded),"""
b = """      ('Sayfaları düzenle', ['studio', 'addpage', 'tpl', 'crop', 'rotate', 'split', 'clearpage', 'delete'], Icons.dashboard_outlined),
      ('Dönüştür ve küçült', ['word', 'toimg', 'exttext', 'compress', 'flatten', 'watermark'], Icons.transform_rounded),
      ('Dışa aktar ve paylaş', ['share', 'saveas', 'print'], Icons.ios_share_rounded),
      ('Gelişmiş', ['form', 'pdfinfo'], Icons.tune_rounded),"""
if s.count(a) != 1:
    print('BULUNAMADI')
    sys.exit(0)
open(sys.argv[2], 'w', encoding='utf-8').write(s.replace(a, b))
print('OK')
