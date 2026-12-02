import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'app_theme.dart';
import 'ui_kit.dart';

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

  Widget _themeCard(int i, IconData icon, String label, int cur) {
    final on = cur == i;
    final accent = AppTheme.accent(context);
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          AppSettings.themeMode.value = i;
          AppSettings.save();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: on ? AppTheme.accentSoft(context) : Colors.transparent,
            border: Border.all(color: on ? accent : AppTheme.line(context), width: on ? 2 : 1),
          ),
          child: Column(
            children: [
              Icon(icon, size: 28, color: on ? accent : AppTheme.sub(context)),
              const SizedBox(height: 6),
              Text(label, style: TextStyle(fontWeight: on ? FontWeight.w800 : FontWeight.w600, color: AppTheme.text(context))),
            ],
          ),
        ),
      ),
    );
  }

  Widget _title(String t, IconData i) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(children: [
          Icon(i, size: 19, color: AppTheme.accent(context)),
          const SizedBox(width: 8),
          Text(t, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final p = AppSettings.profile;
    final sub = AppTheme.sub(context);
    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          Text('Ayarlar', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
          const SizedBox(height: 16),
          SoftCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _title('Görünüm', Icons.palette_outlined),
                ValueListenableBuilder<int>(
                  valueListenable: AppSettings.themeMode,
                  builder: (context, cur, _) => Row(children: [
                    _themeCard(0, Icons.brightness_auto_rounded, 'Sistem', cur),
                    _themeCard(1, Icons.light_mode_rounded, 'Aydınlık', cur),
                    _themeCard(2, Icons.dark_mode_rounded, 'Karanlık', cur),
                  ]),
                ),
                const SizedBox(height: 10),
                Text('PDF sayfaları hangi temada olursa olsun orijinal renginde kalır.', style: TextStyle(color: sub, fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SoftCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _title('Kaydırma hissi', Icons.swipe_vertical_rounded),
                Wrap(spacing: 8, children: [
                  for (var i = 0; i < 3; i++)
                    ChoiceChip(
                      label: Text(_names[i]),
                      selected: p == i,
                      onSelected: (_) {
                        setState(() {
                          AppSettings.profile = i;
                          AppSettings.scrollMul = AppSettings.profileMul[i];
                        });
                        AppSettings.save();
                      },
                    ),
                ]),
                const SizedBox(height: 6),
                Text(_desc[p], style: TextStyle(color: sub)),
                const SizedBox(height: 10),
                Text('İnce ayar: ${AppSettings.scrollMul.toStringAsFixed(2)}x', style: TextStyle(color: AppTheme.text2(context))),
                Slider(
                  value: AppSettings.scrollMul.clamp(0.2, 3.0).toDouble(),
                  min: 0.2,
                  max: 3.0,
                  onChanged: (v) => setState(() => AppSettings.scrollMul = v),
                  onChangeEnd: (_) => AppSettings.save(),
                ),
                Text('Değişiklik PDF’i yeniden açtığınızda geçerli olur.', style: TextStyle(color: sub, fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SoftCard(
            child: Row(children: [
              const TintIcon(Icons.picture_as_pdf_rounded, Color(0xFFE5484D)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('PDF Master', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppTheme.text(context))),
                  Text('Sürüm 1.0.0 · Tüm PDF işlemleri tek uygulamada.', style: TextStyle(color: sub, fontSize: 12.5)),
                ]),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}
