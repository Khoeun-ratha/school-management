import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app/shell.dart';
import 'config.dart';
import 'data/store.dart';
import 'screens/auth.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent, statusBarIconBrightness: Brightness.light, systemNavigationBarColor: C.bg2));
  // The school server is set in lib/config.dart; an address typed on the login screen is remembered.
  final start = ServerConfig.normalize(ServerConfig.initial);
  final store = AppStore(server: start.isEmpty ? null : start);
  await store.loadSettings();
  // Offline demo is for developers; the old online server (Vercel) no longer exists.
  if ((!ServerConfig.devTools && store.server == null) || (store.server?.contains('vercel.app') ?? false)) {
    store.server = start.isEmpty ? null : start;
  }
  store.checkServer();
  // The server ended the session (expired, password changed on another device, account deactivated).
  store.onSessionEnded = () => navigatorKey.currentState?.pushAndRemoveUntil(
      fadeRoute(const LoginScreen(notice: 'Your session has ended. Please log in again.')), (_) => false);
  runApp(EduConnectApp(store: store));
}

class EduConnectApp extends StatelessWidget {
  const EduConnectApp({super.key, required this.store});
  final AppStore store;

  @override
  Widget build(BuildContext context) => StoreScope(
        store: store,
        child: MaterialApp(
          title: 'EduConnect',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          navigatorKey: navigatorKey,
          builder: (context, child) => _PhoneFrame(child: ToastHost(store: store, child: child!)),
          home: const SplashScreen(),
        ),
      );
}

/// On wide screens (web/desktop preview) show the app inside a phone-sized frame.
class _PhoneFrame extends StatelessWidget {
  const _PhoneFrame({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    if (size.width < 600) return child;
    return ColoredBox(
      color: const Color(0xFF05080F),
      child: Center(
        child: Container(
          width: 400,
          height: size.height < 880 ? size.height - 32 : 860,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(44),
            border: Border.all(color: const Color(0xFF1C2233), width: 10),
            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 60, offset: Offset(0, 30))],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(34),
            child: MediaQuery(data: MediaQuery.of(context).copyWith(size: Size(380, size.height < 880 ? size.height - 52 : 840)), child: child),
          ),
        ),
      ),
    );
  }
}
