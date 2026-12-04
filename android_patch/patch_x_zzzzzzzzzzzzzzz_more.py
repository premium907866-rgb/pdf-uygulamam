# OCR + Sayfalari Yonet ekranlari: yeni tasarim. Her dosya tolerant (eksik adim varsa dosya degismez).
import os
import sys

L = sys.argv[1]

OCR_NEW = r'''  Widget _group(BuildContext context, String title, List<String> items, IconData icon, int idx) {
    if (items.isEmpty) return const SizedBox.shrink();
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 320 + idx * 80),
      curve: Curves.easeOutCubic,
      builder: (c, v, ch) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, 18 * (1 - v)), child: ch),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.card(context),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppTheme.line(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 19, color: AppTheme.accent(context)),
                  const SizedBox(width: 8),
                  Text('$title (${items.length})',
                      style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.text(context))),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in items)
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        Clipboard.setData(ClipboardData(text: t));
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Kopyalandı')));
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppTheme.accentSoft(context),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(t,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppTheme.accent(context),
                            )),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stat(BuildContext context, String v, String label, IconData icon) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: AppTheme.accent(context)),
          const SizedBox(height: 6),
          Text(v,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: AppTheme.text(context),
              )),
          Text(label, style: TextStyle(fontSize: 12, color: AppTheme.sub(context))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final Widget body;
    if (_err != null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, size: 54, color: AppTheme.sub(context)),
              const SizedBox(height: 10),
              Text('OCR hatası: $_err', textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    } else if (!_done) {
      body = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: _prog),
              duration: const Duration(milliseconds: 450),
              curve: Curves.easeOutCubic,
              builder: (c, v, _) => SizedBox(
                width: 150,
                height: 150,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: _prog == 0 ? null : v,
                        strokeWidth: 9,
                        strokeCap: StrokeCap.round,
                        color: accent,
                        backgroundColor: AppTheme.accentSoft(context),
                      ),
                    ),
                    Text(
                      _prog == 0 ? '' : '${(v * 100).round()}%',
                      style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: accent),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 26),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: Text(
                _status,
                key: ValueKey(_status),
                style: TextStyle(fontWeight: FontWeight.w600, color: AppTheme.text2(context)),
              ),
            ),
            const SizedBox(height: 6),
            Text('Cihazda okunuyor, internet gerekmez.',
                style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context))),
          ],
        ),
      );
    } else {
      final lines = _pages.fold<int>(0, (a, p) => a + p.lines.length);
      final words = _text.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).length;
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              color: AppTheme.card(context),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppTheme.line(context)),
            ),
            child: Row(
              children: [
                _stat(context, '${_pages.length}', 'sayfa', Icons.description_rounded),
                _stat(context, '$lines', 'satır', Icons.format_align_left_rounded),
                _stat(context, '$words', 'kelime', Icons.text_fields_rounded),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            onPressed: _saving
                ? null
                : () {
                    HapticFeedback.mediumImpact();
                    _savePdf();
                  },
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.manage_search_rounded),
            label: Text(_saving ? 'Hazırlanıyor' : 'Aranabilir PDF kaydet'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            onPressed: () {
              HapticFeedback.selectionClick();
              Clipboard.setData(ClipboardData(text: _text));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Metin kopyalandı')));
            },
            icon: const Icon(Icons.copy_rounded),
            label: const Text('Tüm metni kopyala'),
          ),
          _group(context, 'Telefon', _found(RegExp(r'(\+?\d[\d\s().-]{8,}\d)')), Icons.phone_rounded, 0),
          _group(context, 'E-posta', _found(RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+')), Icons.mail_rounded, 1),
          _group(context, 'Bağlantı', _found(RegExp(r'(https?://|www\.)[^\s]+')), Icons.link_rounded, 2),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.card(context),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppTheme.line(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Okunan metin',
                    style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.text(context))),
                const SizedBox(height: 10),
                _text.isEmpty
                    ? Text('Metin bulunamadı.', style: TextStyle(color: AppTheme.sub(context)))
                    : SelectableText(_text, style: TextStyle(height: 1.4, color: AppTheme.text2(context))),
              ],
            ),
          ),
        ],
      );
    }
    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Metin Tanıma (OCR)', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        child: KeyedSubtree(key: ValueKey('$_done-${_err != null}'), child: body),
      ),
    );
  }
}
'''

