part of 'word_view.dart';

// Paragraf duzenleme: canli bicimli metin alani, arac cubugu, liste, tablo, resim.

/// Metin alaninda paragrafin gercek bicimlerini gosterir.
class _ParaController extends TextEditingController {
  final _Para p;
  _ParaController(this.p) : super(text: p.text.replaceAll(_em2, '\t'));

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final segs = p.segs.where((s) => s.img == null && s.text.isNotEmpty).toList();
    if (segs.map((s) => s.text.replaceAll(_em2, '\t')).join() != text) {
      return TextSpan(text: text, style: style);
    }
    return TextSpan(style: style, children: [
      for (final s in segs) TextSpan(text: s.text.replaceAll(_em2, '\t'), style: _look(s.r)),
    ]);
  }

  TextStyle _look(_Rpr r) {
    final deco = <TextDecoration>[];
    if (r.u == true) deco.add(TextDecoration.underline);
    if (r.strike == true) deco.add(TextDecoration.lineThrough);
    final va = r.va ?? 0;
    return TextStyle(
      color: r.color ?? const Color(0xFF1B1B1B),
      backgroundColor: r.hl,
      fontSize: ((r.sz ?? 11.0) * 1.45).clamp(11.0, 34.0).toDouble() * (va == 0 ? 1.0 : 0.7),
      fontWeight: r.b == true ? FontWeight.w700 : FontWeight.w400,
      fontStyle: r.i == true ? FontStyle.italic : FontStyle.normal,
      decoration: deco.isEmpty ? TextDecoration.none : TextDecoration.combine(deco),
    );
  }
}

extension _WordEdit on _WordViewScreenState {
  /// Yeniden yazilirsa kaybolacak icerik (baglanti, dipnot, alan, sekil...) var mi?
  bool _locked(_Para p) {
    final n = p.node;
    if (n == null) return false;
    return _lockRe.hasMatch(_xml.substring(n.s, n.e));
  }

  bool _canEdit(_Para p) => !p.hasImg && !p.hasTrack && !_locked(p);

  _Raw _rawOf(_Para p) {
    final have = p.raw;
    if (have != null) return have;
    final n = p.node!;
    var start = _xml.substring(n.s, n.te);
    if (start.endsWith('/>')) start = '${start.substring(0, start.length - 2)}>';
    final pp = n.first('pPr');
    final r = _Raw(start, pp == null ? '' : _xml.substring(pp.s, pp.e));
    p.raw = r;
    return r;
  }

  String _runXml(String rpr, String text) {
    final b = StringBuffer('<w:r>$rpr');
    final lines = text.split('\n');
    for (var i = 0; i < lines.length; i++) {
      if (i > 0) b.write('<w:br/>');
      final parts = lines[i].split(_em2);
      for (var k = 0; k < parts.length; k++) {
        if (k > 0) b.write('<w:tab/>');
        if (parts[k].isNotEmpty) b.write('<w:t xml:space="preserve">${_esc(parts[k])}</w:t>');
      }
    }
    b.write('</w:r>');
    return b.toString();
  }

  String _paraXml(_Para p) {
    final raw = _rawOf(p);
    final b = StringBuffer(raw.start)..write(raw.ppr);
    for (final s in p.segs) {
      if (s.img != null || s.text.isEmpty) continue;
      b.write(_runXml(s.rpr, s.text));
    }
    b.write('</w:p>');
    return b.toString();
  }

  void _refreshFirst(_Para p) {
    p.firstFmt = p.base;
    for (final s in p.segs) {
      if (s.text.isNotEmpty) {
        p.firstFmt = s.r;
        p.firstRpr = s.rpr;
        break;
      }
    }
  }

  /// Yeni metni eskisiyle karsilastirir; yalnizca degisen aralik guncellenir,
  /// boylece paragraftaki calisma bicimleri (kalin, renk...) korunur.
  void _applyText(_Para p, String nt) {
    final old = p.text;
    if (nt == old) return;
    var a = 0;
    final minLen = math.min(old.length, nt.length);
    while (a < minLen && old.codeUnitAt(a) == nt.codeUnitAt(a)) {
      a++;
    }
    var b = 0;
    while (b < minLen - a && old.codeUnitAt(old.length - 1 - b) == nt.codeUnitAt(nt.length - 1 - b)) {
      b++;
    }
    final delEnd = old.length - b;
    final ins = nt.substring(a, nt.length - b);
    final out = <_Seg>[];
    var pos = 0;
    var inserted = false;
    for (final s in p.segs) {
      if (s.img != null || s.text.isEmpty) {
        out.add(s);
        continue;
      }
      final s0 = pos;
      final s1 = pos + s.text.length;
      pos = s1;
      final pre = a > s0 ? s.text.substring(0, math.min(s1, a) - s0) : '';
      final suf = delEnd < s1 ? s.text.substring(math.max(s0, delEnd) - s0) : '';
      final here = !inserted && ins.isNotEmpty && a <= s1 && (a > s0 || s0 == 0);
      if (here) inserted = true;
      final t = (here ? pre + ins : pre) + suf;
      if (t.isNotEmpty) out.add(s.cp(t));
    }
    if (ins.isNotEmpty && !inserted) {
      out.add(_Seg(ins, p.firstFmt, rpr: p.firstRpr));
    }
    p.segs = out;
    p.text = nt;
    _refreshFirst(p);
  }

