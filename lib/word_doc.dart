part of 'word_view.dart';

// Belge modeli (paragraf, tablo, resim, yorum) ve DOCX ayristiricisi.

class _Img {
  final Uint8List bytes;
  final double w, h;
  _Img(this.bytes, this.w, this.h);
}

class _Seg {
  final String text;
  final _Rpr r;
  final _Img? img;
  final String rpr; // orijinal <w:rPr> xml'i (kaydederken korunur)
  final int mark; // 0 normal, 1 eklenen, 2 silinen (izlenen degisiklik)
  final String? link;
  final String? cid; // yorum numarasi
  _Seg(this.text, this.r, {this.img, this.rpr = '', this.mark = 0, this.link, this.cid});
  _Seg cp(String t, {_Rpr? r, String? rpr}) =>
      _Seg(t, r ?? this.r, img: img, rpr: rpr ?? this.rpr, mark: mark, link: link, cid: cid);
}

class _Raw {
  final String start, ppr;
  _Raw(this.start, this.ppr);
}

class _Ed {
  int s;
  int e;
  String xml;
  _Ed(this.s, this.e, this.xml);
}

abstract class _Block {}

class _Para extends _Block {
  List<_Seg> segs = <_Seg>[];
  String text = '';
  _Ppr eff = _Ppr();
  _Ppr direct = _Ppr();
  _Rpr base = _Rpr();
  _Rpr firstFmt = _Rpr();
  String firstRpr = '';
  String? sid;
  int hl = 0;
  String? label;
  double hang = 0;
  bool hasImg = false, inCell = false, edited = false, hasTrack = false;
  final List<_Block> extra = <_Block>[];
  List<_Block> owner = <_Block>[];
  _N? node;
  _Raw? raw;
  _Ed? ed;
}

class _Cell {
  final List<_Block> blocks = <_Block>[];
  double w = 80;
  int span = 1;
  String? vm;
  Color? fill;
  bool bordered = false;
}

class _Row {
  final List<_Cell> cells = <_Cell>[];
}

class _Tbl extends _Block {
  final List<_Row> rows = <_Row>[];
  bool bordered = false;
  Color? color;
}

class _Doc {
  final List<_Block> blocks = <_Block>[];
  final Map<String, List<String>> comments = <String, List<String>>{};
  double pgW = 595, mL = 72, mR = 72;
}

class _DocParser {
  final Map<String, Uint8List> files;
  final String xml;
  final _Styles st = _Styles();
  final _Numbering nm = _Numbering();
  final Map<String, String> rels = <String, String>{};
  _DocParser(this.files, this.xml);

  String _txt(String path) {
    final b = files[path];
    return b == null ? '' : utf8.decode(b, allowMalformed: true);
  }

  void _gather(_N n, StringBuffer b) {
    for (final x in n.c) {
      if (x.t == 't') {
        b.write(x.tx);
      } else {
        _gather(x, b);
        if (x.t == 'p') b.write('\n');
      }
    }
  }

  _Doc run() {
    final root = _parseXml(xml);
    final sx = _txt('word/styles.xml');
    if (sx.isNotEmpty) st.parse(_parseXml(sx));
    final nx = _txt('word/numbering.xml');
    if (nx.isNotEmpty) nm.parse(_parseXml(nx));
    final rx = _txt('word/_rels/document.xml.rels');
    if (rx.isNotEmpty) {
      final rr = _parseXml(rx).first('Relationships');
      if (rr != null) {
        for (final x in rr.all('Relationship')) {
          final id = x.at('Id');
          final tg = x.at('Target');
          if (id != null && tg != null) rels[id] = tg;
        }
      }
    }
    final body = root.first('document')?.first('body');
    if (body == null) throw const FormatException('Word icerigi (body) bulunamadi.');
    final doc = _Doc();
    final cx = _txt('word/comments.xml');
    if (cx.isNotEmpty) {
      final cr = _parseXml(cx).first('comments');
      if (cr != null) {
        for (final c in cr.all('comment')) {
          final id = c.at('id');
          if (id == null) continue;
          final b = StringBuffer();
          _gather(c, b);
          doc.comments[id] = <String>[c.at('author') ?? '', b.toString().trim()];
        }
      }
    }
    _addBlocks(body, doc.blocks, false);
    final sp = body.first('sectPr');
    if (sp != null) {
      final w = double.tryParse(sp.first('pgSz')?.at('w') ?? '');
      final ml = double.tryParse(sp.first('pgMar')?.at('left') ?? '');
      final mr = double.tryParse(sp.first('pgMar')?.at('right') ?? '');
      if (w != null && w > 2000) doc.pgW = w / 20;
      if (ml != null) doc.mL = ml / 20;
      if (mr != null) doc.mR = mr / 20;
    }
    return doc;
  }

