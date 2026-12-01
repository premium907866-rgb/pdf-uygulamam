import 'dart:typed_data';

import 'package:flutter/material.dart';

// Belge Stüdyosu ortak modeller: temalar, slayt ve belge blokları.
class StudioTheme {
  final String name;
  final Color bg;
  final Color title;
  final Color body;
  final Color accent;
  const StudioTheme(this.name, this.bg, this.title, this.body, this.accent);
}

const List<StudioTheme> kThemes = [
  StudioTheme('Platin', Color(0xFF14161C), Color(0xFFE5E4E2), Color(0xFFB8BCC8), Color(0xFF8E9AAF)),
  StudioTheme('Okyanus', Color(0xFF0D2B45), Color(0xFFFFFFFF), Color(0xFFBBDEFB), Color(0xFF29B6F6)),
  StudioTheme('Klasik Beyaz', Color(0xFFFFFFFF), Color(0xFF1A1A2E), Color(0xFF444444), Color(0xFFE53935)),
  StudioTheme('Orman', Color(0xFF12301F), Color(0xFFE8F5E9), Color(0xFFA5D6A7), Color(0xFF66BB6A)),
  StudioTheme('Gün Batımı', Color(0xFF2D1B3D), Color(0xFFFFE0B2), Color(0xFFF8BBD0), Color(0xFFFF7043)),
  StudioTheme('Kurumsal', Color(0xFFF5F7FA), Color(0xFF0D47A1), Color(0xFF37474F), Color(0xFF1565C0)),
  StudioTheme('Krem', Color(0xFFFAF4E3), Color(0xFF4E342E), Color(0xFF6D4C41), Color(0xFFBF360C)),
  StudioTheme('Gece Moru', Color(0xFF1A1033), Color(0xFFE1BEE7), Color(0xFFB39DDB), Color(0xFFAB47BC)),
];

class SElem {
  String type; // 't' metin, 'i' resim, 's' şekil
  Rect r; // slayta göre 0..1
  String text;
  double fs; // slayt yüksekliğine oran
  Color color;
  bool bold;
  int align; // 0 sol, 1 orta, 2 sağ
  Uint8List? img;
  int shape; // 0 dikdörtgen, 1 elips
  Color fill;
  String role; // 't' başlık, 'b' gövde, 'a' vurgu, '' özel
  SElem({
    required this.type,
    required this.r,
    this.text = '',
    this.fs = 0.045,
    this.color = Colors.white,
    this.bold = false,
    this.align = 0,
    this.img,
    this.shape = 0,
    this.fill = Colors.blue,
    this.role = '',
  });

  SElem copy() => SElem(
        type: type,
        r: r,
        text: text,
        fs: fs,
        color: color,
        bold: bold,
        align: align,
        img: img,
        shape: shape,
        fill: fill,
        role: role,
      );
}

class Slide {
  Color bg;
  List<SElem> els;
  Slide(this.bg, this.els);
  Slide copy() => Slide(bg, els.map((e) => e.copy()).toList());
}

const List<String> kLayoutNames = ['Başlık', 'Başlık + içerik', 'İki sütun', 'Büyük söz', 'Boş'];

List<SElem> buildLayout(int i, StudioTheme t) {
  SElem title(Rect r, String s, {double fs = 0.07, int align = 0}) =>
      SElem(type: 't', r: r, text: s, fs: fs, color: t.title, bold: true, align: align, role: 't');
  SElem body(Rect r, String s, {double fs = 0.042, int align = 0}) =>
      SElem(type: 't', r: r, text: s, fs: fs, color: t.body, align: align, role: 'b');
  SElem bar(Rect r) => SElem(type: 's', r: r, fill: t.accent, role: 'a');
  switch (i) {
    case 0:
      return [
        bar(const Rect.fromLTWH(0.44, 0.30, 0.12, 0.012)),
        title(const Rect.fromLTWH(0.08, 0.34, 0.84, 0.2), 'Başlık', fs: 0.095, align: 1),
        body(const Rect.fromLTWH(0.15, 0.56, 0.7, 0.12), 'Alt başlık', fs: 0.04, align: 1),
      ];
    case 1:
      return [
        title(const Rect.fromLTWH(0.06, 0.06, 0.88, 0.14), 'Başlık'),
        bar(const Rect.fromLTWH(0.06, 0.215, 0.1, 0.01)),
        body(const Rect.fromLTWH(0.06, 0.26, 0.88, 0.64), '• Birinci madde\n• İkinci madde\n• Üçüncü madde'),
      ];
    case 2:
      return [
        title(const Rect.fromLTWH(0.06, 0.06, 0.88, 0.14), 'Başlık'),
        bar(const Rect.fromLTWH(0.06, 0.215, 0.1, 0.01)),
        body(const Rect.fromLTWH(0.06, 0.26, 0.42, 0.64), '• Sol sütun\n• Madde'),
        body(const Rect.fromLTWH(0.52, 0.26, 0.42, 0.64), '• Sağ sütun\n• Madde'),
      ];
    case 3:
      return [
        bar(const Rect.fromLTWH(0.1, 0.22, 0.08, 0.012)),
        title(const Rect.fromLTWH(0.1, 0.26, 0.8, 0.5), 'Etkileyici bir cümle', fs: 0.08),
      ];
    default:
      return [];
  }
}

// Temayı slayta uygular (rolü olan öğelerin rengi güncellenir).
void applyTheme(Slide s, StudioTheme t) {
  s.bg = t.bg;
  for (final e in s.els) {
    if (e.role == 't') e.color = t.title;
    if (e.role == 'b') e.color = t.body;
    if (e.role == 'a') e.fill = t.accent;
  }
}

class DBlock {
  String type; // h1, h2, p, b, img
  String text;
  Uint8List? img;
  DBlock(this.type, this.text, [this.img]);
}
