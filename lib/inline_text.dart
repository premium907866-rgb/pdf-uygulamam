import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_theme.dart';
import 'color_palette.dart';
import 'resume_store.dart';

// Yazi tipi adindaki alti cizili / ustu cizili isaretlerini cizgiye cevirir.
TextDecoration txtDeco(String font) {
  final n = font.toLowerCase();
  return TextDecoration.combine([
    if (n.contains('-underline')) TextDecoration.underline,
    if (n.contains('-strike')) TextDecoration.lineThrough,
  ]);
}

// Kayitli yazi stili (Stil 1-3 ve son kullanilan).
class TxtStyle {
  final int color;
  final double pt; // punto
  final String font;
  final int al;
  final double lh;
  final int fill;
  final double bwPt;
  const TxtStyle(this.color, this.pt, this.font, this.al, this.lh, this.fill, this.bwPt);

  static const List<TxtStyle> defaults = [
    TxtStyle(0xFF111111, 14, 'Helvetica', 0, 1.15, 0, 0),
    TxtStyle(0xFFE53935, 14, 'Helvetica', 0, 1.15, 0, 0),
    TxtStyle(0xFF111111, 20, 'Helvetica-Bold', 0, 1.15, 0, 0),
  ];
  static final List<TxtStyle> slots = List<TxtStyle>.of(defaults);
  static TxtStyle? last;

  static TxtStyle of(InlineText e) => TxtStyle(e.color.toARGB32(), e.fs * e.ptH, e.font, e.al, e.lh, e.fill, e.bw * e.ptH);

  void apply(InlineText e) {
    e.color = Color(color);
    e.fs = pt / e.ptH;
    e.font = font;
    if (!e.cover) {
      e.al = al;
      e.lh = lh;
      e.fill = fill;
      e.bw = bwPt / e.ptH;
    }
  }

  List<Object> _list() => [color, pt, font, al, lh, fill, bwPt];

  static TxtStyle? _from(Object? v) {
    if (v is! List || v.length != 7) return null;
    try {
      return TxtStyle((v[0] as num).toInt(), (v[1] as num).toDouble(), v[2] as String, (v[3] as num).toInt(),
          (v[4] as num).toDouble(), (v[5] as num).toInt(), (v[6] as num).toDouble());
    } catch (_) {
      return null;
    }
  }

  static Future<void> load() async {
    for (var i = 0; i < slots.length; i++) {
      slots[i] = _from(await ResumeStore.value('txtStyle$i')) ?? defaults[i];
    }
    last = _from(await ResumeStore.value('txtLast'));
  }

  static void saveSlot(int i, TxtStyle s) {
    slots[i] = s;
    ResumeStore.setValue('txtStyle$i', s._list());
  }

  static void saveLast(TxtStyle s) {
    last = s;
    ResumeStore.setValue('txtLast', s._list());
  }
}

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
  bool typing; // false: yazi secili (klavye kapali), tasinir / boyutlanir
  final double ptH; // sayfa yuksekligi (punto)
  int fill; // kutu arka plani (0 = yok)
  double bw; // cerceve kalinligi, sayfa yuksekligine oran (0 = yok)
  int tab = 0; // acik ayar sekmesi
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
    this.typing = true,
    this.ptH = 842,
    this.fill = 0,
    this.bw = 0,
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

  bool get underline => font.toLowerCase().contains('-underline');
  bool get strike => font.toLowerCase().contains('-strike');

  void setStyle({int? fam, bool? b, bool? i, bool? u, bool? s}) {
    final nu = u ?? underline;
    final ns = s ?? strike;
    final f = fam ?? family;
    final nb = b ?? bold;
    final ni = i ?? italic;
    font = '${f == 1 ? 'Times' : (f == 2 ? 'Courier' : 'Helvetica')}${nb ? '-Bold' : ''}${ni ? '-Italic' : ''}${nu ? '-Underline' : ''}${ns ? '-Strike' : ''}';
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
        decoration: txtDeco(font),
        decorationColor: color,
      );

  double get maxWidth => cover
      ? math.max(10.0, page.width * (wrapW > 0 ? math.min(wrapW * 1.02, 1 - rect.left - shift.dx) : 1 - rect.left - shift.dx))
      : math.max(10.0, page.width * rect.width);

  TextAlign get align => al == 1 ? TextAlign.center : (al == 2 ? TextAlign.right : (al == 3 ? TextAlign.justify : TextAlign.left));

  // Ortali/saga yasli yazida kutu, asil blok ile en uzun satirdan genis olanidir.
  double get boxWidth {
    if (!cover || al == 0 || wrapW > 0) return maxWidth;
    final tp = TextPainter(text: TextSpan(text: ctrl.text, style: style()), textDirection: TextDirection.ltr)..layout();
    return math.min(page.width, math.max(rect.width * page.width, tp.maxIntrinsicWidth.ceilToDouble() + 1));
  }

  // Kutunun sayfa icindeki sol kenari (ekran birimi, kayma haric).
  double boxLeft(double w) => !cover || al == 0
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

