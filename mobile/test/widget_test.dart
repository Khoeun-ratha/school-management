import 'package:educonnect/data/store.dart';
import 'package:educonnect/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Splash screen shows the app name', (tester) async {
    final store = AppStore();
    await tester.pumpWidget(EduConnectApp(store: store));
    expect(find.text('EduConnect'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Welcome Back'), findsOneWidget);
    store.dispose();
  });
}
