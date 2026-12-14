#!/bin/bash
python3 - <<'PYEOF'
L='build_proj/lib/'
def apply(fn, edits):
    p=L+fn
    s=open(p,encoding='utf-8').read()
    for i,(old,new) in enumerate(edits):
        c=s.count(old)
        if c!=1:
            print('BULUNAMADI',fn,i,c); return
    for old,new in edits:
        s=s.replace(old,new,1)
    open(p,'w',encoding='utf-8').write(s)
    print('uygulandi',fn)

apply('big_viewer.dart',[
("""          final out5 = await PageAdd.insert(base, opt.atEnd ? -1 : pIdx, opt.kind);
          if (!opt.atEnd) {
            for (final q in _postits.notes) {
              if (q.page > pIdx + 1) q.page++;""",
"""          final out5 = await PageAdd.insert(base, opt.atEnd ? -1 : pIdx, opt.kind, before: opt.before);
          if (!opt.atEnd) {
            for (final q in _postits.notes) {
              if (q.page > (opt.before ? pIdx : pIdx + 1)) q.page++;"""),
])

apply('files_screen.dart',[
("""static const List<String> _filters = ['Tümü', 'PDF',""","""static const List<String> _filters = ['Tümü', 'Favoriler', 'PDF',"""),
("""      case 'PDF':
        return n.endsWith('.pdf');
""","""      case 'Favoriler':
        return _isFav(d);
      case 'PDF':
        return n.endsWith('.pdf');
"""),
("""    } else if (_view == 0) {
      list = list.where((d) => d.folder == (_folder ?? '')).toList();""","""    } else if (_view == 0 && _filter != 'Favoriler') {
      list = list.where((d) => d.folder == (_folder ?? '')).toList();"""),
("""    docs.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    try {
      final out = sfpdf.PdfDocument();""","""    final order = _selSet.toList();
    docs.sort((a, b) => order.indexOf(a.file.path).compareTo(order.indexOf(b.file.path)));
    try {
      final out = sfpdf.PdfDocument();"""),
("""Birleştirmek istediğin PDF""","""Seçtiğin sırayla birleştirilir. Birleştirmek istediğin PDF"""),
])

apply('paper_tool.dart',[
("""import 'dart:math' as math;
""","""import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
"""),
("""import 'main.dart' show PdfService;
""","""import 'package:path_provider/path_provider.dart';

import 'main.dart' show PdfService;
"""),
("""  @override
  void dispose() {
    _coverTitle.dispose();""","""  @override
  void initState() {
    super.initState();
    _loadDefault();
  }

  Future<File> _defFile() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/paper_default.json');
  }

  Future<void> _loadDefault() async {
    try {
      final f = await _defFile();
      if (!await f.exists()) return;
      final m = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _kind = ((m['kind'] as num?) ?? 0).toInt().clamp(0, _kinds.length - 1).toInt();
        _tone = ((m['tone'] as num?) ?? 0).toInt().clamp(0, _tones.length - 1).toInt();
        _landscape = m['land'] == true;
        _pages = ((m['pages'] as num?) ?? 5).toInt().clamp(1, 100).toInt();
        _cover = m['cover'] != false;
        _coverColor = ((m['cc'] as num?) ?? 0).toInt().clamp(0, _covers.length - 1).toInt();
      });
    } catch (_) {}
  }

  Future<void> _saveDefault() async {
    try {
      final f = await _defFile();
      await f.writeAsString(jsonEncode({
        'kind': _kind,
        'tone': _tone,
        'land': _landscape,
        'pages': _pages,
        'cover': _cover,
        'cc': _coverColor,
      }));
    } catch (_) {}
  }

  @override
  void dispose() {
    _coverTitle.dispose();"""),
("""  Future<void> _make() async {
    setState(() => _busy = true);
""","""  Future<void> _make() async {
    setState(() => _busy = true);
    _saveDefault();
"""),
])
PYEOF
echo yama tamam
