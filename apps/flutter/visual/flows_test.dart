// UI/UX flows: drives checkout (search + Enter, cart, customer picker,
// discount, exact cash, Pay & print), invoices, and the main add / edit forms
// at phone and desktop sizes. Screenshots go to out/flows/, layout errors and
// notes to out/flows/<size>-errors.txt.
// Run: flutter test visual/flows_test.dart --update-goldens
// (needs the demo API on 127.0.0.1:4100: PORT=4100 SEED_DEMO=true npx tsx src/server.ts)
import 'dart:io';

import 'package:cartunez_pos/core/store.dart';
import 'package:cartunez_pos/main.dart';
import 'package:cartunez_pos/state/app_state.dart';
import 'package:cartunez_pos/ui/prefs.dart';
import 'package:cartunez_pos/ui/router.dart';
import 'package:cartunez_pos/ui/theme.dart';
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

void main() {
  final fonts = '${Platform.environment['FLUTTER_ROOT'] ?? r'C:\src\flutter'}/bin/cache/artifacts/material_fonts';
  setUpAll(() async {
    if (!const {'localhost', '127.0.0.1', '::1'}.contains(Uri.parse(api).host)) {
      throw StateError('Use a loopback demo API.');
    }
    HttpOverrides.global = null;
    for (final family in ['Roboto', 'Segoe UI']) {
      await _font(family, ['$fonts/roboto-regular.ttf', '$fonts/roboto-medium.ttf', '$fonts/roboto-bold.ttf', '$fonts/roboto-black.ttf']);
    }
    await _font('MaterialIcons', ['$fonts/materialicons-regular.otf']);
    // The app's own fonts, so text renders instead of placeholder boxes.
    await _font('Inter', [for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) 'assets/fonts/Inter-$w.ttf']);
    await _font('CartunezSans', [for (final w in ['Regular', 'Medium', 'Bold']) 'assets/fonts/Roboto-$w.ttf']);
  });

  for (final (name, size) in [
    ('phone', const Size(390, 844)),
        ('desktop', const Size(1440, 900)),
  ]) {
    testWidgets('flows on $name', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final errors = <String>[];
      var current = 'start';
      final original = FlutterError.onError;
      FlutterError.onError = (details) {
        final text = details.exceptionAsString().split('\n').first;
        errors.add('[$current] $text');
      };

      LocalStore.overrideDirectory = Directory.systemTemp.createTempSync('cartunez-flows');
      final state = AppState();
      final prefs = UiPrefs();
      await tester.runAsync(state.init);
      await tester.runAsync(() => state.login(
          api: api, organizationId: 'demo', branchId: 'pune', email: 'owner@motorline.local', password: 'MotorlineDemo123!'));
      await tester.runAsync(() async {
        try {
          await state.mutate('/settings', {'upiVpa': 'motorline@okhdfcbank', 'upiPayeeName': 'Motorline Auto Parts'});
        } catch (_) {}
        // Online store on, so the Online tab and the dashboard's online tile render.
        // No online order is seeded: orders only arrive through the Magento order
        // poller (magento-orders.ts), which the demo server does not run, and the
        // API has no route to create one, so pick & pack is not captured here.
        try {
          await state.mutate('/settings', {'features': {...?(state.settings['features'] as Map?)?.cast<String, dynamic>(), 'onlineStore': true}});
          await state.sync();
        } catch (e) {
          // ignore: avoid_print
          print('online store switch failed: $e');
        }
        if (state.list('customerVehicles').isEmpty && state.list('customers').isNotEmpty) {
          try {
            await state.mutate('/customer-vehicles', {'regNo': 'MH12AB1234', 'make': 'Maruti Suzuki', 'model': 'Swift',
                'year': 2019, 'odo': 42150, 'customerId': state.list('customers').first['id']});
            await state.sync();
          } catch (e) {
            // ignore: avoid_print
            print('vehicle create failed: $e');
          }
        }
        final vehicles = state.list('customerVehicles');
        // ignore: avoid_print
        print('data: jobs=${state.list('jobs').length} vehicles=${vehicles.length} online=${state.list('onlineOrders').length}');
        for (final v in vehicles) {
          if (state.list('jobs').isNotEmpty) break;
          try {
            await state.mutate('/jobs', {'vehicleId': v['id'], 'customerId': v['customerId'], 'bay': 'Bay 2', 'odo': 42150,
                'complaint': 'Brake noise from front left; check pads and service due.'});
          } catch (e) {
            // ignore: avoid_print
            print('job create failed: $e');
          }
          await state.sync();
        }
        await state.sync();
      });

      await tester.pumpWidget(_ReviewApp(state: state, prefs: prefs));
      await tester.pumpAndSettle();

      Future<void> settle([int rounds = 6]) async {
        for (var i = 0; i < rounds; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
          await tester.pump(const Duration(milliseconds: 100));
        }
        try {
          await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 5));
        } catch (_) {}
      }

      var index = 1;
      Future<void> shot(String label) async {
        current = label;
        // ignore: avoid_print
        print('shot $label');
        await settle(2);
        try {
          await expectLater(find.byType(MaterialApp),
              matchesGoldenFile('out/flows/$name-${(index++).toString().padLeft(2, '0')}-$label.png'));
        } catch (e) {
          errors.add('[$label] screenshot failed: $e');
        }
      }

      Future<bool> tap(Finder finder, {bool last = false}) async {
        if (finder.evaluate().isEmpty) {
          errors.add('[$current] not found: $finder');
          return false;
        }
        // ignore: avoid_print
        print('tap [$current]');
        try {
          final target = last ? finder.last : finder.first;
          await tester.ensureVisible(target);
          await tester.pump();
          await tester.runAsync(() async => tester.tap(target, warnIfMissed: false));
          await settle();
          return true;
        } catch (e) {
          errors.add('[$current] tap failed $finder: $e');
          return false;
        }
      }

      void closeOverlays() => rootNavigatorKey.currentState?.popUntil((route) => route.isFirst);

      Future<void> go(String path) async {
        closeOverlays();
        await settle(1);
        current = path;
        GoRouter.of(rootNavigatorKey.currentContext!).go(path);
        await settle();
      }

      int cartLines() => (state.cart['lines'] as List? ?? []).length;
      void note(String s) => errors.add('NOTE [$current] $s');

      await go('/counter');
      // Keyboard: search then Enter should add the single match.
      final search = find.byType(TextField).first;
      await tap(search);
      await tester.enterText(search, 'Drive Belt');
      await settle(3);
      await shot('kbd-search-typed');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(3);
      note('after search+enter cart lines=${cartLines()} searchText="${(tester.widget<TextField>(search).controller?.text) ?? '?'}"');
      await shot('kbd-after-enter');
      for (final part in ['Engine Air Filter', 'Drive Belt']) {
        if (await tap(find.byTooltip('Add $part'))) {
          if (find.text('Add to sale').evaluate().isNotEmpty) await tap(find.text('Add to sale'));
        }
      }
      note('cart lines=${cartLines()}');
      final pill = find.byKey(const ValueKey('cart-pill'));
      if (pill.evaluate().isNotEmpty) await tap(pill);
      await shot('cart');
      // Customer picker.
      if (find.byTooltip('Add customer').evaluate().isNotEmpty) {
        await tap(find.byTooltip('Add customer'));
        await shot('customer-picker');
        closeOverlays(); await settle();
        if (pill.evaluate().isNotEmpty) await tap(pill);
      } else if (find.text('Walk-in').evaluate().isNotEmpty) {
        await tap(find.text('Walk-in'));
        await shot('customer-picker');
        closeOverlays(); await settle();
        if (pill.evaluate().isNotEmpty) await tap(pill);
      }
      // Discount.
      if (await tap(find.text('Add discount'))) { await shot('discount'); closeOverlays(); await settle(); if (pill.evaluate().isNotEmpty) await tap(pill); }
      // Exact cash.
      if (await tap(find.textContaining('Exact cash'))) {
        await shot('exact-cash');
        if (find.text('Open shift').evaluate().isNotEmpty) {
          await tap(find.widgetWithText(FilledButton, 'Open shift'));
          await settle(15);
          await shot('after-open-shift');
        }
        for (var i = 0; i < 60 && find.text('View receipt').evaluate().isEmpty; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
          await tester.pump(const Duration(milliseconds: 30));
        }
        await shot('after-sale');
        if (await tap(find.text('View receipt'))) {
          await shot('receipt');
          closeOverlays(); await settle();
        }
      }
      note('invoices=${state.list('invoices').length} cart lines=${cartLines()}');
      // Pay & print with cash tender.
      for (final part in ['Front Brake Kit']) {
        if (await tap(find.byTooltip('Add $part'))) {
          if (find.text('Add to sale').evaluate().isNotEmpty) await tap(find.text('Add to sale'));
        }
      }
      if (pill.evaluate().isNotEmpty) await tap(pill);
      if (await tap(find.textContaining('Pay & print'))) {
        await shot('pay-sheet');
        if (find.text('Cash').evaluate().isNotEmpty) await tap(find.text('Cash'), last: true);
        await shot('pay-cash');
        final f = find.byType(TextField);
        if (f.evaluate().isNotEmpty) { await tester.enterText(f.first, '2000'); await settle(2); }
        await shot('pay-cash-2000');
      }
      closeOverlays(); await settle();

      // Returns of the first invoice.
      final invoice = state.list('invoices').firstOrNull;
      await go('/orders/invoices');
      await shot('orders-invoices');
      if (invoice != null) {
        if (await tap(find.textContaining('${invoice['number']}'))) await shot('invoice-detail');
        await go('/orders/returns');
        await tester.enterText(find.byType(TextField).last, '${invoice['number']}');
        await tap(find.text('Find bill'));
        await settle(10);
        await shot('returns-found');
      }
      // Add customer.
      await go('/people/customers');
      if (await tap(find.text('Add customer'))) await shot('add-customer');
      // Add part.
      await go('/catalog/parts');
      if (await tap(find.text('Add part'))) await shot('add-part');
      // Supplier bill.
      await go('/purchasing/bills');
      if (await tap(find.text('Enter supplier bill'))) await shot('supplier-bill');
      // New job card.
      await go('/orders/jobs');
      if (await tap(find.text('New job card'))) await shot('new-job');
      // Close shift: enter total.
      await go('/shift');
      if (await tap(find.text('Close shift'))) {
        await tap(find.text('Enter total'));
        await shot('close-shift-total');
      }
      // Settings: business details.
      await go('/settings');
      if (await tap(find.text('Business details'))) await shot('business-details');

      closeOverlays();
      await settle();
      FlutterError.onError = original;
      Directory('visual/out/flows').createSync(recursive: true);
      File('visual/out/flows/$name-errors.txt').writeAsStringSync(errors.join('\n'));
      await tester.pumpWidget(const SizedBox());
      state.dispose();
    });
  }
}

