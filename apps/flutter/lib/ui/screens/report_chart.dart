import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// How a report is drawn above its table: which column names each bar and
/// which column sizes it. [byDay] draws a time series (oldest on the left);
/// otherwise the largest values are listed with their share of the total.
class ReportChartSpec {
  const ReportChartSpec(this.labelKey, this.valueKey, this.valueLabel, {this.byDay = false});
  final String labelKey;
  final String valueKey;
  final String valueLabel;
  final bool byDay;
}

const reportCharts = {
  'daily-sales': ReportChartSpec('day', 'net', 'Net after refunds', byDay: true),
  'staff-sales': ReportChartSpec('userId', 'revenue', 'Net billed'),
  'category-sales': ReportChartSpec('category', 'revenue', 'Net billed'),
  'tenders': ReportChartSpec('type', 'net', 'Net money'),
  'fast-moving': ReportChartSpec('name', 'revenue', 'Net billed'),
};

/// A bar chart of a report's rows. Pure widgets, so it prints and themes like
/// the rest of the app.
class ReportChart extends StatelessWidget {
  const ReportChart({super.key, required this.spec, required this.rows, required this.label, required this.money});
  final ReportChartSpec spec;
  final List<Map<String, dynamic>> rows;

  /// Display text for a label value (for example a staff id to a name).
  final String Function(Object? value) label;
  final String Function(num value) money;

  @override
  Widget build(BuildContext context) {
    final points = [
      for (final row in rows)
        if (row[spec.valueKey] is num) (label(row[spec.labelKey]), (row[spec.valueKey] as num).toDouble()),
    ];
    if (points.isEmpty || points.every((p) => p.$2 == 0)) return const SizedBox.shrink();
    final textTheme = Theme.of(context).textTheme;
    return Card(
      key: const ValueKey('report-chart'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(spec.byDay ? '${spec.valueLabel} by day' : '${spec.valueLabel}: share of total', style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          spec.byDay ? _DayBars(points: points.reversed.toList(), money: money) : _ShareBars(points: points, money: money),
        ]),
      ),
    );
  }
}

const _palette = [
  Color(0xFF1D5FD1), Color(0xFF12803F), Color(0xFFC2560C), Color(0xFF5B34C9),
  Color(0xFF0E7C86), Color(0xFFB4235A), Color(0xFF8A5A00), Color(0xFF586378),
];

/// Largest first, each with its share of the total (top 8, the rest summed).
class _ShareBars extends StatelessWidget {
  const _ShareBars({required this.points, required this.money});
  final List<(String, double)> points;
  final String Function(num value) money;

  @override
  Widget build(BuildContext context) {
    final sorted = [...points]..sort((a, b) => b.$2.compareTo(a.$2));
    final top = sorted.take(8).toList();
    final rest = sorted.skip(8).fold<double>(0, (s, p) => s + p.$2);
    if (rest != 0) top.add(('Everything else', rest));
    final total = sorted.fold<double>(0, (s, p) => s + p.$2);
    final peak = top.map((p) => p.$2.abs()).fold<double>(0, math.max);
    final scheme = Theme.of(context).colorScheme;
    return Column(children: [
      for (final (i, (name, value)) in top.indexed)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: LayoutBuilder(builder: (context, c) {
            final labelWidth = math.min(170.0, c.maxWidth * 0.32);
            final figureWidth = math.min(150.0, c.maxWidth * 0.3);
            final barSpace = math.max(0.0, c.maxWidth - labelWidth - figureWidth - 16);
            final share = total == 0 ? 0 : value / total * 100;
            return Row(children: [
              SizedBox(
                width: labelWidth,
                child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: barSpace,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    height: 16,
                    width: peak == 0 ? 0 : math.max(2.0, barSpace * value.abs() / peak),
                    decoration: BoxDecoration(
                      color: value < 0 ? Brand.danger : _palette[i % _palette.length],
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: figureWidth,
                child: Text('${money(value)} · ${share.toStringAsFixed(1)}%',
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant, fontFeatures: const [FontFeature.tabularFigures()])),
              ),
            ]);
          }),
        ),
    ]);
  }
}

/// One column per day, oldest on the left; tap or hover for the figure.
class _DayBars extends StatelessWidget {
  const _DayBars({required this.points, required this.money});
  final List<(String, double)> points;
  final String Function(num value) money;

  @override
  Widget build(BuildContext context) {
    final days = points.length > 62 ? points.sublist(points.length - 62) : points;
    final peak = days.map((p) => p.$2.abs()).fold<double>(0, math.max);
    final scheme = Theme.of(context).colorScheme;
    String short(String day) => day.length >= 10 ? '${day.substring(8, 10)}/${day.substring(5, 7)}' : day;
    return SizedBox(
      height: 170,
      child: LayoutBuilder(builder: (context, c) {
        final slot = c.maxWidth / days.length;
        final labelEvery = math.max(1, (48 / slot).ceil());
        return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final (i, (day, value)) in days.indexed)
            SizedBox(
              width: slot,
              child: Tooltip(
                message: '$day\n${money(value)}',
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Container(
                    height: peak == 0 ? 0 : math.max(2.0, 130 * value.abs() / peak),
                    width: math.min(44, slot * 0.64),
                    decoration: BoxDecoration(
                      color: value < 0 ? Brand.danger : scheme.primary,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                    ),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 16,
                    child: i % labelEvery == 0
                        ? Text(short(day), maxLines: 1, overflow: TextOverflow.clip, style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant))
                        : null,
                  ),
                ]),
              ),
            ),
        ]);
      }),
    );
  }
}
