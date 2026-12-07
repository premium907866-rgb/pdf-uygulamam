import 'dart:io';

import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'app_theme.dart';
import 'main.dart' show PdfService;
import 'recent_store.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SRow {
  final IconData icon;
  final String title;
  final String? value;
  final Color? color;
  final VoidCallback onTap;
  const _SRow(this.icon, this.title, this.onTap, {this.value, this.color});
}

class _SettingsPageState extends State<SettingsPage> {
  static const _names = ['Hassas', 'Dengeli', 'Akıcı'];
  static const _desc = [
    'Parmağı bırakınca hızlı durur, tam kontrol.',
    'Ne çok kayar ne çok durur.',
    'Uzun süzülür, hızlı gezinmek için.',
  ];

  bool _searching = false;
  String _q = '';

  String _lc(String s) => s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

  void _info(String title, String text) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tamam'))],
      ),
    );
  }

  void _snack(String t) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  String _sz(int b) {
    if (b < 1024) return '$b B';
    if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
    if (b < 1024 * 1024 * 1024) return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
    return '${(b / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
  }

  Future<void> _storage() async {
    var bytes = 0;
    var count = 0;
    try {
      final root = await PdfService.getSavedPdfsDir();
      await for (final e in root.list(recursive: true)) {
        if (e is File) {
          bytes += await e.length();
          count++;
        }
      }
    } catch (_) {}
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Depolama Yönetimi', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 14),
              Text('Kütüphane: $count dosya, ${_sz(bytes)}'),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () async {
                  Navigator.pop(ctx);
                  try {
                    final list = await RecentStore.load();
                    for (final r in list) {
                      await RecentStore.remove(r.path);
                    }
                    _snack('Son çalışmalar geçmişi temizlendi.');
                  } catch (e) {
                    _snack('Temizlenemedi: $e');
                  }
                },
                icon: const Icon(Icons.history_toggle_off_rounded),
                label: const Text('Geçmişi temizle (dosyalar silinmez)'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _scrollSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final p = AppSettings.profile;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Kaydırma Hissi', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, children: [
                    for (var i = 0; i < 3; i++)
                      ChoiceChip(
                        label: Text(_names[i]),
                        selected: p == i,
                        onSelected: (_) {
                          set(() {
                            AppSettings.profile = i;
                            AppSettings.scrollMul = AppSettings.profileMul[i];
                          });
                          setState(() {});
                          AppSettings.save();
                        },
                      ),
                  ]),
                  const SizedBox(height: 8),
                  Text(_desc[p], style: TextStyle(color: AppTheme.sub(context))),
                  const SizedBox(height: 10),
                  Text('İnce ayar: ${AppSettings.scrollMul.toStringAsFixed(2)}x'),
                  Slider(
                    value: AppSettings.scrollMul.clamp(0.2, 3.0).toDouble(),
                    min: 0.2,
                    max: 3.0,
                    onChanged: (v) => set(() => AppSettings.scrollMul = v),
                    onChangeEnd: (_) => AppSettings.save(),
                  ),
                  Text('Değişiklik PDF’i yeniden açtığınızda geçerli olur.', style: TextStyle(color: AppTheme.sub(context), fontSize: 12)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _head(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 22, 0, 10),
        child: Text(t, style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppTheme.text(context))),
      );

  Widget _card(List<_SRow> rows) {
    final q = _lc(_q.trim());
    final list = rows.where((r) => q.isEmpty || _lc(r.title).contains(q)).toList();
    if (list.isEmpty) return const SizedBox.shrink();
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.line(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < list.length; i++)
            InkWell(
              onTap: list[i].onTap,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  border: i == list.length - 1 ? null : Border(bottom: BorderSide(color: AppTheme.line(context), width: 0.8)),
                ),
                child: Row(
                  children: [
                    SizedBox(width: 34, child: Icon(list[i].icon, color: list[i].color ?? AppTheme.accent(context), size: 26)),
                    const SizedBox(width: 14),
                    Expanded(child: Text(list[i].title, style: TextStyle(fontSize: 16, color: AppTheme.text(context)))),
                    if (list[i].value != null) Text(list[i].value!, style: TextStyle(fontSize: 15, color: AppTheme.sub(context))),
                    if (list[i].value != null) const SizedBox(width: 6),
                    Icon(Icons.chevron_right_rounded, color: AppTheme.text(context), size: 24),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = <_SRow>[
      _SRow(Icons.light_mode_outlined, 'Görünüm', () => _info('Görünüm', 'Uygulama açık temayla çalışır.'), value: 'Açık'),
      _SRow(Icons.public_rounded, 'Dil', () => _info('Dil', 'Uygulama dili Türkçe. Başka dil seçeneği yok.'), value: 'Türkçe'),
      _SRow(Icons.swipe_vertical_rounded, 'Kaydırma Hissi', _scrollSheet, value: _names[AppSettings.profile]),
      _SRow(Icons.notifications_none_rounded, 'Bildirimler', () => _info('Bildirimler', 'Uygulama bildirim göndermez.')),
      _SRow(Icons.lock_outline_rounded, 'Gizlilik ve Güvenlik', () => _info('Gizlilik ve Güvenlik', 'Dosyaların cihazında saklanır ve cihazında işlenir. Uygulama hesap veya şifre istemez.')),
      _SRow(Icons.storage_rounded, 'Depolama Yönetimi', _storage),
    ];
    final acc = <_SRow>[
      _SRow(Icons.workspace_premium_rounded, 'Premium\'a Yükselt', () => _info('Premium', 'Tüm özellikler şu an açık, yükseltmeye gerek yok.'), color: const Color(0xFF2A2D36)),
      _SRow(Icons.help_outline_rounded, 'Yardım ve Destek', () => _info('Yardım ve Destek', 'PDF’i açmak için Ana Sayfa’da “Dosya Aç”’a bas. Çizim için PDF’in üstündeki fırça düğmesini kullan. Tüm işlemler Araçlar sekmesinde.')),
      _SRow(Icons.info_outline_rounded, 'Hakkında', () {
        showAboutDialog(
          context: context,
          applicationName: 'PDF Master',
          applicationVersion: '1.0.0',
          applicationLegalese: 'Tüm PDF işlemleri tek uygulamada.',
        );
      }),
    ];
    final q = _lc(_q.trim());
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        children: [
          Row(
            children: [
              Expanded(child: Text('Ayarlar', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: AppTheme.text(context)))),
              InkWell(
                onTap: () => setState(() {
                  _searching = !_searching;
                  if (!_searching) _q = '';
                }),
                child: Icon(_searching ? Icons.close_rounded : Icons.search_rounded, color: AppTheme.text(context), size: 27),
              ),
            ],
          ),
          if (_searching) ...[
            const SizedBox(height: 14),
            TextField(
              autofocus: true,
              onChanged: (v) => setState(() => _q = v),
              decoration: InputDecoration(
                hintText: 'Ayar ara...',
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: const Color(0xFFE9EBEF),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide.none),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide.none),
              ),
            ),
          ],
          const SizedBox(height: 18),
          if (q.isEmpty)
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => _info('PDF Master', 'Sürüm 1.0.0\nHesap gerekmez, tüm özellikler açık.'),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.card(context),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppTheme.line(context)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 62,
                      height: 62,
                      decoration: const BoxDecoration(color: Color(0xFFE7E9ED), shape: BoxShape.circle),
                      child: const Icon(Icons.person_rounded, size: 36, color: Color(0xFF0B0C10)),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Premium Kullanıcı 👑', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.text(context))),
                          const SizedBox(height: 4),
                          Text('PDF Master  •  Sürüm 1.0.0', style: TextStyle(fontSize: 13, color: AppTheme.sub(context))),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: AppTheme.text(context)),
                  ],
                ),
              ),
            ),
          if (q.isEmpty) _head('Uygulama Ayarları') else const SizedBox(height: 4),
          _card(app),
          if (q.isEmpty) _head('Hesap ve Destek') else const SizedBox(height: 14),
          _card(acc),
          if (q.isEmpty) ...[
            const SizedBox(height: 22),
            InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => _snack('Giriş yapılmış bir hesap yok.'),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 16),
                decoration: BoxDecoration(color: const Color(0xFFFFE9EA), borderRadius: BorderRadius.circular(18)),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.logout_rounded, color: Color(0xFFE5383B)),
                    SizedBox(width: 10),
                    Text('Çıkış Yap', style: TextStyle(color: Color(0xFFE5383B), fontSize: 16, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