/// The production theme with an explicit family on the few styles that have
/// none (button and snack-bar text). On a device those use the system font;
/// in `flutter test` a missing family renders as black boxes, which would
/// hide every button label in the screenshots.
ThemeData _testTheme(Appearance look) {
  final t = buildTheme(look);
  WidgetStatePropertyAll<TextStyle> family(ButtonStyle? s, FontWeight w) =>
      WidgetStatePropertyAll((s?.textStyle?.resolve({}) ?? TextStyle(fontWeight: w)).copyWith(fontFamily: 'Roboto'));
  return t.copyWith(
    filledButtonTheme: FilledButtonThemeData(style: t.filledButtonTheme.style!.copyWith(textStyle: family(t.filledButtonTheme.style, FontWeight.w700))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: t.outlinedButtonTheme.style!.copyWith(textStyle: family(t.outlinedButtonTheme.style, FontWeight.w600))),
    snackBarTheme: t.snackBarTheme.copyWith(contentTextStyle: t.snackBarTheme.contentTextStyle?.copyWith(fontFamily: 'Roboto')),
  );
}

/// Same wiring as CartunezApp (scopes, route guard, router), with [_testTheme].
class _ReviewApp extends StatefulWidget {
  const _ReviewApp({required this.state, required this.prefs});
  final AppState state;
  final UiPrefs prefs;
  @override
  State<_ReviewApp> createState() => _ReviewAppState();
}

class _ReviewAppState extends State<_ReviewApp> {
  late final RouteGuard guard = RouteGuard(widget.state);
  late final GoRouter router = buildRouter(widget.state, refresh: guard);

  @override
  void dispose() {
    router.dispose();
    guard.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppScope(
        state: widget.state,
        child: UiPrefsScope(
          prefs: widget.prefs,
          child: ListenableBuilder(
            listenable: widget.prefs,
            builder: (context, _) => MaterialApp.router(
              debugShowCheckedModeBanner: false,
              theme: _testTheme(widget.prefs.appearance),
              routerConfig: router,
            ),
          ),
        ),
      );
}
