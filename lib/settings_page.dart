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
  final VoidCallback onTap;
  const _SRow(this.icon, this.title, this.onTap, {this.value});
}

class _SettingsPageState extends State<SettingsPage> {
  static const _names = ['Hassas', 'Dengeli', 'Akıcı'];
  static const _desc = [
    'Parmağı bırakınca hızlı durur, tam kontrol.',
    'Ne çok kayar ne çok durur.',
    'Uzun süzülür, hızlı gezinmek için.',
  ];
  static const _themes = ['Açık', 'Koyu', 'Sistem'];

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
                  const Text('Kaydırma Hissi', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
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

  Widget _profileCard() {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.line(context)),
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
            child: InkWell(
              onTap: () => _snack('Giriş yakında eklenecek.'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Misafir Kullanıcı', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: AppTheme.text(context))),
                  const SizedBox(height: 2),
                  Text('Giriş yap — cihazlar arası senkron', style: TextStyle(fontSize: 11.5, color: AppTheme.sub(context))),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: _premSheet,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: const Color(0xFF101012), borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0xFF3A3A40))),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.workspace_premium_rounded, size: 17, color: Color(0xFFFFC94A)),
                  SizedBox(width: 5),
                  Text('PREMIUM', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.8, color: Color(0xFFF5F5F7))),
                ],
              ),
            ),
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
        padding: const EdgeInsets.fromLTRB(2, 22, 0, 10),
        child: Text(t, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
      );

  Widget _themeCard() {
    return ValueListenableBuilder<int>(
      valueListenable: AppSettings.themeMode,
      builder: (context, mode, _) {
        return Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: AppTheme.fill(context), borderRadius: BorderRadius.circular(18)),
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
                        color: mode == i ? AppTheme.segment(context) : Colors.transparent,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _themes[i],
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: mode == i ? AppTheme.onAccent(context) : AppTheme.text(context),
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
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.line(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < list.length; i++)
            InkWell(
              onTap: list[i].onTap,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  border: i == list.length - 1 ? null : Border(bottom: BorderSide(color: AppTheme.line(context), width: 0.8)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(color: AppTheme.accentSoft(context), borderRadius: BorderRadius.circular(13)),
                      child: Icon(list[i].icon, color: AppTheme.accent(context), size: 23),
                    ),
                    const SizedBox(width: 14),
                    Expanded(child: Text(list[i].title, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: AppTheme.text(context)))),
                    if (list[i].value != null) Text(list[i].value!, style: TextStyle(fontSize: 14, color: AppTheme.sub(context))),
                    if (list[i].value != null) const SizedBox(width: 4),
                    Icon(Icons.chevron_right_rounded, color: AppTheme.sub(context), size: 24),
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
    final pref = <_SRow>[
      _SRow(Icons.swipe_vertical_rounded, 'Kaydırma Hissi', _scrollSheet, value: _names[AppSettings.profile]),
    ];
    final docs = <_SRow>[
      _SRow(Icons.storage_rounded, 'Depolama Yönetimi', _storage),
    ];
    final sec = <_SRow>[
      _SRow(Icons.lock_outline_rounded, 'Gizlilik ve Güvenlik', () => _info('Gizlilik ve Güvenlik', 'Dosyaların cihazında saklanır ve cihazında işlenir. Uygulama hesap veya şifre istemez.')),
      _SRow(Icons.public_rounded, 'Dil', () => _info('Dil', 'Uygulama dili Türkçe. Başka dil seçeneği yok.'), value: 'Türkçe'),
    ];
    final help = <_SRow>[
      _SRow(Icons.help_outline_rounded, 'Yardım Merkezi', () => _info('Yardım Merkezi', 'Belge açmak için Ana Sayfa’da “PDF Yükle”ye bas. Yeni belge için alttaki + düğmesini kullan. Tüm işlemler Araçlar sekmesinde.')),
      _SRow(Icons.info_outline_rounded, 'Hakkında', () {
        showAboutDialog(
          context: context,
          applicationName: 'Paperline',
          applicationVersion: '1.0.0',
          applicationLegalese: 'PDF, not ve belge işlemleri tek uygulamada.',
        );
      }),
    ];
    final q = _lc(_q.trim());
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
        children: [
          Row(
            children: [
              Expanded(child: Text('Ayarlar', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: AppTheme.text(context)))),
              IconButton(
                icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded, color: AppTheme.text(context)),
                onPressed: () => setState(() {
                  _searching = !_searching;
                  if (!_searching) _q = '';
                }),
              ),
            ],
          ),
          if (_searching) ...[
            const SizedBox(height: 6),
            TextField(
              autofocus: true,
              onChanged: (v) => setState(() => _q = v),
              decoration: const InputDecoration(
                hintText: 'Ayar ara...',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
          ],
          if (q.isEmpty) _profileCard(),
          if (q.isEmpty || _lc('tema açık koyu sistem görünüm').contains(q)) ...[
            _head('Görünüm'),
            _themeCard(),
          ],
          if (q.isEmpty) _head('Yazma ve Kaydırma') else const SizedBox(height: 14),
          _card(pref),
          if (q.isEmpty) _head('Belgeler') else const SizedBox(height: 14),
          _card(docs),
          if (q.isEmpty) _head('Güvenlik ve Dil') else const SizedBox(height: 14),
          _card(sec),
          if (q.isEmpty) _head('Destek') else const SizedBox(height: 14),
          _card(help),
        ],
      ),
    );
  }
}
