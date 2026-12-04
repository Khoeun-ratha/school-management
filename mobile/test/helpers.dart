import 'dart:io';

import 'package:educonnect/data/store.dart';
import 'package:educonnect/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Loads a real font (so text widths match a device) and sets a phone viewport.
Future<void> setUpPhone() async {
  final loader = FontLoader('Roboto');
  for (final p in ['C:/Windows/Fonts/arial.ttf', 'C:/Windows/Fonts/arialbd.ttf']) {
    final f = File(p);
    if (f.existsSync()) loader.addFont(Future.value(ByteData.view(f.readAsBytesSync().buffer)));
  }
  await loader.load();
}

void phoneViewport() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  binding.platformDispatcher.views.first.physicalSize = const Size(390 * 3, 844 * 3);
  binding.platformDispatcher.views.first.devicePixelRatio = 3;
}

/// Opens [page] on top of a launcher route, so screens that close themselves
/// (Save, Post, Pay…) return to the launcher like they would in the app.
Future<void> showPage(WidgetTester t, AppStore store, Widget page, {GlobalKey<NavigatorState>? navKey}) async {
  await t.pumpWidget(StoreScope(store: store, child: MaterialApp(key: UniqueKey(), theme: buildTheme(), navigatorKey: navKey, home: _Launcher(page))));
  await wait(t, 1000);
}

class _Launcher extends StatefulWidget {
  const _Launcher(this.page);
  final Widget page;
  @override
  State<_Launcher> createState() => _LauncherState();
}

class _LauncherState extends State<_Launcher> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => widget.page)));
  }

  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: Text('launcher')));
}

/// Scrolls the visible list until [f] is built (lists build lazily).
Future<void> scrollTo(WidgetTester t, Finder f) async {
  for (var i = 0; i < 20 && f.evaluate().isEmpty; i++) {
    final lists = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
    if (lists.evaluate().isEmpty) break;
    await t.drag(lists.last, const Offset(0, -300), warnIfMissed: false);
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Pumps frames for a while (pumpAndSettle can't be used: some widgets animate forever).
Future<void> wait(WidgetTester t, [int ms = 900]) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> tapText(WidgetTester t, String text, {int index = 0}) async {
  final f = find.text(text);
  await scrollTo(t, f);
  expect(f, findsWidgets, reason: 'Expected to find "$text"');
  await t.ensureVisible(f.at(index));
  await t.pump();
  await t.tap(f.at(index), warnIfMissed: false);
  await wait(t);
}

Future<void> enter(WidgetTester t, String hintOrLabel, String value) async {
  var f = find.widgetWithText(TextFormField, hintOrLabel);
  if (f.evaluate().isEmpty) f = find.widgetWithText(TextField, hintOrLabel);
  expect(f, findsWidgets, reason: 'Expected a field with hint "$hintOrLabel"');
  await t.ensureVisible(f.first);
  await t.enterText(f.first, value);
  await t.pump();
}

/// Types into the [i]-th text field on screen (for fields without a hint).
Future<void> enterAt(WidgetTester t, int i, String value) async {
  final f = find.byType(TextFormField).at(i);
  await t.ensureVisible(f);
  await t.enterText(f, value);
  await t.pump();
}
