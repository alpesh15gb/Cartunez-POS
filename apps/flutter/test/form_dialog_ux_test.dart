import 'package:cartunez_pos/ui/prefs.dart';
import 'package:cartunez_pos/ui/theme.dart';
import 'package:cartunez_pos/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a save error on a long form scrolls into view on a phone', (tester) async {
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(Appearance.light),
      home: Builder(builder: (context) => Scaffold(body: Center(child: TextButton(
        onPressed: () => showFormDialog<void>(context,
            title: 'Long form',
            fields: [for (var i = 0; i < 14; i++) FieldSpec('f$i', 'Field $i')],
            onSubmit: (_) async => throw FormProblem('The server said no.')),
        child: const Text('open'),
      )))),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final error = find.text('The server said no.');
    expect(error, findsOneWidget);
    final rect = tester.getRect(error);
    final save = tester.getRect(find.text('Save'));
    expect(rect.bottom, lessThanOrEqualTo(save.top), reason: 'the error sits above the buttons, on screen');
    expect(rect.top, greaterThanOrEqualTo(0));
  });

  testWidgets('bad states never take the good-state colour', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Column(children: [
      for (final l in ['Active', 'Damaged', 'Expired', 'Over limit', 'Cancelled', 'Sales stopped']) StatusChip(l),
    ]))));
    Color? fg(String l) => tester.widget<Text>(find.text(l)).style?.color;
    for (final l in ['Damaged', 'Expired', 'Over limit', 'Cancelled', 'Sales stopped']) {
      expect(fg(l), isNot(fg('Active')), reason: l);
    }
  });
}