  void _commit(_Para p) {
    final xml = _paraXml(p);
    final have = p.ed;
    if (have == null) {
      final n = p.node!;
      final ed = _Ed(n.s, n.e, xml);
      p.ed = ed;
      _eds.add(ed);
    } else {
      have.xml = xml;
    }
    p.edited = true;
    _dirty = true;
    _rev++;
  }

  void _setText(_Para p, String t) {
    final nt = t.replaceAll('\t', _em2);
    if (nt == p.text) return;
    _applyText(p, nt);
    _commit(p);
  }

  _Rpr _rprAt(_Para p, int idx) {
    var pos = 0;
    for (final s in p.segs) {
      if (s.img != null || s.text.isEmpty) continue;
      final e = pos + s.text.length;
      if (idx < e) return s.r;
      pos = e;
    }
    return p.firstFmt;
  }

  void _fmtRange(_Para p, int from, int to, _FmtOp op) {
    final len = p.text.length;
    var a = from;
    var b = to;
    if (a >= b) {
      a = 0;
      b = len;
    }
    if (b > len) b = len;
    if (a < 0) a = 0;
    final out = <_Seg>[];
    var pos = 0;
    for (final s in p.segs) {
      if (s.img != null || s.text.isEmpty) {
        out.add(s);
        continue;
      }
      final s0 = pos;
      final s1 = pos + s.text.length;
      pos = s1;
      if (b <= s0 || a >= s1) {
        out.add(s);
        continue;
      }
      final i0 = math.max(a, s0) - s0;
      final i1 = math.min(b, s1) - s0;
      if (i0 > 0) out.add(s.cp(s.text.substring(0, i0)));
      final nr = op.clearAll ? p.base.copy() : s.r.copy();
      if (!op.clearAll) _applyOp(nr, op);
      out.add(s.cp(s.text.substring(i0, i1), r: nr, rpr: _modRpr(s.rpr, op)));
      if (i1 < s.text.length) out.add(s.cp(s.text.substring(i1)));
    }
    p.segs = out;
    _refreshFirst(p);
    _commit(p);
  }

  void _pprSet(_Para p, Map<String, String?> set) {
    final raw = _rawOf(p);
    p.raw = _Raw(raw.start, _modTags(raw.ppr, 'pPr', _pprOrder, set));
    _commit(p);
  }

  void _alignPara(_Para p, String jc) {
    final short = jc == 'both' ? 'j' : (jc == 'center' ? 'c' : (jc == 'right' ? 'r' : 'l'));
    p.direct.jc = short;
    p.eff.jc = short;
    _pprSet(p, <String, String?>{'jc': '<w:jc w:val="$jc"/>'});
  }

  /// Etiketin diger ozelliklerini koruyarak verilenleri degistirir.
  String _attrs(_Para p, String tag, Map<String, String> set, List<String> drop) {
    final m = RegExp('<w:$tag\\b([^>]*?)/?>').firstMatch(_rawOf(p).ppr);
    final out = <String, String>{};
    if (m != null) {
      for (final a in RegExp(r'w:(\w+)="([^"]*)"').allMatches(m.group(1)!)) {
        if (!drop.contains(a.group(1))) out[a.group(1)!] = a.group(2)!;
      }
    }
    out.addAll(set);
    return '<w:$tag ${out.entries.map((e) => 'w:${e.key}="${e.value}"').join(' ')}/>';
  }

  void _lineSpacing(_Para p, double v) {
    p.eff.line = v;
    p.direct.line = v;
    _pprSet(p, <String, String?>{
      'spacing': _attrs(p, 'spacing', <String, String>{'line': '${(v * 240).round()}', 'lineRule': 'auto'}, const <String>[]),
    });
  }

  bool _inList(_Para p) => p.eff.numId != null && p.eff.numId != '0';

  bool _isBullet(_Para p) => _inList(p) && _pr?.nm.lvl(p.eff.numId!, p.eff.ilvl ?? 0)?.fmt == 'bullet';

