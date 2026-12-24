part of 'word_view.dart';

// Bicim islemleri: run (<w:rPr>) ve paragraf (<w:pPr>) XML'ini Word'un
// bekledigi eleman sirasiyla yeniden uretir.

class _FmtOp {
  bool? b, i, u, strike;
  int? color; // RRGGBB
  double? sz; // pt
  String? hl; // Word vurgu adi
  String? font;
  int? va; // 1 ust, -1 alt simge, 0 normal
  bool clearColor = false, clearHl = false, clearAll = false;
}

const List<String> _rprOrder = <String>[
  'rStyle', 'rFonts', 'b', 'bCs', 'i', 'iCs', 'caps', 'smallCaps', 'strike', 'dstrike',
  'outline', 'shadow', 'emboss', 'imprint', 'noProof', 'snapToGrid', 'vanish', 'webHidden',
  'color', 'spacing', 'w', 'kern', 'position', 'sz', 'szCs', 'highlight', 'u', 'effect',
  'bdr', 'shd', 'fitText', 'vertAlign', 'rtl', 'cs', 'em', 'lang', 'eastAsianLayout',
  'specVanish', 'oMath',
];

const List<String> _pprOrder = <String>[
  'pStyle', 'keepNext', 'keepLines', 'pageBreakBefore', 'framePr', 'widowControl', 'numPr',
  'suppressLineNumbers', 'pBdr', 'shd', 'tabs', 'suppressAutoHyphens', 'kinsoku', 'wordWrap',
  'overflowPunct', 'topLinePunct', 'autoSpaceDE', 'autoSpaceDN', 'bidi', 'adjustRightInd',
  'snapToGrid', 'spacing', 'ind', 'contextualSpacing', 'mirrorIndents', 'suppressOverlap',
  'jc', 'textDirection', 'textAlignment', 'textboxTightWrap', 'outlineLvl', 'divId',
  'cnfStyle', 'rPr', 'sectPr', 'pPrChange',
];

String _modTags(String raw, String wrap, List<String> order, Map<String, String?> set) {
  final kids = <String, String>{};
  final extra = <String>[];
  if (raw.isNotEmpty) {
    final n = _parseXml(raw).first(wrap);
    if (n != null) {
      for (final x in n.c) {
        final r = raw.substring(x.s, x.e);
        if (order.contains(x.t)) {
          kids[x.t] = r;
        } else {
          extra.add(r);
        }
      }
    }
  }
  set.forEach((k, v) {
    if (v == null) {
      kids.remove(k);
    } else {
      kids[k] = v;
    }
  });
  final b = StringBuffer();
  for (final k in order) {
    final v = kids[k];
    if (v != null) b.write(v);
  }
  for (final e in extra) {
    b.write(e);
  }
  if (b.isEmpty) return '';
  return '<w:$wrap>$b</w:$wrap>';
}

String _hex6(int c) => (c & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();

String _modRpr(String raw, _FmtOp op) {
  final m = <String, String?>{};
  if (op.clearAll) {
    for (final k in _rprOrder) {
      if (k != 'rStyle' && k != 'lang') m[k] = null;
    }
  }
  final f = op.font;
  if (f != null) m['rFonts'] = '<w:rFonts w:ascii="$f" w:hAnsi="$f" w:eastAsia="$f" w:cs="$f"/>';
  final va = op.va;
  if (va != null) {
    m['vertAlign'] = va == 0 ? null : '<w:vertAlign w:val="${va > 0 ? 'superscript' : 'subscript'}"/>';
  }
  final b = op.b;
  if (b != null) {
    m['b'] = b ? '<w:b/>' : '<w:b w:val="0"/>';
    m['bCs'] = b ? '<w:bCs/>' : '<w:bCs w:val="0"/>';
  }
  final i = op.i;
  if (i != null) {
    m['i'] = i ? '<w:i/>' : '<w:i w:val="0"/>';
    m['iCs'] = i ? '<w:iCs/>' : '<w:iCs w:val="0"/>';
  }
  final u = op.u;
  if (u != null) m['u'] = u ? '<w:u w:val="single"/>' : '<w:u w:val="none"/>';
  final st = op.strike;
  if (st != null) m['strike'] = st ? '<w:strike/>' : '<w:strike w:val="0"/>';
  if (op.clearColor) {
    m['color'] = null;
  } else if (op.color != null) {
    m['color'] = '<w:color w:val="${_hex6(op.color!)}"/>';
  }
  final sz = op.sz;
  if (sz != null) {
    final v = (sz * 2).round();
    m['sz'] = '<w:sz w:val="$v"/>';
    m['szCs'] = '<w:szCs w:val="$v"/>';
  }
  if (op.clearHl) {
    m['highlight'] = null;
    m['shd'] = null;
  } else if (op.hl != null) {
    m['highlight'] = '<w:highlight w:val="${op.hl}"/>';
  }
  return _modTags(raw, 'rPr', _rprOrder, m);
}

String _modPpr(String raw, {String? jc, String? style}) {
  final m = <String, String?>{};
  if (jc != null) m['jc'] = '<w:jc w:val="$jc"/>';
  if (style != null) m['pStyle'] = '<w:pStyle w:val="${_esc(style)}"/>';
  return _modTags(raw, 'pPr', _pprOrder, m);
}

void _applyOp(_Rpr r, _FmtOp op) {
  if (op.b != null) r.b = op.b;
  if (op.i != null) r.i = op.i;
  if (op.u != null) r.u = op.u;
  if (op.strike != null) r.strike = op.strike;
  if (op.clearColor) {
    r.color = null;
  } else if (op.color != null) {
    r.color = Color(0xFF000000 | op.color!);
  }
  if (op.sz != null) r.sz = op.sz;
  if (op.font != null) r.font = op.font;
  if (op.va != null) r.va = op.va;
  if (op.clearHl) {
    r.hl = null;
  } else if (op.hl != null) {
    r.hl = _hlNames[op.hl!];
  }
}

const List<String> _fonts = <String>['Calibri', 'Arial', 'Times New Roman', 'Cambria', 'Georgia', 'Courier New'];