const double _kBarH = 156;
const Color _kBlue = Color(0xFF3F6BFF);

// Okuyucunun ustune yerlesen katman: yazi kutusu, tutamaclar ve ayar cubugu.
class InlineTextLayer extends StatelessWidget {
  final InlineText ed;
  final Size area; // okuyucu alani
  final double keyboard; // alanin altinda klavyenin kapladigi yukseklik
  final double lift;
  final VoidCallback onChanged;
  final VoidCallback onDone;
  final VoidCallback onDelete;
  final VoidCallback onDuplicate;

  const InlineTextLayer({
    super.key,
    required this.ed,
    required this.area,
    required this.keyboard,
    required this.lift,
    required this.onChanged,
    required this.onDone,
    required this.onDelete,
    required this.onDuplicate,
  });

  // Yazi klavyenin altinda kalacaksa sayfa bu kadar yukari alinir.
  static double liftFor(InlineText e, Size area, double keyboard) {
    final bottom = e.page.top + (e.rect.top + e.shift.dy + math.max(e.rect.height, e.textHeight(e.ctrl.text))) * e.page.height;
    return math.max(0.0, bottom + 12 - (area.height - keyboard - _kBarH));
  }

  void _setPt(double pt) {
    ed.fs = pt.clamp(5.0, 96.0) / ed.ptH;
    onChanged();
  }

