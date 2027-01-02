import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'main.dart' show PdfService;
import 'resume_store.dart';

class ViewerExtras {
  // PDF'in kendi icindekiler listesi (varsa) + kullanicinin yer imleri.
  static Future<List<(String, int, int)>> _outline(dynamic controller) async {
    final out = <(String, int, int)>[];
    try {
      final dynamic doc = controller.document;
      final dynamic nodes = await doc.loadOutline();
      void walk(dynamic list, int depth) {
        for (final dynamic n in list) {
          var pg = 0;
          try {
            pg = n.dest.pageNumber as int;
          } catch (_) {}
          out.add(('${n.title}', pg, depth));
          walk(n.children, depth + 1);
        }
      }

      walk(nodes, 0);
    } catch (_) {}
    return out;
  }

  static List<Widget> _tocRows(
    List<(String, int, int)> outline,
    Set<int> collapsed,
    BuildContext ctx,
    void Function(int) go,
    VoidCallback refresh,
  ) {
    final rows = <Widget>[];
    var hideBelow = -1;
    for (var i = 0; i < outline.length; i++) {
      final o = outline[i];
      if (hideBelow >= 0) {
        if (o.$3 > hideBelow) continue;
        hideBelow = -1;
      }
      final hasKids = i + 1 < outline.length && outline[i + 1].$3 > o.$3;
      final closed = collapsed.contains(i);
      if (hasKids && closed) hideBelow = o.$3;
      rows.add(
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.only(left: 4.0 + o.$3 * 18, right: 16),
          leading: hasKids
              ? IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(closed ? Icons.chevron_right_rounded : Icons.expand_more_rounded),
                  onPressed: () {
                    if (closed) {
                      collapsed.remove(i);
                    } else {
                      collapsed.add(i);
                    }
                    refresh();
                  },
                )
              : const SizedBox(width: 40),
          title: Text(o.$1),
          trailing: o.$2 > 0 ? Text('${o.$2}') : null,
          onTap: o.$2 > 0
              ? () {
                  Navigator.pop(ctx);
                  go(o.$2);
                }
              : null,
        ),
      );
    }
    return rows;
  }

  static Future<void> marks(
    BuildContext context,
    String path,
    int page,
    dynamic controller,
    void Function(int) go,
  ) async {
    final outline = await _outline(controller);
    var marks = await ResumeStore.marks(path);
    var names = await ResumeStore.markNames(path);
    final collapsed = <int>{};
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.7,
              child: DefaultTabController(
                length: 2,
                child: Column(
                  children: [
                    const TabBar(
                      tabs: [Tab(text: 'İçindekiler'), Tab(text: 'Yer İmlerim')],
                    ),
                    Expanded(
                      child: TabBarView(
                        children: [
                          outline.isEmpty
                              ? const Center(
                                  child: Text('Bu PDF\'te içindekiler listesi yok.'),
                                )
                              : ListView(
                                  children: _tocRows(outline, collapsed, ctx, go, () => setS(() {})),
                                ),
                          Column(
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(8),
                                child: FilledButton.icon(
                                  onPressed: () async {
                                    final n = await _askMarkName(ctx, names[page] ?? '');
                                    if (n == null) return;
                                    await ResumeStore.addMark(path, page);
                                    await ResumeStore.setMarkName(path, page, n);
                                    marks = await ResumeStore.marks(path);
                                    names = await ResumeStore.markNames(path);
                                    setS(() {});
                                  },
                                  icon: const Icon(Icons.bookmark_add_outlined),
                                  label: Text('Sayfa $page\'i yer imi yap'),
                                ),
                              ),
                              Expanded(
                                child: marks.isEmpty
                                    ? const Center(child: Text('Henüz yer imi yok.'))
                                    : ListView(
                                        children: [
                                          for (final p in marks)
                                            ListTile(
                                              leading: const Icon(Icons.bookmark),
                                              title: Text(names[p] ?? 'Sayfa $p'),
                                              subtitle: names[p] == null ? null : Text('Sayfa $p'),
                                              onTap: () {
                                                Navigator.pop(ctx);
                                                go(p);
                                              },
                                              trailing: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  IconButton(
                                                    tooltip: 'Adlandır',
                                                    icon: const Icon(Icons.edit_outlined),
                                                    onPressed: () async {
                                                      final n = await _askMarkName(ctx, names[p] ?? '');
                                                      if (n == null) return;
                                                      await ResumeStore.setMarkName(path, p, n);
                                                      names = await ResumeStore.markNames(path);
                                                      setS(() {});
                                                    },
                                                  ),
                                                  IconButton(
                                                icon: const Icon(Icons.delete_outline),
                                                onPressed: () async {
                                                  await ResumeStore.removeMark(path, p);
                                                  marks = await ResumeStore.marks(path);
                                                  setS(() {});
                                                },
                                              ),
                                                ],
                                              ),
                                            ),
                                        ],
                                      ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // Yer imine ad verir; vazgecilirse null, bos birakilirsa yalniz sayfa numarasi gorunur.
  static Future<String?> _askMarkName(BuildContext context, String cur) {
    final c = TextEditingController(text: cur);
    return showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Yer imi adı'),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLength: 60,
          decoration: const InputDecoration(hintText: 'İstersen boş bırak'),
          onSubmitted: (v) => Navigator.pop(d, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Kaydet')),
        ],
      ),
    );
  }

  // Acik dosyadaki form alanlarini doldurur; sonuc baytlari doner (iptalde null).
  static Future<Uint8List?> fillForm(BuildContext context, File file) async {
    final bytes = await file.readAsBytes();
    if (!context.mounted) return null;
    return Navigator.push<Uint8List>(
      context,
      MaterialPageRoute(builder: (_) => FormFillScreen(bytes: bytes)),
    );
  }

  // Arac ekranindan: PDF sec, formu doldur, kutuphaneye kaydet.
  static Future<void> fillFormPick(BuildContext context) async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (!context.mounted) return;
    final out = await Navigator.push<Uint8List>(
      context,
      MaterialPageRoute(builder: (_) => FormFillScreen(bytes: bytes)),
    );
    if (out == null) return;
    await PdfService.saveBytesToLibrary(out, 'Dolu_${picked.name}');
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Doldurulan form kütüphaneye kaydedildi.')),
    );
  }
}

class _Fld {
  final int index;
  final String name;
  final String kind; // text, check, choice
  String text = '';
  bool checked = false;
  int sel = -1;
  List<String> options = [];
  _Fld(this.index, this.name, this.kind);
}

// Form okuma ve kaydetme arka planda yapilir: buyuk dosyada ekran donmaz.
Future<List<_Fld>> _readFields(Uint8List bytes) => Isolate.run(() {
      final out = <_Fld>[];
      final doc = sf.PdfDocument(inputBytes: bytes);
      try {
        final form = doc.form;
        for (var i = 0; i < form.fields.count; i++) {
          final dynamic f = form.fields[i];
          String name = '';
          try {
            name = '${f.name}';
          } catch (_) {}
          if (name.isEmpty) name = 'Alan ${i + 1}';
          if (f is sf.PdfTextBoxField) {
            final e = _Fld(i, name, 'text');
            try {
              e.text = '${f.text}';
            } catch (_) {}
            out.add(e);
          } else if (f is sf.PdfCheckBoxField) {
            final e = _Fld(i, name, 'check');
            try {
              final dynamic dc = f; e.checked = dc.isChecked == true;
            } catch (_) {}
            out.add(e);
          } else if (f is sf.PdfRadioButtonListField ||
              f is sf.PdfComboBoxField) {
            final e = _Fld(i, name, 'choice');
            try {
              final dynamic items = f.items;
              for (var k = 0; k < (items.count as int); k++) {
                final dynamic it = items[k];
                var label = '';
                try {
                  label = '${it.text}';
                } catch (_) {}
                if (label.isEmpty) {
                  try {
                    label = '${it.value}';
                  } catch (_) {}
                }
                e.options.add(label.isEmpty ? 'Seçenek ${k + 1}' : label);
              }
              e.sel = f.selectedIndex as int;
            } catch (_) {}
            if (e.options.isNotEmpty) out.add(e);
          }
        }
      } finally {
        doc.dispose();
      }
      return out;
    });

Future<Uint8List> _fillFields(Uint8List bytes, Uint8List? fontBytes, List<_Fld> fields, bool flatten) => Isolate.run(() async {
      final doc = sf.PdfDocument(inputBytes: bytes);
      try {
        for (final e in fields) {
          final dynamic f = doc.form.fields[e.index];
          try {
            if (e.kind == 'text') {
              if (fontBytes != null && fontBytes.isNotEmpty) {
                try {
                  f.font = sf.PdfTrueTypeFont(fontBytes, 11);
                } catch (_) {}
              }
              f.text = e.text;
            } else if (e.kind == 'check') {
              f.isChecked = e.checked;
            } else if (e.sel >= 0) {
              f.selectedIndex = e.sel;
            }
          } catch (_) {}
        }
        if (flatten) {
          try {
            doc.form.flattenAllFields();
          } catch (_) {}
        }
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });

class FormFillScreen extends StatefulWidget {
  final Uint8List bytes;
  const FormFillScreen({super.key, required this.bytes});

  @override
  State<FormFillScreen> createState() => _FormFillScreenState();
}

class _FormFillScreenState extends State<FormFillScreen> {
  final List<_Fld> _fields = [];
  final Map<int, TextEditingController> _ctrls = {};
  bool _loading = true;
  bool _saving = false;
  bool _flatten = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final found = await _readFields(widget.bytes);
      if (!mounted) return;
      for (final e in found) {
        _fields.add(e);
        if (e.kind == 'text') _ctrls[e.index] = TextEditingController(text: e.text);
      }
      if (mounted) setState(() => _loading = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '$e';
        });
      }
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      Uint8List? fontBytes;
      try {
        final d = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
        fontBytes = d.buffer.asUint8List();
      } catch (_) {}
      for (final e in _fields) {
        if (e.kind == 'text') e.text = _ctrls[e.index]?.text ?? e.text;
      }
      final out = await _fillFields(widget.bytes, fontBytes, _fields, _flatten);
      if (!mounted) return;
      Navigator.pop(context, out);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Kaydedilemedi: $e')),
      );
    }
  }

  Widget _row(_Fld e) {
    if (e.kind == 'text') {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: TextField(
          controller: _ctrls[e.index],
          decoration: InputDecoration(
            labelText: e.name,
            border: const OutlineInputBorder(),
          ),
        ),
      );
    }
    if (e.kind == 'check') {
      return CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(e.name),
        value: e.checked,
        onChanged: (v) => setState(() => e.checked = v ?? false),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: DropdownButtonFormField<int>(
        initialValue: (e.sel >= 0 && e.sel < e.options.length) ? e.sel : null,
        decoration: InputDecoration(
          labelText: e.name,
          border: const OutlineInputBorder(),
        ),
        items: [
          for (var k = 0; k < e.options.length; k++)
            DropdownMenuItem(value: k, child: Text(e.options[k])),
        ],
        onChanged: (v) => setState(() => e.sel = v ?? -1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Formu Doldur')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : (_error != null)
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Form okunamadı: $_error')))
              : _fields.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Bu PDF\'te doldurulabilir form alanı yok.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        for (final e in _fields) _row(e),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Doldurduktan sonra değiştirilemez yap'),
                          value: _flatten,
                          onChanged: (v) => setState(() => _flatten = v),
                        ),
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          onPressed: _saving ? null : _save,
                          icon: const Icon(Icons.check),
                          label: Text(_saving ? 'Kaydediliyor…' : 'Kaydet'),
                        ),
                      ],
                    ),
    );
  }
}
