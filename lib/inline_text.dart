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
  bool panel = false; // Aa paneli acik mi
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

const double _kBarH = 56;
const Color _kBlue = Color(0xFF305BEA);

// Okuyucunun ustune yerlesen katman: yazi kutusu, tutamaclar, ince cubuk ve Aa paneli.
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

  // Aa paneli kapaliyken yalniz ince cubuk yer kaplar.
  static double _panelH(Size area) => math.min(400.0, area.height * 0.55);

  // Yazi klavyenin / panelin altinda kalacaksa sayfa bu kadar yukari alinir.
  static double liftFor(InlineText e, Size area, double keyboard) {
    final bottom = e.page.top + (e.rect.top + e.shift.dy + math.max(e.rect.height, e.textHeight(e.ctrl.text))) * e.page.height;
    final bar = e.panel ? _panelH(area) : _kBarH;
    return math.max(0.0, bottom + 24 - (area.height - keyboard - bar));
  }

  void _setPt(double pt) {
    ed.fs = pt.clamp(5.0, 96.0) / ed.ptH;
    onChanged();
  }

  void _focusLater() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (ed.focus.context != null) ed.focus.requestFocus();
    });
  }

  void _type() {
    ed.typing = true;
    ed.panel = false;
    onChanged();
    _focusLater();
  }

  // Panel klavyenin yerine acilir; kapaninca klavye geri gelir.
  void _togglePanel() {
    ed.panel = !ed.panel;
    if (ed.panel) {
      ed.focus.unfocus();
    } else if (ed.typing) {
      _focusLater();
    }
    onChanged();
  }

  Future<void> _pickColor(BuildContext context) async {
    final c = await showColorPalette(context, ed.color);
    if (c != null) {
      ed.color = c.withValues(alpha: ed.color.a);
      onChanged();
    }
    if (ed.typing && !ed.panel) _focusLater();
  }

  Widget _btn(BuildContext context, Widget child, VoidCallback onTap, {bool on = false, String? tip, double w = 44, VoidCallback? onHold, bool fill = false}) => Semantics(
        label: tip,
        button: true,
        selected: on,
        child: InkWell(
          canRequestFocus: false,
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          onLongPress: onHold,
          child: Container(
            constraints: BoxConstraints(minWidth: w),
            height: 44,
            decoration: BoxDecoration(
              color: on ? AppTheme.accentSoft(context) : (fill ? AppTheme.fill(context) : null),
              borderRadius: BorderRadius.circular(12),
            ),
            // widthFactor: Wrap icinde dugme tum satira yayilmaz.
            child: Center(widthFactor: 1, child: child),
          ),
        ),
      );

  // ---- Ince cubuk ----
  Widget _quick(BuildContext context) {
    final ink = AppTheme.text(context);
    const icons = [Icons.format_align_left, Icons.format_align_center, Icons.format_align_right, Icons.format_align_justify];
    final pt = ed.fs * ed.ptH;
    return SizedBox(
      height: _kBarH,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _btn(context, Text(ed.panel ? 'Aa ▾' : 'Aa ▴', style: TextStyle(color: ink, fontSize: 14, fontWeight: FontWeight.w700)), _togglePanel, on: ed.panel, tip: 'Biçim', w: 48, fill: true),
            _btn(
              context,
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(color: ed.color, shape: BoxShape.circle, border: Border.all(color: AppTheme.sub(context), width: 2)),
              ),
              () => _pickColor(context),
              tip: 'Yazı rengi',
              w: 40,
            ),
            Container(
              decoration: BoxDecoration(color: AppTheme.fill(context), borderRadius: BorderRadius.circular(12)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _btn(context, Text('−', style: TextStyle(color: ink, fontSize: 20)), () => _setPt(pt.roundToDouble() - 1), tip: 'Küçült', w: 36),
                  SizedBox(width: 26, child: Center(child: Text('${pt.round()}', style: TextStyle(color: ink, fontSize: 15, fontWeight: FontWeight.w700)))),
                  _btn(context, Text('+', style: TextStyle(color: ink, fontSize: 20)), () => _setPt(pt.roundToDouble() + 1), tip: 'Büyüt', w: 36),
                ],
              ),
            ),
            _btn(context, Text('B', style: TextStyle(color: ink, fontSize: 18, fontWeight: FontWeight.w800)), () {
              ed.setStyle(b: !ed.bold);
              onChanged();
            }, on: ed.bold, tip: 'Kalın', w: 40),
            _btn(context, Icon(icons[ed.al.clamp(0, 3)], size: 20, color: ink), () {
              ed.al = (ed.al + 1) % (ed.cover ? 3 : 4);
              onChanged();
            }, tip: 'Hizala', w: 40),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _kBlue, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 12), minimumSize: const Size(0, 44)),
              onPressed: onDone,
              child: const Text('✓ Bitti'),
            ),
          ],
        ),
      ),
    );
  }

  // ---- Aa paneli ----
  Widget _sheet(BuildContext context) {
    final ink = AppTheme.text(context);
    Text t(String s, {FontWeight? w, FontStyle? st, TextDecoration? d, double size = 14}) =>
        Text(s, style: TextStyle(color: ink, fontSize: size, fontWeight: w, fontStyle: st, decoration: d, decorationColor: ink));
    Widget line(String label, List<Widget> items) => Row(
          children: [
            t(label),
            const SizedBox(width: 8),
            Expanded(child: Wrap(alignment: WrapAlignment.end, spacing: 6, runSpacing: 6, children: items)),
          ],
        );
    Widget style(int i) {
      final s = TxtStyle.slots[i];
      final c = Color(s.color);
      return Expanded(
        child: Padding(
          padding: EdgeInsets.only(right: i == TxtStyle.slots.length - 1 ? 0 : 8),
          child: _btn(
            context,
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              color: c.computeLuminance() > 0.7 ? const Color(0xFF55555C) : (AppTheme.isDark(context) ? Colors.white : null),
              child: Text(
                'Aa ${s.pt.round()}',
                maxLines: 1,
                style: TextStyle(color: c, fontSize: s.pt.clamp(12.0, 20.0).toDouble(), fontWeight: s.font.contains('Bold') ? FontWeight.bold : FontWeight.normal),
              ),
            ),
            () {
              s.apply(ed);
              onChanged();
            },
            tip: 'Stil ${i + 1}',
            fill: true,
            onHold: () {
              TxtStyle.saveSlot(i, TxtStyle.of(ed));
              HapticFeedback.mediumImpact();
              onChanged();
            },
          ),
        ),
      );
    }

    return SizedBox(
      height: _panelH(area) - _kBarH,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Hazır stiller · basılı tut: kaydet', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.sub(context))),
            const SizedBox(height: 8),
            Row(children: [for (var i = 0; i < TxtStyle.slots.length; i++) style(i)]),
            const SizedBox(height: 10),
            Row(
              children: [
                for (final f in const ['Düz', 'Serif', 'Mono'].indexed)
                  Expanded(
                    child: _btn(context, t(f.$2), () {
                      ed.setStyle(fam: f.$1);
                      onChanged();
                    }, on: ed.family == f.$1),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                for (final b in <(Widget, bool, String, VoidCallback)>[
                  (t('B', w: FontWeight.bold, size: 18), ed.bold, 'Kalın', () => ed.setStyle(b: !ed.bold)),
                  (t('I', st: FontStyle.italic, size: 18), ed.italic, 'İtalik', () => ed.setStyle(i: !ed.italic)),
                  (t('U', d: TextDecoration.underline, size: 18), ed.underline, 'Altı çizili', () => ed.setStyle(u: !ed.underline)),
                  (t('S', d: TextDecoration.lineThrough, size: 18), ed.strike, 'Üstü çizili', () => ed.setStyle(s: !ed.strike)),
                  (Icon(Icons.format_list_bulleted, size: 20, color: ink), false, 'Madde', () => ed.toggleList(0)),
                  (Icon(Icons.format_list_numbered, size: 20, color: ink), false, 'Numaralı', () => ed.toggleList(1)),
                  (Icon(Icons.check_box_outlined, size: 20, color: ink), false, 'Onay kutusu', () => ed.toggleList(2)),
                ])
                  Expanded(
                    child: _btn(context, b.$1, () {
                      b.$4();
                      onChanged();
                    }, on: b.$2, tip: b.$3, w: 0),
                  ),
              ],
            ),
            if (!ed.cover) ...[
              const SizedBox(height: 10),
              line('Satır aralığı', [
                for (final v in const [(1.0, '1,0'), (1.15, '1,15'), (1.5, '1,5'), (2.0, '2,0')])
                  _btn(context, t(v.$2), () {
                    ed.lh = v.$1;
                    onChanged();
                  }, on: (ed.lh - v.$1).abs() < 0.05, fill: true),
              ]),
              const SizedBox(height: 10),
              line('Kutu zemini', [
                for (final c in const [0, 0xFFFFFFFF, 0xFFFEF08A, 0xFFDBEAFE, 0xFFDCFCE7, 0xFFFCE7F3])
                  Semantics(
                    button: true,
                    label: c == 0 ? 'Zemin yok' : 'Zemin rengi',
                    child: GestureDetector(
                      onTap: () {
                        ed.fill = c;
                        onChanged();
                      },
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: c == 0 ? null : Color(c),
                          shape: BoxShape.circle,
                          border: Border.all(color: ed.fill == c ? _kBlue : AppTheme.sub(context), width: ed.fill == c ? 3 : 1),
                        ),
                        child: c == 0 ? Icon(Icons.block, size: 18, color: AppTheme.sub(context)) : null,
                      ),
                    ),
                  ),
              ]),
              const SizedBox(height: 10),
              line('Çerçeve', [
                for (final b in const [(0.0, 'Yok'), (1.0, 'İnce'), (2.5, 'Kalın')])
                  _btn(context, t(b.$2), () {
                    ed.bw = b.$1 / ed.ptH;
                    onChanged();
                  }, on: (ed.bw * ed.ptH - b.$1).abs() < 0.1, w: 56, fill: true),
              ]),
            ],
            const SizedBox(height: 6),
            Row(
              children: [
                t('Saydamlık'),
                Expanded(
                  child: Slider(
                    min: 0.1,
                    max: 1,
                    value: ed.color.a.clamp(0.1, 1.0).toDouble(),
                    onChanged: (v) {
                      ed.color = ed.color.withValues(alpha: v);
                      onChanged();
                    },
                  ),
                ),
                t('%${(ed.color.a * 100).round()}'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _bar(BuildContext context) => TextFieldTapRegion(
        child: Material(
          color: AppTheme.card(context),
          elevation: 8,
          borderRadius: ed.panel ? const BorderRadius.vertical(top: Radius.circular(24)) : null,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _quick(context),
              if (ed.panel) _sheet(context),
            ],
          ),
        ),
      );

  // Secili kutunun ustundeki kucuk menu.
  Widget _menu() {
    Widget item(String label, VoidCallback f, {Color color = Colors.white}) => InkWell(
          canRequestFocus: false,
          onTap: f,
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.center,
            child: Text(label, style: TextStyle(color: color, fontSize: 13)),
          ),
        );
    return Material(
      color: const Color(0xFF1D1D1F),
      elevation: 6,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          item('Düzenle', _type),
          item('Kopyala', () {
            Clipboard.setData(ClipboardData(text: ed.ctrl.text));
            HapticFeedback.selectionClick();
          }),
          item('Çoğalt', onDuplicate),
          item('Sil', onDelete, color: const Color(0xFFFF9A9F)),
        ],
      ),
    );
  }

  // Dokunma alani genis, gorunen isaret kucuk.
  Widget _handle(Offset at, Size touch, Size mark, double radius, void Function(Offset) onDrag) => Positioned(
        left: at.dx - touch.width / 2,
        top: at.dy - touch.height / 2,
        width: touch.width,
        height: touch.height,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanUpdate: (d) => onDrag(d.delta),
          child: Center(
            child: Container(
              width: mark.width,
              height: mark.height,
              decoration: BoxDecoration(color: Colors.white, border: Border.all(color: _kBlue, width: 2), borderRadius: BorderRadius.circular(radius)),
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

  // Yan tutamac: yalniz genislik. side: -1 sol, 1 sag.
  void _widen(int side, Offset d) {
    final dx = d.dx / ed.page.width;
    final r = ed.rect;
    if (side > 0) {
      final nw = (r.width + dx).clamp(0.08, math.max(0.08, 1 - r.left)).toDouble();
      ed.rect = Rect.fromLTWH(r.left, r.top, nw, r.height);
    } else {
      final l = (r.left + dx).clamp(0.0, math.max(0.0, r.right - 0.08)).toDouble();
      ed.rect = Rect.fromLTWH(l, r.top, r.right - l, r.height);
    }
    onChanged();
  }

  // Kose tutamaci: yaziyi (ve yeni yazida kutuyu) buyutur; karsi kose yerinde kalir.
  void _scale(int sx, int sy, Offset d) {
    final w = math.max(40.0, ed.boxWidth);
    final k = ((w + sx * d.dx + sy * d.dy) / w).clamp(0.8, 1.25).toDouble();
    final old = ed.fs * ed.ptH;
    final pt = (old * k).clamp(5.0, 96.0).toDouble();
    final oldH = ed.textHeight(ed.ctrl.text);
    ed.fs = pt / ed.ptH;
    if (!ed.cover) {
      final r = ed.rect;
      final nw = (r.width * pt / old).clamp(0.08, math.max(0.08, sx < 0 ? r.right : 1 - r.left)).toDouble();
      final left = sx < 0 ? math.max(0.0, r.right - nw) : r.left;
      ed.rect = Rect.fromLTWH(left, r.top, nw, r.height);
      if (sy < 0) {
        final top = (r.top + oldH - ed.textHeight(ed.ctrl.text)).clamp(0.0, 0.97).toDouble();
        ed.rect = Rect.fromLTWH(left, top, nw, r.height);
      }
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
    // Tutamaclarin cercevesi: kucuk yazida da birbirine binmez.
    final grow = math.max(0.0, (48 - th) / 2);
    final frame = Rect.fromLTRB(tx, ty - grow, tx + w, ty + th + grow);
    const corner = Size(32, 32);
    final side = Size(28, math.max(16.0, frame.height - 32));
    const menuW = 286.0;
    final menuTop = frame.top - 62 >= 80 ? frame.top - 62 : frame.bottom + 20;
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
            foregroundDecoration: BoxDecoration(border: Border.all(color: _kBlue, width: ed.typing ? 1.5 : 2)),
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
                onTap: () {
                  if (ed.panel) {
                    ed.panel = false;
                    onChanged();
                  }
                },
                onChanged: (_) => onChanged(),
              ),
            ),
          ),
        ),
        // Secili durum: surukle = tasi, tekrar dokun = yaz.
        if (!ed.typing)
          Positioned.fromRect(
            rect: frame.inflate(8),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _type,
              onPanUpdate: (d) => _move(d.delta),
            ),
          ),
        if (!ed.typing)
          for (final c in const [(-1, -1), (1, -1), (-1, 1), (1, 1)])
            _handle(Offset(c.$1 < 0 ? frame.left : frame.right, c.$2 < 0 ? frame.top : frame.bottom), corner, const Size(14, 14), 3, (d) => _scale(c.$1, c.$2, d)),
        if (!ed.cover)
          for (final s in const [-1, 1]) _handle(Offset(s < 0 ? frame.left : frame.right, frame.center.dy), side, Size(10, math.min(28.0, frame.height - 8)), 5, (d) => _widen(s, d)),
        if (!ed.typing)
          Positioned(
            left: tx.clamp(8.0, math.max(8.0, area.width - menuW - 8)).toDouble(),
            top: menuTop,
            child: _menu(),
          ),
        Positioned(left: 0, right: 0, bottom: keyboard, child: _bar(context)),
      ],
    );
  }
}
