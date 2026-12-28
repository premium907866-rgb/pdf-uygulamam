import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_theme.dart';
import 'color_palette.dart';

// Sayfa ustunde yazi yazma: ayri pencere acilmaz, yazi konulacagi yerde yazilir.
class InlineText {
  final int pn;
  final Rect page; // sayfanin ekrandaki yeri (okuyucu koordinati)
  Rect rect; // sayfaya gore 0..1
  Color color;
  double fs; // sayfa yuksekligine oran
  final bool cover;
  String font;
  final String initial;
  final Object? original; // duzenlenen eski yazi
  final double initialFs;
  final Color initialColor;
  Color bg; // altini kapatan zemin rengi
  double lh; // satir araligi (yazi boyutunun kati)
  int al; // hizalama: 0 sol 1 orta 2 sag
  double wrapW; // paragraf genisligi (sayfaya oran); 0 = sarma yok
  Offset shift; // yazinin kapatilan yere gore kaymasi (sayfaya oran)
  final String initialFont;
  final TextEditingController ctrl;
  final FocusNode focus = FocusNode();

  InlineText({
    required this.pn,
    required this.page,
    required this.rect,
    required this.color,
    required this.fs,
    required this.cover,
    required this.font,
    this.initial = '',
    this.original,
    this.bg = const Color(0xFFFFFFFF),
    this.lh = 1.15,
    this.al = 0,
    this.wrapW = 0,
    this.shift = Offset.zero,
  })  : initialFs = fs,
        initialColor = color,
        initialFont = font,
        ctrl = TextEditingController(text: initial);

  int get family {
    final n = font.toLowerCase();
    if (n.contains('courier') || n.contains('mono')) return 2;
    if (n.contains('sans') || n.contains('arial') || n.contains('helvet')) return 0;
    if (const ['times', 'serif', 'georgia', 'garamond', 'cambria', 'minion', 'palatino', 'book'].any(n.contains)) return 1;
    return 0;
  }

  bool get bold => font.toLowerCase().contains('bold');
  bool get italic => font.toLowerCase().contains('italic') || font.toLowerCase().contains('oblique');

  void setStyle({int? fam, bool? b, bool? i}) {
    final f = fam ?? family;
    final nb = b ?? bold;
    final ni = i ?? italic;
    font = '${f == 1 ? 'Times' : (f == 2 ? 'Courier' : 'Helvetica')}${nb ? '-Bold' : ''}${ni ? '-Italic' : ''}';
  }

  static final RegExp _mark = RegExp(r'^(• |☐ |☑ |\d+\. )');

  // tur: 0 madde, 1 numarali, 2 onay kutusu
  void toggleList(int type) {
    final lines = ctrl.text.split('\n');
    var out = <String>[];
    if (type == 2 && lines.every((l) => l.startsWith('☐ ') || l.startsWith('☑ '))) {
      // Imlecin satirini isaretle / isareti kaldir.
      final at = ctrl.selection.baseOffset < 0 ? ctrl.text.length : ctrl.selection.baseOffset;
      final row = '\n'.allMatches(ctrl.text.substring(0, at)).length;
      for (var i = 0; i < lines.length; i++) {
        final l = lines[i];
        out.add(i != row ? l : (l.startsWith('☐ ') ? '☑ ' : '☐ ') + l.substring(2));
      }
    } else {
      final has = lines.every((l) => type == 0 ? l.startsWith('• ') : (type == 1 && RegExp(r'^\d+\. ').hasMatch(l)));
      for (var i = 0; i < lines.length; i++) {
        final bare = lines[i].replaceFirst(_mark, '');
        out.add(has ? bare : '${type == 0 ? '• ' : (type == 1 ? '${i + 1}. ' : '☐ ')}$bare');
      }
    }
    final t = out.join('\n');
    ctrl.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }

  // Yeni satirda listeyi surdurur; bos maddede Enter listeyi bitirir.
  static TextEditingValue continueList(TextEditingValue old, TextEditingValue v) {
    final at = v.selection.baseOffset;
    if (v.text.length != old.text.length + 1 || at < 1 || at > v.text.length || v.text[at - 1] != '\n') return v;
    final head = v.text.substring(0, at - 1);
    final start = head.lastIndexOf('\n') + 1;
    final line = head.substring(start);
    final m = _mark.firstMatch(line)?.group(0);
    if (m == null) return v;
    if (line == m) {
      final t = v.text.substring(0, start) + v.text.substring(at);
      return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: start));
    }
    final n = int.tryParse(m.split('.').first);
    final next = n != null ? '${n + 1}. ' : (m == '• ' ? '• ' : '☐ ');
    final t = v.text.substring(0, at) + next + v.text.substring(at);
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: at + next.length));
  }

  TextStyle style() => TextStyle(
        color: color,
        fontSize: fs * page.height,
        height: lh,
        fontFamily: family == 1 ? 'serif' : (family == 2 ? 'monospace' : null),
        fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        fontStyle: italic ? FontStyle.italic : FontStyle.normal,
      );

  double get maxWidth => cover
      ? math.max(10.0, page.width * (wrapW > 0 ? math.min(wrapW * 1.02, 1 - rect.left - shift.dx) : 1 - rect.left - shift.dx))
      : math.max(10.0, page.width * rect.width);

  TextAlign get align => al == 1 ? TextAlign.center : (al == 2 ? TextAlign.right : TextAlign.left);

  // Ortali/saga yasli yazida kutu, asil blok ile en uzun satirdan genis olanidir.
  double get boxWidth {
    if (al == 0 || wrapW > 0) return maxWidth;
    final tp = TextPainter(text: TextSpan(text: ctrl.text, style: style()), textDirection: TextDirection.ltr)..layout();
    return math.min(page.width, math.max(rect.width * page.width, tp.maxIntrinsicWidth.ceilToDouble() + 1));
  }

  // Kutunun sayfa icindeki sol kenari (ekran birimi, kayma haric).
  double boxLeft(double w) => al == 0
      ? rect.left * page.width
      : (al == 1 ? rect.center.dx * page.width - w / 2 : rect.right * page.width - w);

  // Paragrafta ekrandaki satir kirilimlari metne yazilir; kayit ayni gorunur.
  String wrapped(String t) {
    if (wrapW <= 0 || t.isEmpty) return t;
    final tp = TextPainter(text: TextSpan(text: t, style: style()), textDirection: TextDirection.ltr)..layout(maxWidth: maxWidth);
    final out = <String>[];
    var off = 0;
    while (off < t.length) {
      final line = tp.getLineBoundary(TextPosition(offset: off));
      var end = math.max(line.end, off);
      out.add(t.substring(off, end).trimRight());
      if (end < t.length && t[end] == '\n') {
        end++;
      } else {
        while (end < t.length && t[end] == ' ') {
          end++;
        }
      }
      off = end > off ? end : off + 1;
    }
    return out.join('\n');
  }

  // Yazinin kapladigi yukseklik (sayfaya oran).
  double textHeight(String text) {
    final tp = TextPainter(
      text: TextSpan(text: text.isEmpty ? ' ' : text, style: style()),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth);
    return tp.height / page.height;
  }

  void dispose() {
    ctrl.dispose();
    focus.dispose();
  }
}

const double _kBarH = 104;

// Okuyucunun ustune yerlesen katman: yazi kutusu, tasima/genislik tutamaci ve bicim cubugu.
class InlineTextLayer extends StatelessWidget {
  final InlineText ed;
  final Size area; // okuyucu alani
  final double keyboard; // alanin altinda klavyenin kapladigi yukseklik
  final double lift;
  final VoidCallback onChanged;
  final VoidCallback onDone;
  final VoidCallback onDelete;

  const InlineTextLayer({
    super.key,
    required this.ed,
    required this.area,
    required this.keyboard,
    required this.lift,
    required this.onChanged,
    required this.onDone,
    required this.onDelete,
  });