  void _setNum(_Para p, String id, int lv) {
    p.eff.numId = id;
    p.eff.ilvl = lv;
    p.direct.numId = id;
    p.direct.ilvl = lv;
    _pprSet(p, <String, String?>{'numPr': '<w:numPr><w:ilvl w:val="$lv"/><w:numId w:val="$id"/></w:numPr>'});
  }

  void _toggleList(_Para p, bool bullet) {
    if (_inList(p) && _isBullet(p) == bullet) {
      p.eff.numId = '0';
      p.direct.numId = '0';
      final fromStyle = _pr?.st.chainP(p.sid).numId != null;
      _pprSet(p, <String, String?>{
        'numPr': fromStyle ? '<w:numPr><w:ilvl w:val="0"/><w:numId w:val="0"/></w:numPr>' : null,
        'ind': null,
      });
      return;
    }
    final id = _ensureNum(bullet);
    if (id == null) {
      _snack('Bu belgede liste eklenemedi.');
      return;
    }
    _setNum(p, id, (p.eff.ilvl ?? 0).clamp(0, 8).toInt());
  }

  void _indent(_Para p, int dir) {
    if (_inList(p)) {
      _setNum(p, p.eff.numId!, ((p.eff.ilvl ?? 0) + dir).clamp(0, 8).toInt());
      return;
    }
    final v = ((p.eff.left ?? 0) + dir * 36.0).clamp(0.0, 360.0).toDouble();
    p.eff.left = v;
    p.direct.left = v;
    _pprSet(p, <String, String?>{
      'ind': _attrs(p, 'ind', <String, String>{'left': '${(v * 20).round()}'}, const <String>['start']),
    });
  }

  String _part(String path) {
    final b = _files?[path];
    return b == null ? '' : utf8.decode(b, allowMalformed: true);
  }

  void _putPart(String path, String s) => _files![path] = Uint8List.fromList(utf8.encode(s));

  int _maxId(String xml, String re) {
    var m = 0;
    for (final x in RegExp(re).allMatches(xml)) {
      m = math.max(m, int.tryParse(x.group(1)!) ?? 0);
    }
    return m;
  }

  void _addContentType(String entry, String key) {
    final ct = _part('[Content_Types].xml');
    if (ct.isEmpty || ct.contains(key)) return;
    _putPart('[Content_Types].xml', ct.replaceFirst('</Types>', '$entry</Types>'));
  }

  bool _addRel(String id, String type, String target) {
    var r = _part('word/_rels/document.xml.rels');
    if (r.isEmpty) return false;
    final rel = '<Relationship Id="$id" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/$type" Target="$target"/>';
    if (!r.contains('</Relationships>')) return false;
    r = r.replaceFirst('</Relationships>', '$rel</Relationships>');
    _putPart('word/_rels/document.xml.rels', r);
    return true;
  }

  /// Madde isaretli / numarali liste tanimini bulur, yoksa numbering.xml'e ekler.
  String? _ensureNum(bool bullet) {
    final mark = bullet ? 'pm-bullet' : 'pm-number';
    var x = _part('word/numbering.xml');
    if (x.isEmpty) {
      x = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
          '<w:numbering xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"></w:numbering>';
      final rels = _part('word/_rels/document.xml.rels');
      if (!rels.contains('numbering.xml') && !_addRel('rIdPmNum', 'numbering', 'numbering.xml')) return null;
      _addContentType(
          '<Override PartName="/word/numbering.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"/>',
          '/word/numbering.xml');
    }
    for (final a in RegExp(r'<w:abstractNum\b[^>]*w:abstractNumId="(\d+)"[^>]*>(.*?)</w:abstractNum>', dotAll: true).allMatches(x)) {
      if (!a.group(2)!.contains('w:val="$mark"')) continue;
      final n = RegExp('<w:num\\b[^>]*w:numId="(\\d+)"[^>]*>\\s*<w:abstractNumId w:val="${a.group(1)}"/>').firstMatch(x);
      if (n != null) return n.group(1);
    }
    if (x.trimRight().endsWith('/>') && !x.contains('</w:numbering>')) {
      final i = x.lastIndexOf('/>');
      x = '${x.substring(0, i)}></w:numbering>';
    }
    final aid = _maxId(x, r'w:abstractNumId="(\d+)"') + 1;
    final nid = _maxId(x, r'<w:num\b[^>]*w:numId="(\d+)"') + 1;
    final b = StringBuffer('<w:abstractNum w:abstractNumId="$aid"><w:multiLevelType w:val="hybridMultilevel"/><w:name w:val="$mark"/>');
    const marks = <String>['•', '◦', '▪'];
    const fmts = <String>['decimal', 'lowerLetter', 'lowerRoman'];
    for (var i = 0; i < 9; i++) {
      final fmt = bullet ? 'bullet' : fmts[i % 3];
      final txt = bullet ? marks[i % 3] : '%${i + 1}.';
      b.write('<w:lvl w:ilvl="$i"><w:start w:val="1"/><w:numFmt w:val="$fmt"/><w:lvlText w:val="$txt"/><w:lvlJc w:val="left"/>'
          '<w:pPr><w:ind w:left="${720 * (i + 1)}" w:hanging="360"/></w:pPr></w:lvl>');
    }
    b.write('</w:abstractNum>');
    final first = x.indexOf(RegExp(r'<w:num[\s>]'));
    final end = x.lastIndexOf('</w:numbering>');
    if (end < 0) return null;
    final at = first >= 0 ? first : end;
    x = x.substring(0, at) + b.toString() + x.substring(at);
    var tail = x.indexOf('<w:numIdMacAtCleanup');
    if (tail < 0) tail = x.lastIndexOf('</w:numbering>');
    x = '${x.substring(0, tail)}<w:num w:numId="$nid"><w:abstractNumId w:val="$aid"/></w:num>${x.substring(tail)}';
    _putPart('word/numbering.xml', x);
    _pr?.nm.parse(_parseXml(x));
    return '$nid';
  }

