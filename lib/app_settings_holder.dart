import 'app_settings.dart';

class AppSettingsHolder {
  static void set(int v) {
    AppSettings.themeMode.value = v;
    AppSettings.save();
  }
}