  void _type() {
    ed.typing = true;
    onChanged();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (ed.focus.context != null) ed.focus.requestFocus();
    });
  }

  Widget _btn(Widget child, VoidCallback onTap, {bool on = false, String? tip, double w = 44, VoidCallback? onHold}) => Semantics(
        label: tip,
        button: true,
        child: InkWell(
          canRequestFocus: false,
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          onLongPress: onHold,
          child: Container(
            constraints: BoxConstraints(minWidth: w),
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? const Color(0x333F6BFF) : null,
              borderRadius: BorderRadius.circular(10),
            ),
            child: child,
          ),
        ),
      );

  Widget _circle(Color c, bool on, VoidCallback onTap) => _btn(
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: c,
            shape: BoxShape.circle,
            border: Border.all(color: on ? _kBlue : Colors.grey, width: on ? 3 : 1),
          ),
        ),
        onTap,
      );

  Widget _scroll(List<Widget> items) => ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        children: items,
      );

  Widget _panel(BuildContext context) {
    final ink = AppTheme.text(context);
    Text t(String s, {FontWeight? w, FontStyle? st, TextDecoration? d}) =>
        Text(s, style: TextStyle(color: ink, fontSize: 15, fontWeight: w, fontStyle: st, decoration: d, decorationColor: ink));
    switch (ed.tab) {
      case 1: // Renk
        const colors = [
          Color(0xFF111111),
          Color(0xFFFFFFFF),
          Color(0xFFE53935),
          Color(0xFFFB8C00),
          Color(0xFF43A047),
          Color(0xFF1E88E5),
          Color(0xFF8E24AA),
        ];
        void pick(Color c) {
          ed.color = c.withValues(alpha: ed.color.a);
          onChanged();
        }

        return _scroll([
          for (final c in colors) _circle(c, (ed.color.toARGB32() & 0xFFFFFF) == (c.toARGB32() & 0xFFFFFF), () => pick(c)),
          _btn(Icon(Icons.palette_outlined, color: ink), () async {
            final c = await showColorPalette(context, ed.color);
            if (c != null) pick(c);
            if (ed.typing) ed.focus.requestFocus();
          }, tip: 'Tüm renkler'),
        ]);
      case 2: // Boyut
        final pt = ed.fs * ed.ptH;
        return Row(
          children: [
            const SizedBox(width: 8),
            _btn(t('−'), () => _setPt(pt.roundToDouble() - 1), tip: 'Küçült'),
            Expanded(child: Slider(min: 6, max: 72, value: pt.clamp(6.0, 72.0), onChanged: _setPt)),
            _btn(t('+'), () => _setPt(pt.roundToDouble() + 1), tip: 'Büyüt'),
            SizedBox(width: 48, child: Center(child: t('${pt.round()}', w: FontWeight.bold))),
          ],
        );
      case 3: // Yazi tipi
        return _scroll([
          for (final f in const ['Düz', 'Serif', 'Mono'].indexed)
            _btn(t(f.$2), () {
              ed.setStyle(fam: f.$1);
              onChanged();
            }, on: ed.family == f.$1, w: 90),
        ]);
      case 4: // Bicim
        final op = (ed.color.a * 100).round();
        return _scroll([
          _btn(t('B', w: FontWeight.bold), () {
            ed.setStyle(b: !ed.bold);
            onChanged();
          }, on: ed.bold, tip: 'Kalın'),
          _btn(t('I', st: FontStyle.italic), () {
            ed.setStyle(i: !ed.italic);
            onChanged();
          }, on: ed.italic, tip: 'İtalik'),
          _btn(t('U', d: TextDecoration.underline), () {
            ed.setStyle(u: !ed.underline);
            onChanged();
          }, on: ed.underline, tip: 'Altı çizili'),
          _btn(t('S', d: TextDecoration.lineThrough), () {
            ed.setStyle(s: !ed.strike);
            onChanged();
          }, on: ed.strike, tip: 'Üstü çizili'),
          _btn(t('Saydamlık %$op'), () {
            final next = op > 75 ? 0.75 : (op > 50 ? 0.5 : (op > 25 ? 0.25 : 1.0));
            ed.color = ed.color.withValues(alpha: next);
            onChanged();
          }, w: 130),
        ]);
      case 5: // Hizalama ve satir araligi
        const icons = [Icons.format_align_left, Icons.format_align_center, Icons.format_align_right, Icons.format_align_justify];
        const names = ['Sola', 'Ortaya', 'Sağa', 'İki yana'];
        return _scroll([
          for (var i = 0; i < (ed.cover ? 3 : 4); i++)
            _btn(Icon(icons[i], color: ink), () {
              ed.al = i;
              onChanged();
            }, on: ed.al == i, tip: names[i]),
          if (!ed.cover)
            _btn(t('Satır ${ed.lh.toStringAsFixed(2)}'), () {
              ed.lh = ed.lh < 1.1 ? 1.15 : (ed.lh < 1.3 ? 1.5 : (ed.lh < 1.8 ? 2.0 : 1.0));
              onChanged();
            }, w: 100),
        ]);
      case 6: // Liste
        return _scroll([
          for (final l in const [(Icons.format_list_bulleted, 'Madde'), (Icons.format_list_numbered, 'Numaralı'), (Icons.check_box_outlined, 'Onay kutusu')].indexed)
            _btn(Icon(l.$2.$1, color: ink), () {
              ed.toggleList(l.$1);
              onChanged();
            }, tip: l.$2.$2, w: 64),
        ]);
      case 7: // Kutu
        return _scroll([
          _btn(t('Zemin yok'), () {
            ed.fill = 0;
            onChanged();
          }, on: ed.fill == 0, w: 90),
          for (final c in const [0xFFFFFFFF, 0xFFFEF08A, 0xFFDBEAFE, 0xFFDCFCE7, 0xFFFCE7F3])
            _circle(Color(c), ed.fill == c, () {
              ed.fill = c;
              onChanged();
            }),
          for (final b in const [(0.0, 'Çerçeve yok'), (1.0, 'İnce'), (2.5, 'Kalın')])
            _btn(t(b.$2), () {
              ed.bw = b.$1 / ed.ptH;
              onChanged();
            }, on: (ed.bw * ed.ptH - b.$1).abs() < 0.1, w: 60),
        ]);
      default: // Stil
        return _scroll([
          for (var i = 0; i < TxtStyle.slots.length; i++)
            _btn(
              Text('Stil ${i + 1}',
                  style: TextStyle(
                    color: ink,
                    fontSize: 15,
                    fontWeight: TxtStyle.slots[i].font.contains('Bold') ? FontWeight.bold : FontWeight.normal,
                    decoration: TextDecoration.underline,
                    decorationColor: Color(TxtStyle.slots[i].color),
                    decorationThickness: 3,
                  )),
              () {
                TxtStyle.slots[i].apply(ed);
                onChanged();
              },
              w: 70,
              onHold: () {
                TxtStyle.saveSlot(i, TxtStyle.of(ed));
                HapticFeedback.mediumImpact();
                onChanged();
              },
            ),
          Center(child: Padding(padding: const EdgeInsets.only(left: 8), child: Text('Basılı tut: kaydet', style: TextStyle(color: AppTheme.sub(context), fontSize: 12)))),
        ]);
    }
  }

  Widget _bar(BuildContext context) {
    final ink = AppTheme.text(context);
    const tabs = [
      (Icons.bookmark_border, 'Stil'),
      (Icons.palette_outlined, 'Renk'),
      (Icons.format_size, 'Boyut'),
      (Icons.font_download_outlined, 'Yazı tipi'),
      (Icons.format_bold, 'Biçim'),
      (Icons.format_align_left, 'Hizala'),
      (Icons.format_list_bulleted, 'Liste'),
      (Icons.crop_square, 'Kutu'),
    ];
    Widget act(IconData i, String label, VoidCallback f, {Color? c}) => InkWell(
          canRequestFocus: false,
          onTap: f,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(i, size: 22, color: c ?? ink),
                Text(label, style: TextStyle(fontSize: 10, color: c ?? ink)),
              ],
            ),
          ),
        );
    return TextFieldTapRegion(
      child: Material(
        color: AppTheme.fill(context),
        elevation: 8,
        child: SizedBox(
          height: _kBarH,
          child: Column(
            children: [
              SizedBox(height: 52, child: _panel(context)),
              SizedBox(
                height: 52,
                child: Row(
                  children: [
                    for (var i = 0; i < tabs.length; i++)
                      if (!ed.cover || i != 7)
                        Expanded(
                          child: InkWell(
                            canRequestFocus: false,
                            onTap: () {
                              ed.tab = i;
                              onChanged();
                            },
                            child: Container(
                              color: ed.tab == i ? const Color(0x333F6BFF) : null,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(tabs[i].$1, size: 20, color: ed.tab == i ? _kBlue : ink),
                                  FittedBox(fit: BoxFit.scaleDown, child: Text(tabs[i].$2, style: TextStyle(fontSize: 10, color: ed.tab == i ? _kBlue : ink))),
                                ],
                              ),
                            ),
                          ),
                        ),
                  ],
                ),
              ),
              SizedBox(
                height: 52,
                child: Row(
                  children: [
                    act(Icons.delete_outline, 'Sil', onDelete, c: const Color(0xFFE53935)),
                    act(Icons.copy, 'Kopyala', () {
                      Clipboard.setData(ClipboardData(text: ed.ctrl.text));
                      HapticFeedback.selectionClick();
                    }),
                    act(Icons.control_point_duplicate, 'Çoğalt', onDuplicate),
                    if (!ed.typing) act(Icons.edit_outlined, 'Düzenle', _type),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilledButton(onPressed: onDone, child: const Text('Bitti')),
                    ),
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
          width: 40,
          height: 40,
          child: Center(
            child: Container(
              width: 26,
              height: 26,
              decoration: const BoxDecoration(color: _kBlue, shape: BoxShape.circle),
              child: Icon(icon, size: 16, color: Colors.white),
            ),
          ),
        ),
      );

  // Duzeltilen yazida kapatma yerinde kalir, yazi kayar; yeni yazida kutu tasinir.
  void _move(Offset d) {
    final p = ed.page;
    if (ed.cover) {
      final x = (ed.rect.left + ed.shift.dx + d.dx / p.width).clamp(0.0, 0.95).toDouble();
      final y = (ed.rect.top + ed.shift.dy + d.dy / p.height).clamp(0.0, 0.97).toDouble();
      ed.shift = Offset(x - ed.rect.left, y - ed.rect.top);
    } else {
      final l = (ed.rect.left + d.dx / p.width).clamp(0.0, 0.95).toDouble();
      final t = (ed.rect.top + d.dy / p.height).clamp(0.0, 0.97).toDouble();
      ed.rect = Rect.fromLTWH(l, t, math.min(ed.rect.width, 1 - l), ed.rect.height);
    }
    onChanged();
  }

  // Sag alt kose: yaziyi (ve yeni yazida kutuyu) orantili buyutur.
  void _scale(Offset d) {
    final w = math.max(40.0, ed.boxWidth);
    final k = ((w + d.dx + d.dy) / w).clamp(0.8, 1.25).toDouble();
    final pt = (ed.fs * ed.ptH * k).clamp(5.0, 96.0).toDouble();
    final real = pt / (ed.fs * ed.ptH);
    ed.fs = pt / ed.ptH;
    if (!ed.cover) {
      final nw = (ed.rect.width * real).clamp(0.08, 1 - ed.rect.left).toDouble();
      ed.rect = Rect.fromLTWH(ed.rect.left, ed.rect.top, nw, ed.rect.height);
    }
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final p = ed.page;
    final left = p.left + ed.rect.left * p.width;
    final top = p.top + ed.rect.top * p.height - lift;
    final w = ed.boxWidth;
    final tx = p.left + ed.boxLeft(w) + ed.shift.dx * p.width;
    final ty = top + ed.shift.dy * p.height;
    final minH = ed.rect.height * p.height;
    final th = ed.textHeight(ed.ctrl.text) * p.height;
    final pad = ed.fs * p.height * 0.25;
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
        if (ed.fill != 0 || ed.bw > 0)
          Positioned(
            left: tx - pad,
            top: ty - pad,
            width: w + pad * 2,
            height: th + pad * 2,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: ed.fill != 0 ? Color(ed.fill) : null,
                  border: ed.bw > 0 ? Border.all(color: ed.color, width: ed.bw * p.height) : null,
                ),
              ),
            ),
          ),
        Positioned(
          left: tx,
          top: ty,
          // Imlec payi: satir kirilimi kaydedilen yaziyla ayni kalsin.
          width: w + 3,
          child: Container(
            foregroundDecoration: BoxDecoration(border: Border.all(color: _kBlue, width: ed.typing ? 1 : 2)),
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
              child: TextField(
                controller: ed.ctrl,
                inputFormatters: [TextInputFormatter.withFunction(InlineText.continueList)],
                focusNode: ed.focus,
                autofocus: ed.typing,
                readOnly: !ed.typing,
                showCursor: ed.typing,
                maxLines: null,
                textAlign: ed.align,
                keyboardType: TextInputType.multiline,
                textCapitalization: TextCapitalization.sentences,
                cursorColor: _kBlue,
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
        // Secili durum: surukle = tasi, cift dokun = duzenle.
        if (!ed.typing)
          Positioned(
            left: tx - 8,
            top: ty - 8,
            width: w + 16,
            height: th + 16,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onDoubleTap: _type,
              onPanUpdate: (d) => _move(d.delta),
            ),
          ),
        if (ed.typing)
          Positioned(
            left: (ed.cover ? left + ed.shift.dx * p.width : left) - 20,
            top: ty - 42,
            child: _handle(Icons.open_with, _move),
          ),
        if (!ed.cover)
          Positioned(
            left: math.min(tx + w - 20, area.width - 40),
            top: ty + th / 2 - 20,
            child: _handle(Icons.swap_horiz, (d) {
              final nw = (ed.rect.width + d.dx / p.width).clamp(0.08, 1 - ed.rect.left).toDouble();
              ed.rect = Rect.fromLTWH(ed.rect.left, ed.rect.top, nw, ed.rect.height);
              onChanged();
            }),
          ),
        if (!ed.typing)
          Positioned(
            left: math.min(tx + w - 20, area.width - 40),
            top: ty + th - 6,
            child: _handle(Icons.open_in_full, _scale),
          ),
        Positioned(left: 0, right: 0, bottom: keyboard, child: _bar(context)),
      ],
    );
  }
}
