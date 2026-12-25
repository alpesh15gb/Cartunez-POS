// Sign-in, home and navigation: keyboard flow on the sign-in form, short
// windows, the phone Home logo and home tiles that line up.
import 'package:cartunez_pos/core/api.dart';
import 'package:cartunez_pos/main.dart';
import 'package:cartunez_pos/state/app_state.dart';
import 'package:cartunez_pos/ui/prefs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _Register extends AppState {
  @override
  Future<dynamic> api(String path, {Object? body, String? method}) async => {'rows': []};
}

AppState _signedIn() => _Register()
  ..ready = true
  ..lastSync = '2026-11-21T09:00:00Z'
  ..session = Session(
    api: 'https://pos.example.test/api/v1',
    token: 't',
    user: {'id': 'u1', 'name': 'Asha', 'role': 'owner'},
    branchId: 'main',
    organizationId: 'org',
    expiresAt: DateTime.now().add(const Duration(days: 1)).toIso8601String(),
  )
  ..snapshot = {'settings': {}, 'branch': {'name': 'Main'}};

Future<void> _open(WidgetTester tester, AppState app, String location, {Size size = const Size(390, 844)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(CartunezApp(state: app, prefs: UiPrefs(), initialLocation: location));
  await tester.pumpAndSettle();
}

String _location(WidgetTester tester) =>
    GoRouter.of(tester.element(find.byType(Scaffold).first)).routerDelegate.currentConfiguration.uri.toString();

void main() {
  testWidgets('phone screens without a search box lead with the logo, which opens Home', (tester) async {
    await _open(tester, _signedIn(), '/settings');
    expect(find.byKey(const ValueKey('top-bar-home')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('top-bar-home')));
    await tester.pumpAndSettle();
    expect(_location(tester), '/home');
  });

  testWidgets('screens with a search box and wider screens keep the bar as it was', (tester) async {
    await _open(tester, _signedIn(), '/people/customers');
    expect(find.byKey(const ValueKey('top-bar-home')), findsNothing);
    await _open(tester, _signedIn(), '/settings', size: const Size(1400, 900));
    expect(find.byKey(const ValueKey('top-bar-home')), findsNothing);
  });

  testWidgets('home tiles in a row share one height', (tester) async {
    await _open(tester, _signedIn(), '/home', size: const Size(1400, 1100));
    final counter = tester.getSize(find.byKey(const ValueKey('home-tile-/counter')));
    final orders = tester.getSize(find.byKey(const ValueKey('home-tile-/orders')));
    expect(counter.height, orders.height);
  });

  testWidgets('Enter on the email field moves to the password; old errors clear as you type', (tester) async {
    await _open(tester, _Register()..ready = true, '/login', size: const Size(1280, 600));
    // The brand panel fits a short laptop window.
    expect(tester.takeException(), isNull);

    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your email'), findsOneWidget);

    final email = find.widgetWithText(TextFormField, 'Email');
    await tester.enterText(email, 'asha@example.test');
    await tester.pumpAndSettle();
    expect(find.text('Enter your email'), findsNothing);

    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    final password = tester.widget<EditableText>(find.descendant(of: find.widgetWithText(TextFormField, 'Password'), matching: find.byType(EditableText)));
    expect(password.focusNode.hasFocus, isTrue);
  });
}