  void _addBlocks(_N cont, List<_Block> out, bool inCell) {
    for (final x in cont.c) {
      if (x.t == 'p') {
        final p = _para(x, inCell);
        p.owner = out;
        out.add(p);
      } else if (x.t == 'tbl') {
        out.add(_tbl(x));
      } else if (x.t == 'sdt') {
        final sc = x.first('sdtContent');
        if (sc != null) _addBlocks(sc, out, inCell);
      } else if (x.t == 'customXml') {
        _addBlocks(x, out, inCell);
      }
    }
  }

  int _hlevel(String? sid) {
    if (sid == null) return 0;
    final key = sid.toLowerCase();
    final nm1 = (st.m[sid]?.name ?? '').toLowerCase();
    if (key == 'title' || nm1 == 'title') return 1;
    final m = RegExp(r'heading\s*(\d)').firstMatch(key) ?? RegExp(r'heading\s*(\d)').firstMatch(nm1);
    if (m == null) return 0;
    return int.parse(m.group(1)!).clamp(1, 9).toInt();
  }

  void _headingFallback(String? sid, _Rpr cr) {
    final lv = _hlevel(sid);
    if (lv == 0) return;
    final key = (sid ?? '').toLowerCase();
    final isTitle = key == 'title' || (st.m[sid]?.name ?? '').toLowerCase() == 'title';
    const sizes = <double>[20, 16, 14, 12, 11, 11, 11, 11, 11, 11];
    cr.sz ??= isTitle ? 26.0 : sizes[lv.clamp(0, 9).toInt()];
    cr.b ??= true;
  }

  _Rpr refmt(_Rpr base, String raw, String? link) {
    final f = base.copy();
    if (raw.isNotEmpty) {
      final rp = _parseXml(raw).first('rPr');
      final rs = rp?.first('rStyle')?.at('val');
      if (rs != null) f.merge(st.chainR(rs));
      f.merge(_rpr(rp));
    }
    if (link != null) {
      f.color ??= const Color(0xFF0563C1);
      f.u ??= true;
    }
    return f;
  }

  /// Paragraf stilini degistirir (Normal, Baslik 1...). Numarali paragraflarin girintisi korunur.
  void restyle(_Para p, String? sid) {
    final eff = _Ppr()
      ..merge(st.defP)
      ..merge(st.chainP(sid))
      ..merge(p.direct);
    if (p.label != null) {
      eff.left = p.eff.left;
      eff.first = null;
    }
    final cr = st.chainR(sid).copy();
    _headingFallback(sid, cr);
    final base = st.defR.copy()..merge(cr);
    p.eff = eff;
    p.base = base;
    p.sid = sid;
    p.hl = _hlevel(sid);
    for (var i = 0; i < p.segs.length; i++) {
      final s = p.segs[i];
      if (s.img != null || s.text.isEmpty) continue;
      p.segs[i] = s.cp(s.text, r: refmt(base, s.rpr, s.link));
    }
    p.firstFmt = base;
    for (final s in p.segs) {
      if (s.text.isNotEmpty) {
        p.firstFmt = s.r;
        break;
      }
    }
  }