  /// Baslik stili belgede yoksa styles.xml'e eklenir.
  String? _headingId(int n) {
    final pr = _pr;
    if (pr == null) return null;
    final have = pr.st.idByName('heading $n');
    if (have != null) return have;
    if (_files == null || _files!['word/styles.xml'] == null) return null;
    final id = 'Heading$n';
    const sizes = <double>[0, 20, 16, 14];
    final sz = sizes[n.clamp(1, 3).toInt()];
    final s = _Sty(id);
    s.name = 'heading $n';
    s.r.b = true;
    s.r.sz = sz;
    s.p.before = 12;
    s.p.after = 3;
    pr.st.m[id] = s;
    final half = (sz * 2).round();
    _styleAdds.add('<w:style w:type="paragraph" w:styleId="$id"><w:name w:val="heading $n"/>'
        '<w:basedOn w:val="${pr.st.defPara ?? 'Normal'}"/><w:next w:val="${pr.st.defPara ?? 'Normal'}"/><w:qFormat/>'
        '<w:pPr><w:keepNext/><w:spacing w:before="240" w:after="60"/><w:outlineLvl w:val="${n - 1}"/></w:pPr>'
        '<w:rPr><w:b/><w:bCs/><w:sz w:val="$half"/><w:szCs w:val="$half"/></w:rPr></w:style>');
    return id;
  }

  void _stylePara(_Para p, int kind) {
    // kind: 0 Normal, 1..3 Baslik
    final pr = _pr;
    if (pr == null) return;
    final sid = kind == 0 ? (pr.st.defPara ?? 'Normal') : _headingId(kind);
    if (sid == null) {
      _snack('Bu belgede stil eklenemedi.');
      return;
    }
    final raw = _rawOf(p);
    p.raw = _Raw(raw.start, _modPpr(raw.ppr, style: sid));
    pr.restyle(p, sid);
    _commit(p);
  }

  _Para _insertAfter(_Para p) {
    final raw = _rawOf(p);
    final nr = _Raw('<w:p>', raw.ppr.replaceAll(RegExp(r'<w:sectPr\b[^>]*/>|<w:sectPr\b.*?</w:sectPr>', dotAll: true), ''));
    final node = p.node;
    final int pos = node != null ? node.e : p.ed!.s;
    final np = _Para();
    np.owner = p.owner;
    np.raw = nr;
    np.eff = _Ppr()..merge(p.eff);
    np.direct = _Ppr()..merge(p.direct);
    np.base = p.base;
    np.firstFmt = p.firstFmt;
    np.firstRpr = p.firstRpr;
    np.sid = p.sid;
    np.hl = p.hl;
    np.label = p.label;
    np.hang = p.hang;
    np.inCell = p.inCell;
    final ed = _Ed(pos, pos, _paraXml(np));
    np.ed = ed;
    np.edited = true;
    var idx = _eds.length;
    if (node == null) {
      idx = _eds.indexOf(p.ed!) + 1;
    } else {
      for (var k = 0; k < _eds.length; k++) {
        if (_eds[k].s == pos && _eds[k].e == pos) {
          idx = k;
          break;
        }
      }
    }
    _eds.insert(idx, ed);
    final i = p.owner.indexOf(p);
    p.owner.insert(i + 1, np);
    _dirty = true;
    _rev++;
    return np;
  }

