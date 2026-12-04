/// Where the app finds the school server. Change the addresses here; the app
/// also lets users pick or type a server on the login screen (remembered).
class ServerConfig {
  /// Online server (Vercel). Change this when you move to your own domain.
  static const online = 'https://educonnect-api-tau.vercel.app';

  /// The API on this PC, reached from a USB/wireless-debugging phone through `adb reverse tcp:8000 tcp:8000`.
  static const local = 'http://127.0.0.1:8000';

  /// Server used on first start. Override at build time with `--dart-define=EDU_SERVER=<url>`
  /// (an empty value starts in offline demo mode).
  static const initial = String.fromEnvironment('EDU_SERVER', defaultValue: online);

  /// Choices shown on the login screen.
  static const presets = {'Online': online, 'This PC (USB)': local};

  /// "myschool.com" → "https://myschool.com"; removes trailing slashes.
  static String normalize(String input) {
    var u = input.trim();
    if (u.isEmpty) return u;
    if (!u.contains('://')) u = (u.startsWith('127.') || u.startsWith('localhost') || u.startsWith('10.') || u.startsWith('192.168.')) ? 'http://$u' : 'https://$u';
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
