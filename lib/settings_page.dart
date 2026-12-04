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

  Widget _settingRow(IconData icon, String title, {String? value, VoidCallback? onTap, Color? color}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(children: [
          Icon(icon, color: color ?? AppTheme.accent(context), size: 22),
          const SizedBox(width: 14),
          Expanded(child: Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.text(context)))),
          if (value != null) Text(value, style: TextStyle(fontSize: 12, color: AppTheme.sub(context))),
          const SizedBox(width: 6),
          Icon(Icons.chevron_right_rounded, color: AppTheme.sub(context)),
        ]),
      ),
    );
  }

  Widget _group(List<Widget> rows) => Container(
    decoration: BoxDecoration(
      color: AppTheme.card(context),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AppTheme.line(context)),
    ),
    child: Column(children: [
      for (var i = 0; i < rows.length; i++) ...[
        if (i > 0) Divider(height: 1, indent: 50, color: AppTheme.line(context)),
        rows[i],
      ],
    ]),
  );

  @override
  Widget build(BuildContext context) {
    final p = AppSettings.profile;
    final sub = AppTheme.sub(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
      children: [
        Text('Ayarlar', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
        const SizedBox(height: 18),
        InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {},
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.card(context),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.line(context)),
            ),
            child: Row(children: [
              CircleAvatar(radius: 28, backgroundColor: AppTheme.accentSoft(context), child: Icon(Icons.person_rounded, color: AppTheme.accent(context), size: 30)),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Premium Kullanıcı 👑', style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.text(context))),
                Text('PDF Master Premium', style: TextStyle(fontSize: 12, color: sub)),
              ])),
              Icon(Icons.chevron_right_rounded, color: AppTheme.text(context)),
            ]),
          ),
        ),
        const SizedBox(height: 22),
        _title('Uygulama Ayarları', Icons.tune_rounded),
        _group([
          ValueListenableBuilder<int>(
            valueListenable: AppSettings.themeMode,
            builder: (context, cur, _) => _settingRow(Icons.dark_mode_outlined, 'Görünüm', value: cur == 0 ? 'Sistem' : (cur == 1 ? 'Açık' : 'Koyu'), onTap: () => showModalBottomSheet<void>(
              context: context,
              builder: (ctx) => SafeArea(child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Görünüm', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  for (final item in [(0, 'Sistem'), (1, 'Açık'), (2, 'Koyu')])
                    ListTile(title: Text(item.$2), trailing: cur == item.$1 ? const Icon(Icons.check_rounded) : null, onTap: () { AppSettings.themeMode.value = item.$1; AppSettings.save(); Navigator.pop(ctx); }),
                ]),
              )),
            )),
          ),
          _settingRow(Icons.language_rounded, 'Dil', value: 'Türkçe', onTap: () {}),
          _settingRow(Icons.notifications_none_rounded, 'Bildirimler', onTap: () {}),
          _settingRow(Icons.lock_outline_rounded, 'Gizlilik ve Güvenlik', onTap: () {}),
          _settingRow(Icons.storage_rounded, 'Depolama Yönetimi', onTap: () {}),
        ]),
        const SizedBox(height: 22),
        _title('Hesap ve Destek', Icons.support_agent_rounded),
        _group([
          _settingRow(Icons.workspace_premium_rounded, "Premium'a Yükselt", color: const Color(0xFFE68A24), onTap: () {}),
          _settingRow(Icons.help_outline_rounded, 'Yardım ve Destek', onTap: () {}),
          _settingRow(Icons.info_outline_rounded, 'Hakkında', onTap: () => showAboutDialog(context: context, applicationName: 'PDF Master Premium', applicationVersion: '1.0.0')),
        ]),
        const SizedBox(height: 18),
        Container(
          decoration: BoxDecoration(color: const Color(0xFFFFE9EC), borderRadius: BorderRadius.circular(18)),
          child: TextButton.icon(
            onPressed: () {},
            icon: const Icon(Icons.logout_rounded, color: Color(0xFFD92D42)),
            label: const Text('Çıkış Yap', style: TextStyle(color: Color(0xFFD92D42), fontWeight: FontWeight.w700)),
          ),
        ),
        const SizedBox(height: 18),
        Text('Kaydırma hassasiyeti', style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.text(context))),
        Wrap(spacing: 8, children: [
          for (var i = 0; i < 3; i++)
            ChoiceChip(
              label: Text(_names[i]),
              selected: p == i,
              onSelected: (_) {
                setState(() { AppSettings.profile = i; AppSettings.scrollMul = AppSettings.profileMul[i]; });
                AppSettings.save();
              },
            ),
        ]),
        Text(_desc[p], style: TextStyle(color: sub, fontSize: 12)),
        Slider(
          value: AppSettings.scrollMul.clamp(0.2, 3.0).toDouble(),
          min: 0.2, max: 3.0,
          onChanged: (v) => setState(() => AppSettings.scrollMul = v),
          onChangeEnd: (_) => AppSettings.save(),
        ),
      ],
    );
  }
}