  void _deletePara(_Para p) {
    final canRemove = p.owner.length > 1 && !(p.inCell && identical(p.owner.last, p));
    if (!canRemove) {
      p.segs = <_Seg>[];
      p.text = '';
      _commit(p);
      return;
    }
    final node = p.node;
    if (node == null) {
      _eds.remove(p.ed);
    } else {
      final have = p.ed;
      if (have == null) {
        final ed = _Ed(node.s, node.e, '');
        p.ed = ed;
        _eds.add(ed);
      } else {
        have.xml = '';
      }
    }
    p.owner.remove(p);
    _dirty = true;
    _rev++;
  }

  void _insertXmlAfter(_Para p, String xml) {
    final n = p.node;
    if (n == null) return;
    _eds.add(_Ed(n.e, n.e, xml));
    _dirty = true;
    _rev++;
  }

  // ---------------- tablo ----------------

  String _tableXml(int rows, int cols) {
    final w = 9000 ~/ cols;
    const sides = <String>['top', 'left', 'bottom', 'right', 'insideH', 'insideV'];
    final b = StringBuffer('<w:tbl><w:tblPr><w:tblW w:w="5000" w:type="pct"/><w:tblBorders>');
    for (final s in sides) {
      b.write('<w:$s w:val="single" w:sz="4" w:space="0" w:color="808080"/>');
    }
    b.write('</w:tblBorders></w:tblPr><w:tblGrid>');
    for (var c = 0; c < cols; c++) {
      b.write('<w:gridCol w:w="$w"/>');
    }
    b.write('</w:tblGrid>');
    for (var r = 0; r < rows; r++) {
      b.write('<w:tr>');
      for (var c = 0; c < cols; c++) {
        b.write('<w:tc><w:tcPr><w:tcW w:w="$w" w:type="dxa"/></w:tcPr><w:p/></w:tc>');
      }
      b.write('</w:tr>');
    }
    // Word, tablodan sonra bir paragraf bekler.
    b.write('</w:tbl><w:p/>');
    return b.toString();
  }

