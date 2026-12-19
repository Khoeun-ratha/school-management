/// Where the app finds the school server: the EduConnect API running on the school PC, reached over
/// the school Wi-Fi. If that PC gets another address, change [school] here and rebuild, or tap the
/// server badge on the login screen and type the new address (the app remembers it).
///
/// A developer build (`--dart-define=EDU_DEV=true`) also offers "This PC (USB)" and offline demo data,
/// and shows the demo accounts.
class ServerConfig {
  /// Developer tools on the login screen (USB preset, offline demo, demo accounts). Off in normal builds.
  static const devTools = bool.fromEnvironment('EDU_DEV');

  /// Demo accounts card on the login screen (one tap signs in). Build with
  /// --dart-define=EDU_HIDE_DEMO=true once the school removes the demo accounts.
  static const showDemo = !bool.fromEnvironment('EDU_HIDE_DEMO');

  /// The school PC on the Wi-Fi (start.ps1 shows its address). Port 8000 is the EduConnect API.
  static const school = 'http://192.168.1.135:8000';

  /// The API on this PC, reached from a USB/wireless-debugging phone through `adb reverse tcp:8000 tcp:8000`.
  static const local = 'http://127.0.0.1:8000';

  /// Server the app uses. Override at build time with `--dart-define=EDU_SERVER=<url>`
  /// (an empty value builds an offline demo app).
  static const initial = String.fromEnvironment('EDU_SERVER', defaultValue: school);

  /// Choices shown on the login screen.
  static const presets = {'School PC (Wi-Fi)': school, if (devTools) 'This PC (USB)': local};

  /// "myschool.com" → "https://myschool.com"; removes trailing slashes.
  static String normalize(String input) {
    var u = input.trim();
    if (u.isEmpty) return u;
    if (!u.contains('://')) u = (u.startsWith('127.') || u.startsWith('localhost') || u.startsWith('10.') || u.startsWith('192.168.') || u.startsWith('172.')) ? 'http://$u' : 'https://$u';
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    return u;
  }

  /// Friendly name for a server address.
  static String label(String? url) {
    if (url == null) return 'Offline demo';
    for (final e in presets.entries) {
      if (e.value == url) return e.key;
    }
    return Uri.tryParse(url)?.host ?? url;
  }
}
