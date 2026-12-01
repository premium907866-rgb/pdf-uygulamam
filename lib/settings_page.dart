import 'package:flutter/material.dart';

import 'app_settings.dart';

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

  @override
  Widget build(BuildContext context) {
    final p = AppSettings.profile;
    return Scaffold(
      backgroundColor: const Color(0xFF0E0F14),
      appBar: AppBar(title: const Text('Ayarlar')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Kaydırma hissi', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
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
            ],
          ),
          const SizedBox(height: 6),
          Text(_desc[p], style: const TextStyle(color: Colors.white60)),
          const SizedBox(height: 14),
          Text('İnce ayar: ${AppSettings.scrollMul.toStringAsFixed(2)}x'),
          Slider(
            value: AppSettings.scrollMul.clamp(0.2, 3.0).toDouble(),
            min: 0.2,
            max: 3.0,
            onChanged: (v) => setState(() => AppSettings.scrollMul = v),
            onChangeEnd: (_) => AppSettings.save(),
          ),
          const Text(
            'Değişiklik PDF’i yeniden açtığınızda geçerli olur.',
            style: TextStyle(color: Colors.white38, fontSize: 12),
          ),
          const SizedBox(height: 28),
          const Divider(),
          const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.info_outline),
            title: Text('PDF Master'),
            subtitle: Text('Sürüm 1.0.0 · Tüm PDF işlemleri tek uygulamada.'),
          ),
        ],
      ),
    );
  }
}
