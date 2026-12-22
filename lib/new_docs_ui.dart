import 'dart:io';

import 'package:flutter/material.dart';

import 'main.dart' show PdfService;
import 'new_docx.dart';
import 'new_xlsx.dart';
import 'open_handler.dart';
import 'recent_store.dart';

class _Tpl {
  final String id, title, sub;
  final IconData icon;
  const _Tpl(this.id, this.title, this.sub, this.icon);
}

/// "+" menusunden Yeni Word / Yeni Excel: sablon secer, dosyayi kitapliga yazar, acar.
class NewDocs {
  static const List<_Tpl> _word = <_Tpl>[
    _Tpl('blank', 'Boş belge', 'Temiz sayfa', Icons.insert_drive_file_outlined),
    _Tpl('cv', 'Özgeçmiş (CV)', 'Başlık, deneyim, eğitim, beceriler', Icons.badge_outlined),
    _Tpl('petition', 'Dilekçe', 'Makama hitap, konu, imza', Icons.gavel_outlined),
    _Tpl('letter', 'Mektup', 'Resmi mektup düzeni', Icons.mail_outline),
    _Tpl('report', 'Rapor', 'Başlıklar, tablo, öneriler', Icons.assessment_outlined),
    _Tpl('minutes', 'Toplantı tutanağı', 'Gündem, kararlar tablosu', Icons.groups_outlined),
    _Tpl('todo', 'Yapılacaklar', 'Onay kutulu liste', Icons.checklist),
  ];

  static const List<_Tpl> _xlsx = <_Tpl>[
    _Tpl('blank', 'Boş tablo', 'Temiz sayfa', Icons.grid_on_outlined),
    _Tpl('budget', 'Aylık bütçe', 'Gelir-gider, formüllü fark ve net', Icons.account_balance_wallet_outlined),
    _Tpl('expense', 'Harcama takibi', 'Tarih, kategori, toplam', Icons.receipt_long_outlined),
    _Tpl('invoice', 'Fatura', 'Adet x fiyat, KDV, genel toplam', Icons.request_quote_outlined),
    _Tpl('todo', 'Yapılacaklar', 'Görev, sorumlu, durum', Icons.task_alt),
    _Tpl('grades', 'Not çizelgesi', 'Ortalama formülü', Icons.school_outlined),
  ];

  static Future<void> create(BuildContext context, {required bool word}) async {
    final list = word ? _word : _xlsx;
    final t = await showModalBottomSheet<_Tpl>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
                child: Text(word ? 'Yeni Word belgesi' : 'Yeni Excel tablosu',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: <Widget>[
                    for (final x in list)
                      ListTile(
                        leading: Icon(x.icon, color: Theme.of(ctx).colorScheme.primary),
                        title: Text(x.title),
                        subtitle: Text(x.sub),
                        onTap: () => Navigator.pop(ctx, x),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (t == null || !context.mounted) return;
    try {
      final bytes = word ? NewDocx.build(t.id) : NewXlsx.build(t.id);
      final dir = await PdfService.getSavedPdfsDir();
      final now = DateTime.now();
      String two(int v) => v.toString().padLeft(2, '0');
      final stamp = '${two(now.day)}${two(now.month)}_${two(now.hour)}${two(now.minute)}${two(now.second)}';
      final base = t.id == 'blank' ? (word ? 'Yeni belge' : 'Yeni tablo') : t.title;
      final name = '$base $stamp.${word ? 'docx' : 'xlsx'}'.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      final f = File('${dir.path}/$name');
      await f.writeAsBytes(bytes, flush: true);
      await RecentStore.add(f.path, name);
      if (!context.mounted) return;
      await OpenHandler.open(context, f.path, name);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 2200), content: Text('Oluşturulamadı: $e')));
      }
    }
  }
}
