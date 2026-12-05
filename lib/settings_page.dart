import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'app_theme.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const _names = ['Hassas', 'Dengeli', 'Akıcı'];
  static const _desc = [
    'Parmağı bırakınca hızlı durur, tam kontrol.',
    'Ne çok kayar ne çok durur.',
    'Uzun süzülür, hızlı gezinmek için.',
  ];

  void _soon() {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Yakında.')));
  }

  Widget _head(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 22, 0, 10),
        child: Text(t, style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppTheme.text(context))),
      );

  Widget _card(List<Widget> rows) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.line(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: rows),
    );
  }

  Widget _row(IconData icon, String t, {String? value, Color? color, bool last = false, VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap ?? _soon,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: AppTheme.line(context), width: 0.8)),
        ),
        child: Row(
          children: [
            SizedBox(width: 34, child: Icon(icon, color: color ?? AppTheme.accent(context), size: 26)),
            const SizedBox(width: 14),
            Expanded(child: Text(t, style: TextStyle(fontSize: 16, color: AppTheme.text(context)))),
            if (value != null) Text(value, style: TextStyle(fontSize: 15, color: AppTheme.sub(context))),
            if (value != null) const SizedBox(width: 6),
            Icon(Icons.chevron_right_rounded, color: AppTheme.text(context), size: 24),
          ],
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        children: [
          Text('Ayarlar', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: AppTheme.text(context))),
          const SizedBox(height: 18),
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: _soon,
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
                    decoration: const BoxDecoration(color: Color(0xFFE4ECFF), shape: BoxShape.circle),
                    child: const Icon(Icons.person_rounded, size: 36, color: Color(0xFF1558E8)),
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
          _head('Uygulama Ayarları'),
          _card([
            _row(Icons.dark_mode_outlined, 'Görünüm', value: 'Açık'),
            _row(Icons.public_rounded, 'Dil', value: 'Türkçe'),
            _row(Icons.swipe_vertical_rounded, 'Kaydırma Hissi', value: _names[AppSettings.profile], onTap: _scrollSheet),
            _row(Icons.notifications_none_rounded, 'Bildirimler'),
            _row(Icons.lock_outline_rounded, 'Gizlilik ve Güvenlik'),
            _row(Icons.storage_rounded, 'Depolama Yönetimi', last: true),
          ]),
          _head('Hesap ve Destek'),
          _card([
            _row(Icons.workspace_premium_rounded, 'Premium\'a Yükselt', color: const Color(0xFFF18428)),
            _row(Icons.help_outline_rounded, 'Yardım ve Destek'),
            _row(Icons.info_outline_rounded, 'Hakkında', last: true, onTap: () {
              showAboutDialog(
                context: context,
                applicationName: 'PDF Master',
                applicationVersion: '1.0.0',
                applicationLegalese: 'Tüm PDF işlemleri tek uygulamada.',
              );
            }),
          ]),
          const SizedBox(height: 22),
          InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: _soon,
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
      ),
    );
  }
}
