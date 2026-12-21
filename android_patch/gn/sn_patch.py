import sys
def sub(path, old, new):
    try: s=open(path,encoding='utf-8').read()
    except Exception as e: print('YOK',path); return
    if s.count(old)!=1: print('BULUNAMADI',path,old[:40]); return
    open(path,'w',encoding='utf-8').write(s.replace(old,new)); print('TAMAM',path)
R=sys.argv[1] if len(sys.argv)>1 else 'build_proj/lib'
sub(R+'/big_viewer.dart',"""    if (widget.title.startsWith('Defter ') || widget.title.startsWith('Defter_')) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _tool == _Tool.off) _setTool(_Tool.pen);
      });
    }
""","")
sub(R+'/main.dart',"""      SnackBar(
        duration: const Duration(seconds: 9),
        content: Row(""","""      SnackBar(
        persist: false,
        duration: const Duration(seconds: 4),
        content: Row(""")
sub(R+'/main.dart',"""        action: SnackBarAction(
          label: 'Paylaş',""","""        action: SnackBarAction(
          textColor: const Color(0xFF8FB8FF),
          label: 'Paylaş',""")
sub(R+'/main.dart',"""              child: const Text('Ad Değiştir'),""","""              child: const Text('Ad Değiştir',
                  style: TextStyle(color: Color(0xFF8FB8FF), fontSize: 12.5)),""")
sub(R+'/main.dart',"""                'Kaydedildi: $name',
                maxLines: 1,""","""                'Kaydedildi: $name',
                style: const TextStyle(fontSize: 12.5),
                maxLines: 1,""")
sub(R+'/app_theme.dart',"fontSize: 14, fontWeight: FontWeight.w600),\n        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),\n        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 96),","fontSize: 12.5, fontWeight: FontWeight.w600),\n        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),\n        insetPadding: const EdgeInsets.fromLTRB(40, 0, 40, 88),")
import os,re
n=0
for dp,_,fs in os.walk(R):
    for f in fs:
        if not f.endswith('.dart'): continue
        p=os.path.join(dp,f); s=open(p,encoding='utf-8').read()
        t=re.sub(r'(?<![A-Za-z])SnackBar\((?!\s*persist)','SnackBar(persist: false, ',s)
        if t!=s: open(p,'w',encoding='utf-8').write(t); n+=1
print('persist eklendi dosya:',n)