  // Yazi klavyenin altinda kalacaksa sayfa bu kadar yukari alinir.
  static double liftFor(InlineText e, Size area, double keyboard) {
    final bottom = e.page.top + (e.rect.top + e.shift.dy + math.max(e.rect.height, e.textHeight(e.ctrl.text))) * e.page.height;
    return math.max(0.0, bottom + 12 - (area.height - keyboard - _kBarH));
  }

  void _size(double k) {
    ed.fs = (ed.fs * k).clamp(0.006, 0.12).toDouble();
    onChanged();
  }

  Widget _btn(Widget child, VoidCallback onTap, {bool on = false, String? tip}) => Semantics(
        label: tip,
        button: true,
        child: InkWell(
          canRequestFocus: false,
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? const Color(0x333F6BFF) : null,
              borderRadius: BorderRadius.circular(10),
            ),
            child: child,
          ),
        ),
      );

  Widget _dot(Color c) => _btn(
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: c,
            shape: BoxShape.circle,
            border: Border.all(
              color: ed.color == c ? const Color(0xFF3F6BFF) : Colors.grey,
              width: ed.color == c ? 3 : 1,
            ),
          ),
        ),
        () {
          ed.color = c;
          onChanged();
        },
      );

  Widget _bar(BuildContext context) {
    final ink = AppTheme.text(context);
    Text t(String s, {FontWeight? w, FontStyle? st}) =>
        Text(s, style: TextStyle(color: ink, fontSize: 16, fontWeight: w, fontStyle: st));
    const famNames = ['Düz', 'Serif', 'Mono'];
    return TextFieldTapRegion(
      child: Material(
        color: AppTheme.fill(context),
        elevation: 8,
        child: SizedBox(
          height: _kBarH,
          child: Column(
            children: [
              SizedBox(
                height: 52,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  children: [
                    _btn(t('A−'), () => _size(1 / 1.12), tip: 'Küçült'),
                    _btn(t('A+'), () => _size(1.12), tip: 'Büyüt'),
                    _btn(t('B', w: FontWeight.bold), () {
                      ed.setStyle(b: !ed.bold);
                      onChanged();
                    }, on: ed.bold, tip: 'Kalın'),
                    _btn(t('I', st: FontStyle.italic), () {
                      ed.setStyle(i: !ed.italic);
                      onChanged();
                    }, on: ed.italic, tip: 'İtalik'),
                    InkWell(
                      canRequestFocus: false,
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        ed.setStyle(fam: (ed.family + 1) % 3);
                        onChanged();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Center(child: t(famNames[ed.family])),
                      ),
                    ),
                    for (final l in const [(Icons.format_list_bulleted, 'Madde'), (Icons.format_list_numbered, 'Numaralı'), (Icons.check_box_outlined, 'Onay kutusu')].indexed)
                      _btn(Icon(l.$2.$1, color: ink), () {
                        ed.toggleList(l.$1);
                        onChanged();
                      }, tip: l.$2.$2),
                    if (ed.cover)
                      _btn(Icon(ed.al == 1 ? Icons.format_align_center : (ed.al == 2 ? Icons.format_align_right : Icons.format_align_left), color: ink), () {
                        ed.al = (ed.al + 1) % 3;
                        onChanged();
                      }, tip: 'Hizalama'),
                    _btn(Icon(Icons.delete_outline, color: ink), onDelete, tip: 'Sil'),
                    _btn(const Icon(Icons.check_rounded, color: Color(0xFF1E8E4E)), onDone, tip: 'Bitti'),
                  ],
                ),
              ),
              SizedBox(
                height: 52,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  children: [
                    for (final c in const [
                      Color(0xFF111111),
                      Color(0xFFFFFFFF),
                      Color(0xFFE53935),
                      Color(0xFFFB8C00),
                      Color(0xFF43A047),
                      Color(0xFF1E88E5),
                      Color(0xFF8E24AA),
                    ])
                      _dot(c),
                    _btn(Icon(Icons.palette_outlined, color: ink), () async {
                      final c = await showColorPalette(context, ed.color);
                      if (c != null) {
                        ed.color = c;
                        onChanged();
                      }
                      ed.focus.requestFocus();
                    }, tip: 'Tüm renkler'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _handle(IconData icon, void Function(Offset) onDrag) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanUpdate: (d) => onDrag(d.delta),
        child: SizedBox(
          width: 36,
          height: 36,
          child: Center(
            child: Container(
              width: 26,
              height: 26,
              decoration: const BoxDecoration(color: Color(0xFF3F6BFF), shape: BoxShape.circle),
              child: Icon(icon, size: 16, color: Colors.white),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = ed.page;
    final left = p.left + ed.rect.left * p.width;
    final top = p.top + ed.rect.top * p.height - lift;
    final w = ed.boxWidth;
    final tx = p.left + ed.boxLeft(w) + ed.shift.dx * p.width;
    final minH = ed.rect.height * p.height;
    return Stack(
      children: [
        if (ed.cover)
          Positioned(
            left: left,
            top: top,
            width: ed.rect.width * p.width,
            height: minH,
            child: IgnorePointer(child: ColoredBox(color: ed.bg)),
          ),
        Positioned(
          left: tx,
          top: top + ed.shift.dy * p.height,
          // Imlec payi: satir kirilimi kaydedilen yaziyla ayni kalsin.
          width: w + 3,
          child: Container(
            foregroundDecoration: BoxDecoration(border: Border.all(color: const Color(0xFF3F6BFF), width: 1)),
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
              child: TextField(
                controller: ed.ctrl,
                inputFormatters: [TextInputFormatter.withFunction(InlineText.continueList)],
                focusNode: ed.focus,
                autofocus: true,
                maxLines: null,
                textAlign: ed.align,
                keyboardType: TextInputType.multiline,
                textCapitalization: TextCapitalization.sentences,
                cursorColor: const Color(0xFF3F6BFF),
                cursorWidth: 2,
                style: ed.style(),
                strutStyle: StrutStyle.disabled,
                decoration: const InputDecoration(
                  isCollapsed: true,
                  filled: false,
                  contentPadding: EdgeInsets.zero,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
                onChanged: (_) => onChanged(),
              ),
            ),
          ),
        ),
        if (ed.cover)
          Positioned(
            left: left + ed.shift.dx * p.width - 18,
            top: top + ed.shift.dy * p.height - 38,
            // Duzeltilen yazi tasinir; eski yerin kapatmasi yerinde kalir.
            child: _handle(Icons.open_with, (d) {
              final x = (ed.rect.left + ed.shift.dx + d.dx / p.width).clamp(0.0, 0.95).toDouble();
              final y = (ed.rect.top + ed.shift.dy + d.dy / p.height).clamp(0.0, 0.97).toDouble();
              ed.shift = Offset(x - ed.rect.left, y - ed.rect.top);
              onChanged();
            }),
          ),
        if (!ed.cover) ...[
          Positioned(
            left: left - 18,
            top: top - 38,
            child: _handle(Icons.open_with, (d) {
              final l = (ed.rect.left + d.dx / p.width).clamp(0.0, 0.95).toDouble();
              final t = (ed.rect.top + d.dy / p.height).clamp(0.0, 0.97).toDouble();
              ed.rect = Rect.fromLTWH(l, t, math.min(ed.rect.width, 1 - l), ed.rect.height);
              onChanged();
            }),
          ),
          Positioned(
            left: math.min(left + w - 18, area.width - 36),
            top: top - 38,
            child: _handle(Icons.swap_horiz, (d) {
              final nw = (ed.rect.width + d.dx / p.width).clamp(0.08, 1 - ed.rect.left).toDouble();
              ed.rect = Rect.fromLTWH(ed.rect.left, ed.rect.top, nw, ed.rect.height);
              onChanged();
            }),
          ),
        ],
        Positioned(left: 0, right: 0, bottom: keyboard, child: _bar(context)),
      ],
    );
  }
}