PM_NEW = r'''  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Sayfaları Yönet', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
              shape: const StadiumBorder(),
            ),
            onPressed: _saving || _loading
                ? null
                : () {
                    HapticFeedback.mediumImpact();
                    _save();
                  },
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.check_rounded),
            label: Text(_saving ? 'Kaydediliyor' : 'Kaydet (${_pages.length} sayfa)'),
          ),
        ),
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: accent))
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Sıralamak için basılı tutup sürükle.',
                      style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context)),
                    ),
                  ),
                ),
                Expanded(
                  child: ReorderableListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    buildDefaultDragHandles: false,
                    itemCount: _pages.length,
                    onReorder: (o, n) {
                      if (n > o) n -= 1;
                      HapticFeedback.selectionClick();
                      setState(() => _pages.insert(n, _pages.removeAt(o)));
                    },
                    itemBuilder: (context, i) {
                      final e = _pages[i];
                      return ReorderableDelayedDragStartListener(
                        key: ObjectKey(e),
                        index: i,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTheme.card(context),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: AppTheme.line(context)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 60,
                                height: 78,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: AppTheme.line(context)),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: AnimatedRotation(
                                  turns: e.spin / 4.0,
                                  duration: const Duration(milliseconds: 320),
                                  curve: Curves.easeOutBack,
                                  child: Image.memory(e.thumb, fit: BoxFit.contain),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Sayfa ${e.src + 1}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: AppTheme.text(context),
                                        )),
                                    Text('Sıra ${i + 1}',
                                        style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context))),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Döndür',
                                icon: Icon(Icons.rotate_right_rounded, color: accent),
                                onPressed: () {
                                  HapticFeedback.selectionClick();
                                  setState(() {
                                    e.turns = (e.turns + 1) % 4;
                                    e.spin++;
                                  });
                                },
                              ),
                              IconButton(
                                tooltip: 'Sil',
                                icon: Icon(Icons.delete_outline_rounded,
                                    color: _pages.length > 1 ? Colors.red : AppTheme.sub(context)),
                                onPressed: _pages.length > 1
                                    ? () {
                                        HapticFeedback.mediumImpact();
                                        setState(() => _pages.removeAt(i));
                                      }
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}
'''

# ---- OCR ----
try:
    P = os.path.join(L, 'ocr_tool.dart')
    s = open(P, encoding='utf-8').read()
    mark = "  @override\n  Widget build(BuildContext context) {\n    return Scaffold(\n      appBar: AppBar(title: const Text('OCR')),"
    imp = "import 'main.dart' show PdfService;"
    if s.count(mark) == 1 and s.count(imp) == 1 and 'class _OcrScreenState' in s:
        i = s.find(mark)
        s = s[:i] + OCR_NEW
        s = s.replace(imp, imp + "\nimport 'app_theme.dart';")
        open(P, 'w', encoding='utf-8').write(s)
        print('ocr: tamam')
    else:
        print('ocr: bulunamadi, dosya degismedi')
except Exception as e:
    print('ocr atlandi:', e)

# ---- Sayfalari Yonet ----
try:
    P = os.path.join(L, 'tools_screen.dart')
    s = open(P, encoding='utf-8').read()
    mark = "  @override\n  Widget build(BuildContext context) {\n    return Scaffold(\n      appBar: AppBar(\n        title: const Text('Sayfaları Yönet'),"
    endm = '\n}\n\n// ==================== DOSYALARIM (KLASÖRLER)'
    ent = '  int turns = 0;\n  _PageEntry(this.src, this.thumb);'
    if s.count(mark) == 1 and s.count(endm) == 1 and s.count(ent) == 1 and s.find(mark) < s.find(endm):
        i = s.find(mark)
        j = s.find(endm)
        s = s[:i] + PM_NEW.rstrip('\n') + s[j + 2:]
        s = s.replace(ent, '  int turns = 0;\n  int spin = 0;\n  _PageEntry(this.src, this.thumb);')
        s = "import 'package:flutter/services.dart' show HapticFeedback;\nimport 'app_theme.dart';\n" + s
        open(P, 'w', encoding='utf-8').write(s)
        print('sayfalar: tamam')
    else:
        print('sayfalar: bulunamadi, dosya degismedi')
except Exception as e:
    print('sayfalar atlandi:', e)
