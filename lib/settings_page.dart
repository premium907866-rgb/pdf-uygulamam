import 'dart:convert' show base64Decode;
import 'dart:io';

import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'premium_badge_data.dart';
import 'app_theme.dart';
import 'design.dart';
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
  final VoidCallback onTap;
  const _SRow(this.icon, this.title, this.onTap, {this.value});
}

class _SettingsPageState extends State<SettingsPage> {
  static const _themes = ['Açık', 'Koyu', 'Sistem'];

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
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text(t)));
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
              const Text('Depolama Yönetimi', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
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

  Widget _profileCard() {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Ds.surface(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Ds.hair(context)),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: AppTheme.text(context), shape: BoxShape.circle),
            child: Text('P', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppTheme.bg(context))),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text('Premium Kullanıcı', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: AppTheme.text(context))),
          ),
          const SizedBox(width: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.memory(base64Decode(kPremiumBadgeB64.replaceAll(RegExp(r'\s+'), '')), height: 58, fit: BoxFit.contain, gaplessPlayback: true),
          ),
        ],
      ),
    );
  }

  void _premSheet() {
    var plan = 0;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          Widget feat(String t) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Icon(Icons.check_rounded, size: 19, color: AppTheme.accent(ctx)),
                    const SizedBox(width: 10),
                    Expanded(child: Text(t, style: TextStyle(fontSize: 13.5, color: AppTheme.text(ctx)))),
                  ],
                ),
              );
          Widget planRow(int i, String name, String sub, String price) => GestureDetector(
                onTap: () => set(() => plan = i),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: AppTheme.fill(ctx),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: plan == i ? AppTheme.accent(ctx) : Colors.transparent, width: 1.6),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.text(ctx))),
                            Text(sub, style: TextStyle(fontSize: 12, color: AppTheme.sub(ctx))),
                          ],
                        ),
                      ),
                      Text(price, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.text(ctx))),
                    ],
                  ),
                ),
              );
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Premium', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppTheme.text(ctx))),
                  const SizedBox(height: 6),
                  Text('Tüm araçlar sınırsız, filigransız ve reklamsız.', style: TextStyle(fontSize: 13, color: AppTheme.sub(ctx))),
                  const SizedBox(height: 10),
                  feat('Sınırsız PDF birleştirme, bölme ve sıkıştırma'),
                  feat('Tara ve metin tanıma (OCR) ile aranabilir PDF'),
                  feat('Filigran, karartma ve gelişmiş dışa aktarma'),
                  feat('Bulut yedekleme ve cihazlar arası senkron'),
                  const SizedBox(height: 14),
                  planRow(0, 'Yıllık', 'En avantajlı · ayda ₺83,25', '₺999,99'),
                  planRow(1, 'Aylık', 'İstediğinde iptal et', '₺149,99'),
                  const SizedBox(height: 4),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _snack('Premium satın alma yakında.');
                      },
                      child: const Text('Premium\'a Yükselt'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Center(child: Text('Satın alma uygulama mağazası üzerinden yapılır. İstediğin zaman iptal edebilirsin.', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: AppTheme.sub(ctx)))),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _head(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 22, 0, 8),
        child: Text(t, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppTheme.sub(context))),
      );

  Widget _themeCard() {
    return ValueListenableBuilder<int>(
      valueListenable: AppSettings.themeMode,
      builder: (context, mode, _) {
        return Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: Ds.panel(context), borderRadius: BorderRadius.circular(14)),
          child: Row(
            children: [
              for (var i = 0; i < _themes.length; i++)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      AppSettings.themeMode.value = i;
                      AppSettings.save();
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: mode == i ? Ds.field(context) : Colors.transparent,
                        borderRadius: BorderRadius.circular(11),
                        boxShadow: mode == i ? const [BoxShadow(color: Color(0x2414161A), blurRadius: 4, offset: Offset(0, 1))] : null,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _themes[i],
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.text(context),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _card(List<_SRow> rows) {
    final q = _lc(_q.trim());
    final list = rows.where((r) => q.isEmpty || _lc(r.title).contains(q)).toList();
    if (list.isEmpty) return const SizedBox.shrink();
    return Material(
      color: Ds.panel(context),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < list.length; i++) ...[
            if (i > 0) Divider(height: 1, indent: 50, endIndent: 14, color: Ds.hair(context)),
            InkWell(
              onTap: list[i].onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                child: Row(
                  children: [
                    Icon(list[i].icon, color: AppTheme.text(context), size: 22),
                    const SizedBox(width: 14),
                    Expanded(child: Text(list[i].title, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: AppTheme.text(context)))),
                    if (list[i].value != null) Text(list[i].value!, style: TextStyle(fontSize: 13, color: AppTheme.sub(context))),
                    if (list[i].value != null) const SizedBox(width: 4),
                    Icon(Icons.chevron_right_rounded, color: AppTheme.sub(context), size: 22),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final docs = <_SRow>[
      _SRow(Icons.storage_rounded, 'Depolama Yönetimi', _storage),
    ];
    final sec = <_SRow>[
      _SRow(Icons.public_rounded, 'Dil', () => _info('Dil', 'Uygulama dili Türkçe. Başka dil seçeneği yok.'), value: 'Türkçe'),
      _SRow(Icons.lock_outline_rounded, 'Gizlilik ve Güvenlik', () => _info('Gizlilik ve Güvenlik', 'Dosyaların cihazında saklanır ve cihazında işlenir. Uygulama hesap veya şifre istemez.')),
    ];
    final help = <_SRow>[
      _SRow(Icons.help_outline_rounded, 'Yardım Merkezi', () => _info('Yardım Merkezi', 'Belge açmak için Ana Sayfa’da “PDF Yükle”ye bas. Yeni belge için alttaki + düğmesini kullan. Tüm işlemler Araçlar sekmesinde.')),
      _SRow(Icons.info_outline_rounded, 'Hakkında', value: '1.0.0', () {
        showAboutDialog(
          context: context,
          applicationName: 'PDF Master',
          applicationVersion: '1.0.0',
          applicationLegalese: 'PDF, not ve belge işlemleri tek uygulamada.',
        );
      }),
    ];
    final q = _lc(_q.trim());
    final general = <_SRow>[...docs, ...sec];
    return Scaffold(
      backgroundColor: Ds.surface(context),
      body: Column(
        children: [
          DsHeader(
            children: [
              const DsTitle('Ayarlar'),
              const SizedBox(height: 10),
              DsSearch(hint: 'Ayar ara', onChanged: (v) => setState(() => _q = v)),
            ],
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
              children: [
                if (q.isEmpty) _profileCard(),
                if (q.isEmpty || _lc('tema açık koyu sistem görünüm').contains(q)) ...[
                  _head('Görünüm'),
                  _themeCard(),
                ],
                if (q.isEmpty) _head('Genel') else const SizedBox(height: 14),
                _card(general),
                if (q.isEmpty) _head('Destek') else const SizedBox(height: 14),
                _card(help),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
