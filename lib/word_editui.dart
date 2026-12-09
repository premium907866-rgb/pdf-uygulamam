part of 'word_view.dart';

// Paragraf duzenleme: metin farki, bicimlendirme, stil, hizalama, ekleme, silme.

extension _WordEdit on _WordViewScreenState {
  bool _canEdit(_Para p) => !p.hasImg && !p.hasTrack;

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
      final nr = s.r.copy();
      _applyOp(nr, op);
      out.add(s.cp(s.text.substring(i0, i1), r: nr, rpr: _modRpr(s.rpr, op)));
      if (i1 < s.text.length) out.add(s.cp(s.text.substring(i1)));
    }
    p.segs = out;
    _refreshFirst(p);
    _commit(p);
  }

  void _alignPara(_Para p, String jc) {
    final raw = _rawOf(p);
    p.raw = _Raw(raw.start, _modPpr(raw.ppr, jc: jc));
    final short = jc == 'both' ? 'j' : (jc == 'center' ? 'c' : (jc == 'right' ? 'r' : 'l'));
    p.direct.jc = short;
    p.eff.jc = short;
    _commit(p);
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
    final nr = _Raw('<w:p>', raw.ppr);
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
    return np;
  }

  void _deletePara(_Para p) {
    final canRemove = p.owner.length > 1 && !(p.inCell && identical(p.owner.last, p));
    if (!canRemove) {
      _setText(p, '');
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
  }

  Widget _tbBtn(IconData ic, String tip, VoidCallback f) {
    return IconButton(
      icon: Icon(ic, size: 20),
      tooltip: tip,
      visualDensity: VisualDensity.compact,
      onPressed: f,
    );
  }

  Future<void> _editPara(_Para p) async {
    if (p.hasImg) {
      _snack('Resim içeren paragraf düzenlenemez.');
      return;
    }
    if (p.hasTrack) {
      _snack('İzlenen değişiklik içeren paragraf düzenlenemez.');
      return;
    }
    final ctl = TextEditingController(text: p.text.replaceAll(_em2, '\t'));
    int adj(int i) {
      final t = ctl.text;
      final k = math.min(i, t.length);
      var n = 0;
      for (var x = 0; x < k; x++) {
        if (t.codeUnitAt(x) == 9) n++;
      }
      return i + n;
    }

    void fmt(_FmtOp Function(_Rpr cur) mk) {
      _setText(p, ctl.text);
      final sel = ctl.selection;
      var a = 0;
      var b = 0;
      if (sel.isValid && !sel.isCollapsed) {
        a = adj(sel.start);
        b = adj(sel.end);
      }
      _fmtRange(p, a, b, mk(_rprAt(p, a)));
      setState(() {});
    }

    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Paragrafı düzenle'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _tbBtn(Icons.format_bold_rounded, 'Kalın', () => fmt((c) => _FmtOp()..b = !(c.b == true))),
                      _tbBtn(Icons.format_italic_rounded, 'İtalik', () => fmt((c) => _FmtOp()..i = !(c.i == true))),
                      _tbBtn(Icons.format_underlined_rounded, 'Altı çizili', () => fmt((c) => _FmtOp()..u = !(c.u == true))),
                      _tbBtn(Icons.strikethrough_s_rounded, 'Üzeri çizili', () => fmt((c) => _FmtOp()..strike = !(c.strike == true))),
                      PopupMenuButton<int>(
                        icon: const Icon(Icons.format_color_text_rounded, size: 20),
                        tooltip: 'Yazı rengi',
                        onSelected: (i) => fmt((c) => i < 0
                            ? (_FmtOp()..clearColor = true)
                            : (_FmtOp()..color = _palette[i].toARGB32() & 0xFFFFFF)),
                        itemBuilder: (_) => [
                          const PopupMenuItem<int>(value: -1, child: Text('Otomatik')),
                          for (var i = 0; i < _palette.length; i++)
                            PopupMenuItem<int>(
                              value: i,
                              child: Row(children: [
                                Container(width: 16, height: 16, decoration: BoxDecoration(color: _palette[i], shape: BoxShape.circle)),
                                const SizedBox(width: 8),
                                Text(_paletteNames[i]),
                              ]),
                            ),
                        ],
                      ),
                      PopupMenuButton<int>(
                        icon: const Icon(Icons.border_color_rounded, size: 20),
                        tooltip: 'Vurgu',
                        onSelected: (i) => fmt((c) => i < 0
                            ? (_FmtOp()..clearHl = true)
                            : (_FmtOp()..hl = _hlPick[i])),
                        itemBuilder: (_) => [
                          const PopupMenuItem<int>(value: -1, child: Text('Vurguyu kaldır')),
                          for (var i = 0; i < _hlPick.length; i++)
                            PopupMenuItem<int>(
                              value: i,
                              child: Row(children: [
                                Container(width: 16, height: 16, decoration: BoxDecoration(color: _hlNames[_hlPick[i]], shape: BoxShape.circle)),
                                const SizedBox(width: 8),
                                Text(_hlLabels[i]),
                              ]),
                            ),
                        ],
                      ),
                      _tbBtn(Icons.text_decrease_rounded, 'Yazıyı küçült',
                          () => fmt((c) => _FmtOp()..sz = ((c.sz ?? p.base.sz ?? 11.0) - 1).clamp(6.0, 72.0).toDouble())),
                      _tbBtn(Icons.text_increase_rounded, 'Yazıyı büyüt',
                          () => fmt((c) => _FmtOp()..sz = ((c.sz ?? p.base.sz ?? 11.0) + 1).clamp(6.0, 72.0).toDouble())),
                      _tbBtn(Icons.format_align_left_rounded, 'Sola', () {
                        _alignPara(p, 'left');
                        setState(() {});
                      }),
                      _tbBtn(Icons.format_align_center_rounded, 'Ortala', () {
                        _alignPara(p, 'center');
                        setState(() {});
                      }),
                      _tbBtn(Icons.format_align_right_rounded, 'Sağa', () {
                        _alignPara(p, 'right');
                        setState(() {});
                      }),
                      _tbBtn(Icons.format_align_justify_rounded, 'İki yana', () {
                        _alignPara(p, 'both');
                        setState(() {});
                      }),
                      PopupMenuButton<int>(
                        icon: const Icon(Icons.title_rounded, size: 20),
                        tooltip: 'Stil',
                        onSelected: (k) {
                          _stylePara(p, k);
                          setState(() {});
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem<int>(value: 0, child: Text('Normal')),
                          PopupMenuItem<int>(value: 1, child: Text('Başlık 1')),
                          PopupMenuItem<int>(value: 2, child: Text('Başlık 2')),
                          PopupMenuItem<int>(value: 3, child: Text('Başlık 3')),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: ctl,
                  autofocus: true,
                  minLines: 3,
                  maxLines: 10,
                  keyboardType: TextInputType.multiline,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'del'), child: const Text('Sil')),
          TextButton(onPressed: () => Navigator.pop(ctx, 'add'), child: const Text('Altına ekle')),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'ok'), child: const Text('Tamam')),
        ],
      ),
    );
    if (!mounted || r == null) return;
    if (r == 'ok') {
      _setText(p, ctl.text);
    } else if (r == 'del') {
      _deletePara(p);
    } else if (r == 'add') {
      _setText(p, ctl.text);
      final np = _insertAfter(p);
      setState(() {});
      if (_finding) _doFind(_findC.text);
      await _editPara(np);
      return;
    }
    if (_finding) {
      _doFind(_findC.text);
    } else {
      setState(() {});
    }
  }
}
