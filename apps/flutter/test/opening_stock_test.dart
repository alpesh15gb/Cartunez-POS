import 'package:cartunez_pos/core/billing.dart';
import 'package:cartunez_pos/core/opening_stock_printer.dart';
import 'package:cartunez_pos/main.dart';
import 'package:cartunez_pos/state/app_state.dart';
import 'package:cartunez_pos/ui/screens/opening_stock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Register extends AppState {
  Json? entry;
  bool confirmed = false;
  bool printed = false;
  Json? quickEntry;
  final line = <String, dynamic>{
    'productId': 'p',
    'name': 'Showcase bulb',
    'code': 'CT-12345678',
    'quantity': 6,
    'copies': 6,
  };

  @override
  bool get isManager => true;

  @override
  Future<void> sync({bool loud = false, bool afterMutation = false}) async {}

  @override
  Future<dynamic> api(String path, {Object? body, String? method}) async {
    switch (path) {
      case '/opening-stock':
        return {'shelves': <Json>[], 'printer': null};
      case '/opening-stock/start':
        return {};
      case '/opening-stock/shelf':
        return {
          'shelf': {
            'id': 'shelf',
            'status': confirmed ? 'confirmed' : 'draft',
            'lines': <Json>[if (entry != null) line],
          },
          'jobs': <Json>[
            if (printed) {'status': 'queued', 'copies': 6},
          ],
        };
      case '/opening-stock/shelf/line':
        entry = body as Json;
        return {
          'line': line,
          'product': {'id': 'p', 'name': line['name'], 'sku': line['code']},
        };
      case '/opening-stock/shelf/confirm':
        confirmed = true;
        return {};
      case '/opening-stock/shelf/save-print':
        quickEntry = body as Json;
        return {
          'line': {...line, 'posted': true},
          'product': {'id': 'p', 'name': line['name'], 'sku': line['code']},
          'job': {'id': 'quick-print', 'status': 'queued', 'copies': 6},
        };
      case '/opening-stock/shelf/print':
        printed = true;
        return {};
      default:
        throw StateError(path);
    }
  }
}

void main() {
  testWidgets(
    'phone can add an unbarcoded product, confirm the shelf and queue labels',
    (tester) async {
      tester.view.physicalSize = const Size(390, 840);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final app = _Register()
        ..snapshot = {
          'locations': [
            {
              'id': 'shelf',
              'kind': 'sellable',
              'area': 'Showcase',
              'rack': 'A',
              'shelf': '2',
              'bin': '01',
            },
          ],
        };
      addTearDown(app.dispose);
      await tester.pumpWidget(
        AppScope(
          state: app,
          child: const MaterialApp(home: Scaffold(body: OpeningStockScreen())),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Start opening stock'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('No barcode'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add new product'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(TextFormField, 'Product name'),
        ),
        'Showcase bulb',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Total units on this shelf'),
        '6',
      );
      await tester.tap(find.text('Save to shelf'));
      await tester.pumpAndSettle();
      expect(app.entry?['quantity'], '6');
      expect((app.entry?['product'] as Json)['name'], 'Showcase bulb');
      expect(find.textContaining('CT-12345678'), findsOneWidget);
      await tester.tap(find.text('Confirm shelf'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm shelf').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Print shelf labels'));
      await tester.pumpAndSettle();
      expect(find.text('6 labels · Queued'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Save & Print resets the form while keeping the selected shelf', (
    tester,
  ) async {
    final app = _Register()..confirmed = true;
    app.snapshot = {
      'locations': [
        {'id': 'shelf', 'kind': 'sellable', 'bin': 'Showcase'},
      ],
    };
    addTearDown(app.dispose);
    await tester.pumpWidget(
      AppScope(
        state: app,
        child: const MaterialApp(home: Scaffold(body: OpeningStockScreen())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start opening stock'));
    await tester.pumpAndSettle();
    final name = find.widgetWithText(TextFormField, 'Product name');
    final price = find.widgetWithText(TextFormField, 'Selling price');
    final quantity = find.widgetWithText(TextFormField, 'Quantity');
    await tester.enterText(name, 'Showcase bulb');
    await tester.enterText(price, '80.50');
    await tester.enterText(quantity, '6');
    await tester.tap(find.text('Save & Print'));
    await tester.pumpAndSettle();
    expect(app.quickEntry?['name'], 'Showcase bulb');
    expect(app.quickEntry?['retailPrice'], 8050);
    expect(app.quickEntry?['quantity'], 6);
    expect(tester.widget<TextFormField>(name).controller!.text, isEmpty);
    expect(tester.widget<TextFormField>(price).controller!.text, isEmpty);
    expect(tester.widget<TextFormField>(quantity).controller!.text, '1');
    expect(find.text('All shelves'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test(
    'the Zebra receives a 203 dpi 50 × 30 mm job with the requested copies',
    () {
      final zpl = openingLabelZpl([
        {'name': 'Showcase bulb', 'code': 'CT-12345678', 'copies': 6},
      ]);
      expect(zpl, contains('^PW400^LL240'));
      expect(zpl, contains('^BC'));
      expect(zpl, contains('^FDCT-12345678'));
      expect(zpl, contains('^PQ6,0,1,Y'));
    },
  );
}