  _Para _para(_N p, bool inCell) {
    final para = _Para();
    para.node = p;
    para.inCell = inCell;
    final ppr = p.first('pPr');
    final dp = _ppr(ppr);
    final sid = ppr?.first('pStyle')?.at('val') ?? st.defPara;
    final eff = _Ppr()
      ..merge(st.defP)
      ..merge(st.chainP(sid))
      ..merge(dp);
    final cr = st.chainR(sid).copy();
    _headingFallback(sid, cr);
    final base = st.defR.copy()..merge(cr);
    if (eff.numId != null && eff.numId != '0') {
      final lvl = (eff.ilvl ?? 0).clamp(0, 8).toInt();
      final lab = nm.label(eff.numId!, lvl);
      final d = nm.lvl(eff.numId!, lvl);
      if (lab != null && lab.isNotEmpty) {
        para.label = lab;
        eff.left = dp.left ?? d?.left ?? eff.left ?? 36.0 * (lvl + 1);
        final f = dp.first;
        para.hang = (f != null && f < 0) ? -f : (d?.hang ?? 18.0);
        eff.first = null;
      }
    }
    para.eff = eff;
    para.direct = dp;
    para.base = base;
    para.sid = sid;
    para.hl = _hlevel(sid);
    _runs(p, base, para.segs, para, null);
    final sb = StringBuffer();
    for (final s in para.segs) {
      sb.write(s.text);
    }
    para.text = sb.toString();
    para.firstFmt = base;
    for (final s in para.segs) {
      if (s.text.isNotEmpty) {
        para.firstFmt = s.r;
        para.firstRpr = s.rpr;
        break;
      }
    }
    return para;
  }

  void _runs(_N parent, _Rpr base, List<_Seg> out, _Para para, String? link, [int mark = 0]) {
    for (final x in parent.c) {
      switch (x.t) {
        case 'r':
          _run(x, base, out, para, link, mark);
          break;
        case 'hyperlink':
          {
            final id = x.at('id');
            String? l = id != null ? rels[id] : null;
            l ??= x.at('anchor');
            _runs(x, base, out, para, l ?? '', mark);
            break;
          }
        case 'ins':
        case 'moveTo':
          _runs(x, base, out, para, link, 1);
          break;
        case 'del':
        case 'moveFrom':
          _runs(x, base, out, para, link, 2);
          break;
        case 'smartTag':
        case 'fldSimple':
        case 'customXml':
          _runs(x, base, out, para, link, mark);
          break;
        case 'sdt':
          {
            final sc = x.first('sdtContent');
            if (sc != null) _runs(sc, base, out, para, link, mark);
            break;
          }
        default:
          break;
      }
    }
  }

  void _run(_N r, _Rpr base, List<_Seg> out, _Para para, String? link, int mark) {
    final rp = r.first('rPr');
    final rawRpr = rp == null ? '' : xml.substring(rp.s, rp.e);
    final fmt = base.copy();
    final rs = rp?.first('rStyle')?.at('val');
    if (rs != null) fmt.merge(st.chainR(rs));
    fmt.merge(_rpr(rp));
    if (link != null) {
      fmt.color ??= const Color(0xFF0563C1);
      fmt.u ??= true;
    }
    final buf = StringBuffer();
    void flush() {
      if (buf.isNotEmpty) {
        out.add(_Seg(buf.toString(), fmt, rpr: rawRpr, mark: mark, link: link));
        if (mark != 0) para.hasTrack = true;
        buf.clear();
      }
    }

    void handle(_N y) {
      switch (y.t) {
        case 't':
        case 'delText':
          buf.write(y.tx);
          break;
        case 'tab':
          buf.write(_em2);
          break;
        case 'br':
        case 'cr':
          buf.write('\n');
          break;
        case 'noBreakHyphen':
          buf.write('-');
          break;
        case 'commentReference':
          {
            flush();
            final id = y.at('id');
            if (id != null) out.add(_Seg('', fmt, cid: id));
            break;
          }
        case 'drawing':
        case 'pict':
        case 'object':
          flush();
          _imgs(y, fmt, out, para);
          break;
        case 'AlternateContent':
          {
            final ch = y.first('Choice') ?? y.first('Fallback');
            if (ch != null) {
              for (final z in ch.c) {
                handle(z);
              }
            }
            break;
          }
        default:
          break;
      }
    }

    for (final y in r.c) {
      handle(y);
    }
    flush();
  }

  void _findAll(_N n, String name, List<_N> out) {
    for (final x in n.c) {
      if (x.t == name) {
        out.add(x);
      } else {
        _findAll(x, name, out);
      }
    }
  }

