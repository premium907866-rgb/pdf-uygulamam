import sys, os
p=os.path.join(sys.argv[1],'open_handler.dart')
s=open(p,encoding='utf-8').read()
if 'SheetViewScreen' in s:
    print('zaten var'); sys.exit(0)
def rep(a,b):
    global s
    if s.count(a)!=1:
        print('isaret yok:',a[:60]); sys.exit(0)
    s=s.replace(a,b)
rep("import 'xlsx_utils.dart';\n","import 'sheet_view.dart';\n")
rep("""      final Uint8List bytes = await File(path).readAsBytes();
      if (!context.mounted) return;
      await openBytes(context, bytes, name);""","""      final Uint8List bytes = await File(path).readAsBytes();
      if (!context.mounted) return;
      if (name.toLowerCase().endsWith('.xlsx')) {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => SheetViewScreen(bytes: bytes, name: name, file: File(path))),
        );
        return;
      }
      await openBytes(context, bytes, name);""")
rep("""    try {
      Uint8List pdfBytes;
      String title = name;""","""    try {
      if (ext == 'xlsx') {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => SheetViewScreen(bytes: bytes, name: name)),
        );
        return;
      }
      Uint8List pdfBytes;
      String title = name;""")
rep("""        } else if (ext == 'xlsx') {
          text = XlsxUtils.xlsxToText(bytes);
""","")
open(p,'w',encoding='utf-8').write(s)
print('ok')
