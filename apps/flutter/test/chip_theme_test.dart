import 'package:cartunez_pos/ui/prefs.dart';
import 'package:cartunez_pos/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A selected FilterChip must not draw its label in the fill colour.
void main() {
  for (final look in Appearance.values) {
    testWidgets('selected FilterChip label is readable in ${look.name}', (tester) async {
      final theme = buildTheme(look);
      await tester.pumpWidget(MaterialApp(theme: theme, home: Scaffold(body: Column(children: [
        FilterChip(label: const Text('on'), selected: true, onSelected: (_) {}),
        FilterChip(label: const Text('off'), selected: false, onSelected: (_) {}),
      ]))));
      Color? label(String t) => DefaultTextStyle.of(tester.element(find.text(t))).style.color;
      final fill = theme.chipTheme.selectedColor!;
      expect(label('on'), isNot(fill));
      expect(label('on'), isNot(label('off')));
    });
  }
}