  void _imgs(_N y, _Rpr fmt, List<_Seg> out, _Para para) {
    var w = 0.0, h = 0.0;
    final ext = y.deep('extent');
    if (ext != null) {
      w = (double.tryParse(ext.at('cx') ?? '') ?? 0) / 12700;
      h = (double.tryParse(ext.at('cy') ?? '') ?? 0) / 12700;
    } else {
      final style = y.deep('shape')?.at('style');
      if (style != null) {
        final mw = RegExp(r'width:([\d.]+)pt').firstMatch(style);
        final mh = RegExp(r'height:([\d.]+)pt').firstMatch(style);
        if (mw != null) w = double.tryParse(mw.group(1)!) ?? 0;
        if (mh != null) h = double.tryParse(mh.group(1)!) ?? 0;
      }
    }
    void visit(_N x) {
      if (x.t == 'txbxContent') return;
      String? id;
      if (x.t == 'blip') id = x.at('embed');
      if (x.t == 'imagedata') id = x.at('id');
      if (id != null) {
        final img = _loadImg(id, w, h);
        if (img != null) {
          out.add(_Seg('', fmt, img: img));
          para.hasImg = true;
        }
      }
      for (final z in x.c) {
        visit(z);
      }
    }

    visit(y);
    final tbs = <_N>[];
    _findAll(y, 'txbxContent', tbs);
    for (final tb in tbs) {
      _addBlocks(tb, para.extra, false);
    }
  }

  _Img? _loadImg(String id, double w, double h) {
    var t = rels[id];
    if (t == null) return null;
    if (t.startsWith('/')) {
      t = t.substring(1);
    } else if (!t.startsWith('word/')) {
      t = 'word/$t';
    }
    t = t.replaceAll('word/../', '');
    final l = t.toLowerCase();
    if (!(l.endsWith('.png') || l.endsWith('.jpg') || l.endsWith('.jpeg') || l.endsWith('.gif') || l.endsWith('.bmp') || l.endsWith('.webp'))) {
      return null;
    }
    final b = files[t];
    if (b == null) return null;
    return _Img(b, w > 0 ? w : 200, h);
  }

  _Tbl _tbl(_N t) {
    final tbl = _Tbl();
    final pr = t.first('tblPr');
    final bd = pr?.first('tblBorders');
    if (bd != null) {
      tbl.bordered = _hasBorder(bd);
      tbl.color = _bdColor(bd);
    } else {
      tbl.bordered = st.tblBordered(pr?.first('tblStyle')?.at('val'));
    }
    final grid = <double>[];
    final tg = t.first('tblGrid');
    if (tg != null) {
      for (final g in tg.all('gridCol')) {
        grid.add((double.tryParse(g.at('w') ?? '') ?? 0) / 20);
      }
    }
    for (final tr in t.all('tr')) {
      final row = _Row();
      var gi = 0;
      for (final tc in tr.all('tc')) {
        final pr2 = tc.first('tcPr');
        final cell = _Cell();
        cell.span = int.tryParse(pr2?.first('gridSpan')?.at('val') ?? '') ?? 1;
        final vm = pr2?.first('vMerge');
        if (vm != null) cell.vm = vm.at('val') ?? 'continue';
        cell.fill = _hex(pr2?.first('shd')?.at('fill'));
        double? w;
        final tw = pr2?.first('tcW');
        if (tw != null && (tw.at('type') == null || tw.at('type') == 'dxa')) {
          final v = (double.tryParse(tw.at('w') ?? '') ?? 0) / 20;
          if (v > 0) w = v;
        }
        if (w == null) {
          var sum = 0.0;
          for (var k = gi; k < gi + cell.span && k < grid.length; k++) {
            sum += grid[k];
          }
          w = sum > 0 ? sum : 80.0;
        }
        cell.w = w;
        gi += cell.span;
        final tcb = pr2?.first('tcBorders');
        if (tcb != null) cell.bordered = _hasBorder(tcb);
        _addBlocks(tc, cell.blocks, true);
        row.cells.add(cell);
      }
      tbl.rows.add(row);
    }
    return tbl;
  }
}
