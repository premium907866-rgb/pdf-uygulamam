# Tema genisletme: eski araç ekranlari (OCR, birlestir, sikistir, bol, kilitle...) yeni tasarima uyar. Tolerant.
import os
import sys

L = sys.argv[1]

# ---- 1) Tema ----
try:
    P = os.path.join(L, 'app_theme.dart')
    s = open(P, encoding='utf-8').read()
    a = '      progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary),\n'
    if s.count(a) == 1 and 'switchTheme' not in s:
        extra = (
            '      dividerTheme: DividerThemeData(color: linec, space: 1, thickness: 1),\n'
            '      listTileTheme: ListTileThemeData(\n'
            '        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),\n'
            '        iconColor: scheme.primary,\n'
            '      ),\n'
            '      switchTheme: SwitchThemeData(\n'
            '        thumbColor: WidgetStateProperty.resolveWith((st) =>\n'
            '            st.contains(WidgetState.selected)\n'
            '                ? scheme.onPrimary\n'
            '                : (dark ? const Color(0xFFA09CC4) : Colors.white)),\n'
            '        trackColor: WidgetStateProperty.resolveWith((st) =>\n'
            '            st.contains(WidgetState.selected) ? scheme.primary : linec),\n'
            '        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),\n'
            '      ),\n'
            '      checkboxTheme: CheckboxThemeData(\n'
            '        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),\n'
            '      ),\n'
            '      outlinedButtonTheme: OutlinedButtonThemeData(\n'
            '        style: OutlinedButton.styleFrom(\n'
            '          shape: const StadiumBorder(),\n'
            '          side: BorderSide(color: linec),\n'
            '          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),\n'
            '        ),\n'
            '      ),\n'
            '      textButtonTheme: TextButtonThemeData(\n'
            '        style: TextButton.styleFrom(shape: const StadiumBorder()),\n'
            '      ),\n'
        )
        s = s.replace(a, a + extra)
        open(P, 'w', encoding='utf-8').write(s)
        print('tema2: tamam')
    else:
        print('tema2: bulunamadi')
except Exception as e:
    print('tema2 atlandi:', e)

# ---- 2) Dosyalar: PDF ice aktar ----
try:
    P = os.path.join(L, 'files_screen.dart')
    s = open(P, encoding='utf-8').read()
    oks = []

    def rep(old, new, label):
        global s
        if s.count(old) != 1:
            print('dosyalar: bulunamadi ->', label)
            oks.append(False)
            return
        s = s.replace(old, new)
        oks.append(True)

    rep("import 'package:flutter/material.dart';", "import 'package:file_picker/file_picker.dart';\nimport 'package:flutter/material.dart';", 'import')
    fn = '''  Future<void> _import() async {
    try {
      final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      await PdfService.saveBytesToLibrary(bytes, picked.name);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${picked.name} kütüphaneye eklendi.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Eklenemedi: $e')));
    }
  }

'''
    rep('  Widget _row(_Doc d, bool isRecent) {', fn + '  Widget _row(_Doc d, bool isRecent) {', 'govde')
    rep("              Text('${_docs.length} belge', style: TextStyle(color: AppTheme.sub(context), fontWeight: FontWeight.w600)),\n",
        "              Text('${_docs.length} belge', style: TextStyle(color: AppTheme.sub(context), fontWeight: FontWeight.w600)),\n"
        "              const SizedBox(width: 6),\n"
        "              IconButton.filledTonal(\n"
        "                tooltip: 'PDF içe aktar',\n"
        "                onPressed: _import,\n"
        "                icon: const Icon(Icons.add_rounded),\n"
        "              ),\n", 'ust')
    rep("                Text('Ana sayfadan dosya aç ya da yeni not oluştur.', style: TextStyle(color: AppTheme.sub(context))),\n",
        "                Text('Ana sayfadan dosya aç ya da yeni not oluştur.', style: TextStyle(color: AppTheme.sub(context))),\n"
        "                const SizedBox(height: 16),\n"
        "                FilledButton.icon(\n"
        "                  onPressed: _import,\n"
        "                  icon: const Icon(Icons.file_upload_outlined),\n"
        "                  label: const Text('PDF içe aktar'),\n"
        "                ),\n", 'bos')
    if all(oks) and len(oks) == 4:
        open(P, 'w', encoding='utf-8').write(s)
        print('dosyalar: tamam')
    else:
        print('dosyalar: eksik adim, dosya degismedi')
except Exception as e:
    print('dosyalar atlandi:', e)