  Future<List<int>?> _askTable() {
    var r = 3, c = 3;
    return showDialog<List<int>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          Widget step(String label, int v, int max, void Function(int) on) => Row(children: [
                Expanded(child: Text(label)),
                IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: v > 1 ? () => set(() => on(v - 1)) : null),
                SizedBox(width: 28, child: Text('$v', textAlign: TextAlign.center)),
                IconButton(icon: const Icon(Icons.add_circle_outline), onPressed: v < max ? () => set(() => on(v + 1)) : null),
              ]);
          return AlertDialog(
            title: const Text('Tablo ekle'),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              step('Satır', r, 30, (v) => r = v),
              step('Sütun', c, 10, (v) => c = v),
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
              FilledButton(onPressed: () => Navigator.pop(ctx, <int>[r, c]), child: const Text('Ekle')),
            ],
          );
        },
      ),
    );
  }

  /// Paragrafi icine alan en icteki tablo satiri ve tablosu.
  List<_N?> _rowOf(_Para p) {
    final n = p.node;
    _N? tr, tbl;
    if (n == null) return <_N?>[null, null];
    var cur = _parseXml(_xml);
    var go = true;
    while (go) {
      go = false;
      for (final x in cur.c) {
        if (x.s <= n.s && x.e >= n.e) {
          if (x.t == 'tr') tr = x;
          if (x.t == 'tbl') tbl = x;
          cur = x;
          go = true;
          break;
        }
      }
    }
    return <_N?>[tr, tbl];
  }

  void _tableOp(_Para p, String op) {
    final at = _rowOf(p);
    final tr = at[0], tbl = at[1];
    if (tr == null || tbl == null) return;
    if (op == 'rowadd') {
      final trPr = tr.first('trPr');
      final b = StringBuffer('<w:tr>');
      if (trPr != null) b.write(_xml.substring(trPr.s, trPr.e).replaceAll(RegExp(r'<w:tblHeader\b[^>]*/>'), ''));
      for (final tc in tr.all('tc')) {
        final pr = tc.first('tcPr');
        b.write('<w:tc>${pr == null ? '' : _xml.substring(pr.s, pr.e)}<w:p/></w:tc>');
      }
      b.write('</w:tr>');
      _eds.add(_Ed(tr.e, tr.e, b.toString()));
    } else {
      final whole = op == 'tbldel' || tbl.all('tr').length <= 1;
      final target = whole ? tbl : tr;
      _eds.removeWhere((e) => e.s >= target.s && e.e <= target.e);
      // Hucre icindeki tek tablo silinirse hucrede bir paragraf kalmali.
      _eds.add(_Ed(target.s, target.e, whole && p.inCell && _nested(tbl) ? '<w:p/>' : ''));
    }
    _dirty = true;
    _rev++;
  }

  bool _nested(_N tbl) => RegExp(r'<w:tc[\s>]').allMatches(_xml.substring(0, tbl.s)).length >
      RegExp(r'</w:tc>').allMatches(_xml.substring(0, tbl.s)).length;

  // ---------------- resim ----------------

  Future<void> _insertImage(_Para p) async {
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
      if (x == null) return;
      final bytes = await x.readAsBytes();
      final png = bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50;
      final jpg = bytes.length > 3 && bytes[0] == 0xFF && bytes[1] == 0xD8;
      if (!png && !jpg) {
        _snack('Yalnızca JPG ve PNG resim eklenebilir.');
        return;
      }
      final img = await decodeImageFromList(bytes);
      final iw = img.width.toDouble(), ih = img.height.toDouble();
      img.dispose();
      final wpt = math.min(iw * 0.75, 420.0);
      final cx = (wpt * 12700).round();
      final cy = (wpt * ih / iw * 12700).round();
      var n = 1;
      final ext = png ? 'png' : 'jpeg';
      final rels = _part('word/_rels/document.xml.rels');
      while (_files!.containsKey('word/media/pmimg$n.$ext') || rels.contains('rIdPm$n"')) {
        n++;
      }
      if (!_addRel('rIdPm$n', 'image', 'media/pmimg$n.$ext')) {
        _snack('Bu belgeye resim eklenemedi.');
        return;
      }
      _files!['word/media/pmimg$n.$ext'] = bytes;
      _addContentType('<Default Extension="$ext" ContentType="image/$ext"/>', 'Extension="$ext"');
      final id = 7000 + n;
      const a = 'http://schemas.openxmlformats.org/drawingml/2006/main';
      const pic = 'http://schemas.openxmlformats.org/drawingml/2006/picture';
      _insertXmlAfter(
          p,
          '<w:p><w:r><w:drawing>'
          '<wp:inline xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" distT="0" distB="0" distL="0" distR="0">'
          '<wp:extent cx="$cx" cy="$cy"/><wp:docPr id="$id" name="Resim $n"/>'
          '<a:graphic xmlns:a="$a"><a:graphicData uri="$pic"><pic:pic xmlns:pic="$pic">'
          '<pic:nvPicPr><pic:cNvPr id="$id" name="pmimg$n.$ext"/><pic:cNvPicPr/></pic:nvPicPr>'
          '<pic:blipFill><a:blip xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" r:embed="rIdPm$n"/>'
          '<a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
          '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr>'
          '</pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>');
    } catch (e) {
      _snack('Resim eklenemedi: $e');
    }
  }

  // ---------------- arayuz ----------------

  Widget _tbBtn(IconData ic, String tip, VoidCallback f, {bool on = false}) {
    return IconButton(
      icon: Icon(ic, size: 22, color: on ? AppTheme.accent(context) : null),
      style: on ? IconButton.styleFrom(backgroundColor: AppTheme.accentSoft(context)) : null,
      tooltip: tip,
      visualDensity: VisualDensity.compact,
      onPressed: f,
    );
  }

  Widget _swatch(Color c, VoidCallback f) => InkWell(
        onTap: f,
        child: Container(
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(4), border: Border.all(color: Colors.black26)),
        ),
      );

  Future<String?> _pickHighlight() {
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Vurgu rengi'),
        content: SizedBox(
          width: 300,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            GridView.count(
              crossAxisCount: 5,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (final e in _hlNames.entries)
                  if (e.key != 'white') _swatch(e.value, () => Navigator.pop(ctx, e.key)),
              ],
            ),
            TextButton(onPressed: () => Navigator.pop(ctx, ''), child: const Text('Vurguyu kaldır')),
          ]),
        ),
      ),
    );
  }

  Widget _menu<T>(IconData ic, String tip, List<MapEntry<T, String>> items, void Function(T) on) => PopupMenuButton<T>(
        icon: Icon(ic, size: 22),
        tooltip: tip,
        onSelected: on,
        itemBuilder: (_) => [for (final e in items) PopupMenuItem<T>(value: e.key, child: Text(e.value))],
      );

  /// Duzenlenemeyen paragraf: neden bildirilir, silme ve altina ekleme sunulur.
  Future<String?> _lockedSheet(_Para p) {
    final why = p.hasImg
        ? 'Bu paragrafta resim var.'
        : p.hasTrack
            ? 'Bu paragrafta izlenen değişiklik var.'
            : 'Bu paragrafta bağlantı, dipnot, alan veya şekil var; bozulmaması için metni değiştirilmiyor.';
    return showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 8), child: Text(why)),
          ListTile(leading: const Icon(Icons.add_rounded), title: const Text('Altına paragraf ekle'), onTap: () => Navigator.pop(ctx, 'add')),
          ListTile(leading: const Icon(Icons.delete_outline_rounded), title: const Text('Paragrafı sil'), onTap: () => Navigator.pop(ctx, 'del')),
          if (p.inCell)
            ListTile(leading: const Icon(Icons.grid_off_rounded), title: const Text('Tabloyu sil'), onTap: () => Navigator.pop(ctx, 'tbldel')),
        ]),
      ),
    );
  }

  Future<String?> _editSheet(_Para p) async {
    final ctl = _ParaController(p);
    var caret = const TextSelection.collapsed(offset: -1);
    ctl.addListener(() {
      if (ctl.selection.isValid) caret = ctl.selection;
    });
    int adj(int i) {
      final t = ctl.text;
      var n = 0;
      for (var x = 0; x < math.min(i, t.length); x++) {
        if (t.codeUnitAt(x) == 9) n++;
      }
      return i + n;
    }

    // Secili araligin (yoksa tum paragrafin) ilk harfindeki bicim.
    _Rpr now() => _rprAt(p, caret.isValid && !caret.isCollapsed ? adj(caret.start) : 0);

    final r = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      enableDrag: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          void fmt(_FmtOp op) {
            _setText(p, ctl.text);
            final sel = caret;
            final has = sel.isValid && !sel.isCollapsed;
            _fmtRange(p, has ? adj(sel.start) : 0, has ? adj(sel.end) : 0, op);
            set(() {});
          }

          void para(VoidCallback f) {
            _setText(p, ctl.text);
            f();
            set(() {});
          }

          final cur = now();
          final sz = cur.sz ?? p.base.sz ?? 11.0;
          final jc = p.eff.jc ?? 'l';
          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 6, 8, 0),
                    child: Row(children: [
                      _tbBtn(Icons.delete_outline_rounded, 'Paragrafı sil', () => Navigator.pop(ctx, 'del')),
                      TextButton(onPressed: () => Navigator.pop(ctx, 'add'), child: const Text('Altına ekle')),
                      const Spacer(),
                      TextButton(onPressed: () => Navigator.pop(ctx, 'cancel'), child: const Text('İptal')),
                      FilledButton(onPressed: () => Navigator.pop(ctx, 'ok'), child: const Text('Tamam')),
                    ]),
                  ),
                  Container(
                    margin: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                    child: TextField(
                      controller: ctl,
                      autofocus: true,
                      minLines: 2,
                      maxLines: 6,
                      keyboardType: TextInputType.multiline,
                      textAlign: jc == 'c' ? TextAlign.center : (jc == 'r' ? TextAlign.right : (jc == 'j' ? TextAlign.justify : TextAlign.left)),
                      cursorColor: const Color(0xFF1565C0),
                      style: const TextStyle(color: Color(0xFF1B1B1B), fontSize: 16),
                      decoration: const InputDecoration(border: InputBorder.none, filled: false),
                      onChanged: (v) => _setText(p, v),
                    ),
                  ),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: [
                      _tbBtn(Icons.format_bold_rounded, 'Kalın', () => fmt(_FmtOp()..b = !(now().b == true)), on: cur.b == true),
                      _tbBtn(Icons.format_italic_rounded, 'İtalik', () => fmt(_FmtOp()..i = !(now().i == true)), on: cur.i == true),
                      _tbBtn(Icons.format_underlined_rounded, 'Altı çizili', () => fmt(_FmtOp()..u = !(now().u == true)), on: cur.u == true),
                      _tbBtn(Icons.strikethrough_s_rounded, 'Üzeri çizili', () => fmt(_FmtOp()..strike = !(now().strike == true)),
                          on: cur.strike == true),
                      _tbBtn(Icons.format_color_text_rounded, 'Yazı rengi', () async {
                        final c = await showColorPalette(ctx, now().color ?? const Color(0xFF000000));
                        if (c != null) fmt(_FmtOp()..color = c.toARGB32() & 0xFFFFFF);
                      }),
                      _tbBtn(Icons.border_color_rounded, 'Vurgu', () async {
                        final h = await _pickHighlight();
                        if (h != null) fmt(h.isEmpty ? (_FmtOp()..clearHl = true) : (_FmtOp()..hl = h));
                      }),
                      _tbBtn(Icons.remove_rounded, 'Yazıyı küçült', () => fmt(_FmtOp()..sz = (sz - 1).clamp(6.0, 96.0).toDouble())),
                      Text(sz == sz.roundToDouble() ? '${sz.round()}' : '$sz', style: const TextStyle(fontWeight: FontWeight.w700)),
                      _tbBtn(Icons.add_rounded, 'Yazıyı büyüt', () => fmt(_FmtOp()..sz = (sz + 1).clamp(6.0, 96.0).toDouble())),
                      _menu<String>(
                        Icons.font_download_outlined,
                        'Yazı tipi',
                        [for (final f in _fonts) MapEntry(f, f)],
                        (f) => fmt(_FmtOp()..font = f),
                      ),
                      _tbBtn(Icons.superscript_rounded, 'Üst simge', () => fmt(_FmtOp()..va = now().va == 1 ? 0 : 1), on: cur.va == 1),
                      _tbBtn(Icons.subscript_rounded, 'Alt simge', () => fmt(_FmtOp()..va = now().va == -1 ? 0 : -1), on: cur.va == -1),
                      _tbBtn(Icons.format_clear_rounded, 'Biçimi temizle', () => fmt(_FmtOp()..clearAll = true)),
                    ]),
                  ),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: [
                      _tbBtn(Icons.format_align_left_rounded, 'Sola', () => para(() => _alignPara(p, 'left')), on: jc == 'l'),
                      _tbBtn(Icons.format_align_center_rounded, 'Ortala', () => para(() => _alignPara(p, 'center')), on: jc == 'c'),
                      _tbBtn(Icons.format_align_right_rounded, 'Sağa', () => para(() => _alignPara(p, 'right')), on: jc == 'r'),
                      _tbBtn(Icons.format_align_justify_rounded, 'İki yana', () => para(() => _alignPara(p, 'both')), on: jc == 'j'),
                      _tbBtn(Icons.format_list_bulleted_rounded, 'Madde işareti', () => para(() => _toggleList(p, true)),
                          on: _isBullet(p)),
                      _tbBtn(Icons.format_list_numbered_rounded, 'Numaralı liste', () => para(() => _toggleList(p, false)),
                          on: _inList(p) && !_isBullet(p)),
                      _tbBtn(Icons.format_indent_decrease_rounded, 'Girintiyi azalt', () => para(() => _indent(p, -1))),
                      _tbBtn(Icons.format_indent_increase_rounded, 'Girintiyi artır', () => para(() => _indent(p, 1))),
                      _menu<double>(
                        Icons.format_line_spacing_rounded,
                        'Satır aralığı',
                        const [
                          MapEntry(1.0, '1,0'),
                          MapEntry(1.15, '1,15'),
                          MapEntry(1.5, '1,5'),
                          MapEntry(2.0, '2,0'),
                          MapEntry(2.5, '2,5'),
                          MapEntry(3.0, '3,0'),
                        ],
                        (v) => para(() => _lineSpacing(p, v)),
                      ),
                      _menu<int>(
                        Icons.title_rounded,
                        'Stil',
                        const [MapEntry(0, 'Normal'), MapEntry(1, 'Başlık 1'), MapEntry(2, 'Başlık 2'), MapEntry(3, 'Başlık 3')],
                        (k) => para(() => _stylePara(p, k)),
                      ),
                      _menu<String>(
                        Icons.add_box_outlined,
                        'Ekle',
                        const [MapEntry('table', 'Tablo'), MapEntry('image', 'Resim'), MapEntry('pagebreak', 'Sayfa sonu')],
                        (k) => Navigator.pop(ctx, k),
                      ),
                      if (p.inCell)
                        _menu<String>(
                          Icons.table_chart_outlined,
                          'Tablo',
                          const [MapEntry('rowadd', 'Altına satır ekle'), MapEntry('rowdel', 'Satırı sil'), MapEntry('tbldel', 'Tabloyu sil')],
                          (k) => Navigator.pop(ctx, k),
                        ),
                    ]),
                  ),
                  const SizedBox(height: 4),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (r != 'cancel') _setText(p, ctl.text);
    return r ?? 'ok';
  }

  Future<void> _editPara(_Para p) async {
    final before = _buildBytes();
    final wasDirty = _dirty;
    final rev = _rev;
    final String? r = _canEdit(p) ? await _editSheet(p) : await _lockedSheet(p);
    if (!mounted || r == null) return;
    if (r == 'cancel') {
      if (_rev != rev) {
        _reload(before);
        _refresh(wasDirty);
      }
      return;
    }
    int? open;
    if (r == 'del') {
      _deletePara(p);
    } else if (r == 'add') {
      final np = _insertAfter(p);
      open = _allParas().indexOf(np);
    } else if (r == 'table') {
      final t = await _askTable();
      if (t != null) _insertXmlAfter(p, _tableXml(t[0], t[1]));
    } else if (r == 'image') {
      await _insertImage(p);
    } else if (r == 'pagebreak') {
      _insertXmlAfter(p, '<w:p><w:r><w:br w:type="page"/></w:r></w:p>');
    } else if (r == 'rowadd' || r == 'rowdel' || r == 'tbldel') {
      _tableOp(p, r);
    }
    if (!mounted) return;
    _finishChange(before, wasDirty, rev);
    if (open != null) {
      final all = _allParas();
      if (open >= 0 && open < all.length) await _editPara(all[open]);
    }
  }
}
