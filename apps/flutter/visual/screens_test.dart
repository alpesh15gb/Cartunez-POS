// Renders every screen against a running demo API and writes PNGs for review.
// Run: flutter test visual --update-goldens   (needs the API on 127.0.0.1:4100)
import 'dart:io';

import 'package:cartunez_pos/core/store.dart';
import 'package:cartunez_pos/main.dart';
import 'package:cartunez_pos/state/app_state.dart';
import 'package:cartunez_pos/ui/router.dart';
import 'package:cartunez_pos/ui/purchasing/bill_list.dart';
import 'package:cartunez_pos/ui/screens/dashboard.dart';
import 'package:cartunez_pos/ui/screens/inventory.dart';
import 'package:cartunez_pos/ui/screens/people.dart';
import 'package:cartunez_pos/ui/screens/reports.dart';
import 'package:cartunez_pos/ui/screens/sales.dart';
import 'package:cartunez_pos/ui/screens/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

const api = String.fromEnvironment('API', defaultValue: 'http://127.0.0.1:4100/api/v1');

Future<void> _font(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final file in files) {
    loader.addFont(File(file).readAsBytes().then((b) => ByteData.view(b.buffer)));
  }
  await loader.load();
}

/// Decodes every image on screen so the brand logo shows in the PNGs.
Future<void> _images(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (final element in find.byType(Image).evaluate()) {
      await precacheImage((element.widget as Image).image, element);
    }
  });
  await tester.pump();
  // Let the logo's fade-in finish.
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  final fonts = '${Platform.environment['FLUTTER_ROOT'] ?? r'C:\src\flutter'}/bin/cache/artifacts/material_fonts';

  setUpAll(() async {
    if (!const {'localhost', '127.0.0.1', '::1'}.contains(Uri.parse(api).host)) {
      throw StateError('Use a loopback demo API.');
    }
    HttpOverrides.global = null;
    await _font('Roboto', ['$fonts/roboto-regular.ttf', '$fonts/roboto-medium.ttf', '$fonts/roboto-bold.ttf', '$fonts/roboto-black.ttf']);
    await _font('MaterialIcons', ['$fonts/materialicons-regular.otf']);
    // The app's own fonts, so screenshots show real text instead of boxes.
    await _font('Inter', [for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) 'assets/fonts/Inter-$w.ttf']);
    await _font('CartunezSans', [for (final w in ['Regular', 'Medium', 'Bold']) 'assets/fonts/Roboto-$w.ttf']);
  });

  for (final (name, size) in [('desktop', const Size(1440, 900)), ('phone', const Size(400, 860))]) {
    testWidgets('screens on $name', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      LocalStore.overrideDirectory = Directory.systemTemp.createTempSync('cartunez-visual');
      final state = AppState();
      await tester.runAsync(state.init);
      await tester.pumpWidget(CartunezApp(state: state));
      await tester.pumpAndSettle();
      await _images(tester);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/$name-01-login.png'));

      await tester.runAsync(() => state.login(
            api: api,
            organizationId: 'demo',
            branchId: 'pune',
            email: 'owner@motorline.local',
            password: 'MotorlineDemo123!',
          ));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        for (final element in find.byType(Image).evaluate()) {
          final image = (element.widget as Image).image;
          await precacheImage(image, element);
        }
      });
      await tester.pumpAndSettle();
      await _images(tester);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/$name-02-billing.png'));

      // Exact SKU lookup must show the match even when catalog rows were copied.
      final search = tester.widgetList<TextField>(find.byType(TextField))
          .firstWhere((field) => field.controller != null).controller!;
      search.text = 'ML-FILTER-01';
      await tester.pumpAndSettle();
      expect(find.byTooltip('Add Spin-On Oil Filter'), findsOneWidget);
      search.clear();
      await tester.pumpAndSettle();

      // Put two parts in the sale and open checkout.
      await tester.tap(find.byTooltip('Add Engine Air Filter'));
      await tester.pumpAndSettle();
      await _images(tester);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/$name-03-add-part.png'));
      await tester.tap(find.text('Add to sale'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(name == 'phone' ? 'Add 45Ah Car Battery' : 'Add Drive Belt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add to sale'));
      await tester.pumpAndSettle();
      if (name == 'phone') {
        await tester.tap(find.byKey(const ValueKey('cart-pill')));
        await tester.pumpAndSettle();
        await _images(tester);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/$name-04-cart.png'));
        await tester.tapAt(const Offset(200, 20));
        await tester.pumpAndSettle();
        if (find.byType(BottomSheet).evaluate().isNotEmpty) {
          Navigator.of(tester.element(find.byType(BottomSheet))).pop();
          await tester.pumpAndSettle();
        }
      } else {
        await _images(tester);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/$name-04-cart.png'));
        await tester.tap(find.text('Pay & print'));
        await tester.pumpAndSettle();
        if (find.text('Open shift').evaluate().isNotEmpty) {
          await tester.runAsync(() => tester.tap(find.widgetWithText(FilledButton, 'Open shift')));
          for (var i = 0; i < 200 && find.text('Complete sale').evaluate().isEmpty; i++) {
            await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
            await tester.pump(const Duration(milliseconds: 30));
          }
          expect(find.text('Complete sale'), findsOneWidget);
          await tester.pumpAndSettle();
        }
        await _images(tester);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/$name-05-checkout.png'));
        await tester.tap(find.text('Cancel').last);
        await tester.pumpAndSettle();
      }

      rootNavigatorKey.currentState?.popUntil((route) => route.isFirst);
      await tester.pumpAndSettle();
      var index = 6;
      final destinations = [
        ('/orders/invoices', 'sales', InvoicesScreen),
        ('/people/customers', 'customers', ContactsScreen),
        ('/catalog/parts', 'inventory', PartsScreen),
        ('/purchasing/bills', 'purchasing', BillsScreen),
        ('/dashboard', 'dashboard', DashboardScreen),
        ('/reports', 'reports', ReportsScreen),
        ('/settings', 'settings', SettingsScreen),
      ];
      for (final (path, shot, screen) in destinations) {
        GoRouter.of(rootNavigatorKey.currentContext!).go(path);
        await tester.pumpAndSettle();
        expect(find.byType(screen), findsOneWidget, reason: path);
        await _images(tester);
        await expectLater(find.byType(MaterialApp),
            matchesGoldenFile('out/$name-${(index++).toString().padLeft(2, '0')}-$shot.png'));
      }
      if (name == 'desktop') {
        GoRouter.of(rootNavigatorKey.currentContext!).go('/catalog');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add part'));
        await tester.pumpAndSettle();
        await _images(tester);
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/$name-20-new-part.png'));
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
      }
      await tester.pumpWidget(const SizedBox.shrink());
      state.dispose();
    });
  }
}
