import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/files.dart';

import '../../core/billing.dart';
import '../../main.dart';
import '../../state/app_state.dart';
import '../shift/shift_summary.dart';
import '../theme.dart';
import '../widgets.dart';
import '../widgets/data_grid.dart';
import 'accounting_exports.dart';
import 'inventory.dart' show editProduct;
import 'receipt.dart';
import 'tender_comparison.dart';
import 'report_chart.dart';

const _reports = [
  'daily-sales', 'staff-sales', 'category-sales', 'sales', 'returns', 'discounts', 'margin', 'shifts', 'tenders', 'valuation', 'stock-by-bin', 'stock-movement',
  'low-stock', 'fast-moving', 'slow-moving', 'aging', 'purchase-receipts', 'tax', 'warranty', 'cores', 'fitment', 'cash-movements',
];
const _stockReports = [
  'valuation', 'stock-by-bin', 'stock-movement', 'low-stock', 'fast-moving', 'slow-moving', 'aging', 'purchase-receipts', 'warranty',
];
const _moneyKeys = {
  'accountApplied', 'accountReturned', 'accountNet',
  'gross', 'returns', 'coreReturns', 'net', 'discount', 'tax', 'cost', 'margin', 'value', 'landedCost', 'total', 'openingCash',
  'cashSales', 'cashRefunds', 'cashIn', 'cashOut', 'netMovement',
  'expectedCash', 'countedCash', 'variance', 'collected', 'refunded', 'charged', 'outstanding', 'revenue', 'amount', 'taxable',
  'unitPrice', 'subtotal', 'coreCharge', 'coreDeposits', 'rounding', 'price', 'retailPrice', 'wholesalePrice', 'cgst', 'sgst', 'igst', 'utgst',
  'beforeDiscount', // QA #12
};
const _hidden = {'id', 'invoiceId', 'productId', 'returnId', 'purchaseOrderId', 'supplierId', 'lineId', 'binId'};
const _snapshotReports = {'valuation', 'stock-by-bin', 'low-stock', 'aging'};
const _cashierReports = {'cash-movements', 'daily-sales', 'sales', 'returns', 'discounts', 'margin', 'shifts', 'tenders', 'tax', 'cores', 'fitment'};
const _tenderFilters = {'daily-sales', 'sales', 'returns', 'discounts', 'margin', 'tenders', 'tax', 'cores', 'fitment'};
const _reportColumns = {
  'sales': ['number', 'date', 'cashierId', 'total', 'discount', 'tax', 'cost'],
  'discounts': ['number', 'date', 'cashierId', 'discount', 'total'],
  'margin': ['number', 'date', 'total', 'tax', 'cost', 'margin'],
  'returns': ['number', 'invoiceNumber', 'createdAt', 'reason', 'refundType', 'total', 'tax'],
  'tax': ['document', 'date', 'sku', 'hsnSac', 'taxRate', 'taxable', 'tax', 'cgst', 'sgst', 'igst', 'utgst'],
  'shifts': ['userId', 'openedAt', 'closedAt', 'openingCash', 'cashIn', 'cashOut', 'expectedCash', 'countedCash', 'variance'],
  'stock-movement': ['createdAt', 'sku', 'name', 'location', 'quantity', 'reason', 'userId'],
  'purchase-receipts': ['date', 'source', 'sku', 'supplier', 'location', 'quantity', 'cost', 'landedCost', 'total'], // QA #2: source = Goods receipt / PO bill / Supplier bill
  'cash-movements': ['createdAt', 'userId', 'direction', 'amount', 'reason'],
  'tenders': ['type', 'collected', 'refunded', 'net', 'accountApplied', 'accountReturned'],
  'fitment': ['number', 'date', 'sku', 'status', 'reason', 'quantity', 'total'],
  'staff-sales': ['userId', 'lines', 'quantity', 'revenue', 'margin', 'share'],
  'category-sales': ['category', 'lines', 'quantity', 'revenue', 'margin', 'share'],
};
// QA #12: sales KPIs say whether they are before or after discount. The
// same names head the CSV / Excel columns ([salesKpiLabels]; the API keeps
// a copy in report-output.ts for exports it builds).
const salesKpiLabels = {
  'beforeDiscount': 'Billed before discount', 'discount': 'Discounts', 'gross': 'Net billed',
  'returns': 'Refunds', 'coreReturns': 'Core refunds', 'net': 'Net after refunds',
};

/// Reports whose exports use [salesKpiLabels] for their column headings.
const salesKpiReports = {'daily-sales', 'sales'};
const movementLabels = {'quantity': 'Net units', 'revenue': 'Net billed'};
const _movementReports = {'fast-moving', 'slow-moving', 'staff-sales', 'category-sales'};
const tenderLabels = {'collected':'Money collected','refunded':'Money refunded','net':'Net money',
  'accountApplied':'Non-cash settlement','accountReturned':'Non-cash credit','accountNet':'Net non-cash settlement'};

/// One-line definitions shown under the KPI tiles of [salesKpiReports].
const salesKpiDefinitions = 'Billed before discount = Net billed + Discounts · '
    'Net billed = invoice totals after discount · Net after refunds = Net billed − Refunds − Core refunds';

const _reportLabels = {
  ...salesKpiLabels,
  'cashierId': 'Cashier', 'userId': 'Staff member', 'hsnSac': 'HSN / SAC', 'share': 'Share of sales', 'lines': 'Lines sold',
  'cgst': 'CGST', 'sgst': 'SGST', 'igst': 'IGST', 'utgst': 'UTGST',
  // Stock age buckets of the valuation report.
  'under30': 'Under 30 days', 'days30to90': '30–90 days', 'over90': 'Over 90 days',
};

String reportLabel(String key) => _reportLabels[key] ?? humanize(key);

/// The report picker's sections, in menu order (every name in [_reports]).
const reportGroups = <(String, List<String>)>[
  ('Sales', ['daily-sales', 'staff-sales', 'category-sales', 'sales', 'returns', 'discounts', 'margin', 'fitment']),
  ('Payments & cash', ['tenders', 'shifts', 'cash-movements']),
  ('Tax', ['tax']),
  ('Stock', ['valuation', 'stock-by-bin', 'stock-movement', 'low-stock', 'fast-moving', 'slow-moving', 'aging']),
  ('Purchasing & claims', ['purchase-receipts', 'warranty', 'cores']),
];

const _reportTitles = {
  'sales': 'Sales by bill',
  'staff-sales': 'Sales by staff',
  'category-sales': 'Sales by category',
  'returns': 'Returns & credit notes',
  'margin': 'Profit margin',
  'shifts': 'Shift closings',
  'tenders': 'Payment methods',
  'valuation': 'Stock valuation',
  'stock-by-bin': 'Stock by bin',
  'stock-movement': 'Stock movements',
  'fast-moving': 'Fast-moving parts',
  'slow-moving': 'Slow-moving parts',
  'aging': 'Stock aging',
  'purchase-receipts': 'Purchase receipts',
  'tax': 'GST / tax',
  'warranty': 'Warranty claims',
  'cores': 'Core charges',
  'fitment': 'Fitment overrides',
  'cash-movements': 'Cash in & out',
};

/// The name staff see for a report, such as "Profit margin" for `margin`.
String reportTitle(String name) => _reportTitles[name] ?? humanize(name);

/// [labels] (QA #12) renames columns, for example `gross` to "Net billed";
/// money columns keep their "(INR)" suffix.
String reportCsv(List<Map> rows, {required String currency, Map<String, String> labels = const {}}) {
  final keys = {for (final row in rows) ...row.keys.map((key) => '$key')};
  String header(String key) {
    final name = labels[key] ?? key;
    if (_moneyKeys.contains(key)) return '$name ($currency)';
    return key == 'taxRate' ? 'taxRate (%)' : name;
  }
  String decimal(int value) {
    final magnitude = value.abs();
    return "${value < 0 ? '-' : ''}${magnitude ~/ 100}.${(magnitude % 100).toString().padLeft(2, '0')}";
  }
  Object? convert(String key, Object? value) {
    if (value is int && (_moneyKeys.contains(key) || key == 'taxRate')) return decimal(value);
    if (value is Map) return {for (final e in value.entries) header('${e.key}'): convert('${e.key}', e.value)};
    if (value is List) return value.map((v) => convert('', v)).toList();
    return value;
  }
  String quote(Object? value, {bool protectText = true}) {
    final raw = value is Map || value is List ? jsonEncode(value) : '${value ?? ''}';
    final safe = protectText && value is String && RegExp(r'^(?:\s*[=+@-]|[\t\r\n])').hasMatch(raw) ? "'$raw" : raw;
    return '"${safe.replaceAll('"', '""')}"';
  }
  return [
    keys.map((k) => quote(header(k))).join(','),
    for (final row in rows) keys.map((k) => quote(convert(k, row[k]), protectText: row[k] is String)).join(','),
  ].join('\r\n');
}

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key, this.initial, this.onNameChanged});

  /// Report to open first (from the /reports/:name link).
  final String? initial;

  /// Called when the user picks another report, so the address can follow.
  final ValueChanged<String>? onNameChanged;

  /// Every report name, in menu order.
  static const names = _reports;
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  String name = 'daily-sales';
  DateTimeRange? range;
  String category = '';
  String supplier = '';
  String cashier = '';
  String payment = '';
  Json? report;
  bool busy = false;
  int requestVersion = 0;
  String? errorMessage;
  int page = 0;
  /// Phones: whether the folded filter block is open.
  bool filtersOpen = false;
  /// Rows fetched per request. A report that fits in one request is sorted
  /// and paged in the grid; a bigger one is paged by the server.
  static const pageSize = 250;

  List<String> _allowedReports(AppState app) =>
      _reports.where((r) => app.isManager || _stockReports.contains(r)).toList();

  @override
  void initState() {
    super.initState();
    final app = context.appRead;
    final allowed = _allowedReports(app);
    name = widget.initial != null && allowed.contains(widget.initial) ? widget.initial! : allowed.first;
    final now = app.businessTime(DateTime.now());
    final end = DateTime(now.year, now.month, now.day);
    // QA #12: open on today and run the report straight away, so the screen
    // never starts as filters over a blank area.
    range = DateTimeRange(start: end, end: end);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && report == null && !busy) run();
    });
  }

  @override
  void didUpdateWidget(ReportsScreen old) {
    super.didUpdateWidget(old);
    final next = widget.initial;
    final allowed = _allowedReports(context.appRead);
    if (next != old.initial && next != null && next != name && allowed.contains(next)) {
      _selectReport(next);
    }
  }

  String columnLabel(String key) {
    if (name == 'tenders') return tenderLabels[key] ?? reportLabel(key);
    if (_movementReports.contains(name)) return movementLabels[key] ?? reportLabel(key);
    return reportLabel(key);
  }

  bool get hasPartFilters => !const {'cash-movements', 'tenders', 'shifts', 'warranty'}.contains(name);

  void _selectReport(String next) {
    changeFilter(() {
      name = next;
      if (!hasPartFilters) {
        category = '';
        supplier = '';
      }
      if (!_cashierReports.contains(name)) cashier = '';
      if (!_tenderFilters.contains(name) || (name != 'tenders' && !const ['Cash', 'Card', 'UPI'].contains(payment))) {
        payment = '';
      }
    });
    if (range != null || _snapshotReports.contains(next)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && report == null && !busy) run();
      });
    }
  }

  void changeFilter(VoidCallback change) => setState(() {
    change();
    requestVersion++;
    busy = false;
    report = null;
    errorMessage = null;
    page = 0;
  });

  String _dayString(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Map<String, String> filters() => {
        if (range != null && !_snapshotReports.contains(name)) ...{
          'dateFrom': _dayString(range!.start), 'dateTo': _dayString(range!.end),
        },
        if (hasPartFilters && category.isNotEmpty) 'category': category,
        if (hasPartFilters && supplier.isNotEmpty) 'supplierId': supplier,
        if (_cashierReports.contains(name) && cashier.isNotEmpty) 'cashier': cashier,
        if (_tenderFilters.contains(name) && payment.isNotEmpty && (name == 'tenders' || ['Cash','Card','UPI'].contains(payment))) 'paymentType': payment,
      };

  Future<void> run({int nextPage = 0, bool continuing = false}) async {
    final version = ++requestVersion;
    final app = context.appRead;
    setState(() {
      busy = true;
      errorMessage = null;
    });
    try {
      final query = {
        ...filters(), 'page': '${nextPage + 1}', 'pageSize': '$pageSize',
        if (continuing && report?['revision'] != null) 'revision': '${report!['revision']}',
      };
      final result = await app.api('/reports/$name?${Uri(queryParameters: query).query}');
      if (mounted && version == requestVersion) {
        setState(() {
          report = Map<String, dynamic>.from(result as Map);
          page = nextPage;
        });
      }
    } catch (error) {
      if (mounted && version == requestVersion) setState(() => errorMessage = errorText(error));
    } finally {
      if (mounted && version == requestVersion) setState(() => busy = false);
    }
  }

  String cell(String key, Object? value) {
    final app = context.appRead;
    if (value == null || '$value'.isEmpty) {
      return '—';
    }
    if (value is num) {
      if (_moneyKeys.contains(key)) return app.money(value);
      if (key == 'share') return '$value%';
      if (key == 'taxRate') return '${value / 100}%';
      return '$value';
    }
    if (value is bool) return value ? 'Yes' : 'No';
    if (key == 'direction' && name == 'cash-movements') return value == 'in' ? 'Cash in' : 'Cash out';
    if (key == 'cashierId' || key == 'userId') return app.userName('$value');
    if (DateTime.tryParse('$value') != null && RegExp(r'^\d{4}-\d{2}-\d{2}(?:$|T)').hasMatch('$value')) {
      return formatDate(value, inTimeZone: (timestamp) =>
          report?['timeZone'] == 'Asia/Kolkata' ? timestamp.toUtc().add(const Duration(hours: 5, minutes: 30)) : timestamp.toUtc());
    }
    return '$value';
  }

  Future<void> export() async {
    final snapshot = report!;
    final app = context.appRead;
    final rows = (snapshot['rows'] as List).cast<Map>();
    try {
      final String csv;
      if ((snapshot['totalRows'] ?? rows.length) > rows.length) {
        final query = {...filters(), 'format': 'csv-json', 'revision': '${snapshot['revision']}'};
        final data = await app.api('/reports/$name?${Uri(queryParameters: query).query}');
        csv = data['csv'] as String;
      } else {
        csv = reportCsv(rows, currency: '${snapshot['currency'] ?? app.settings['currency'] ?? 'INR'}',
            labels: salesKpiReports.contains(name)
                ? salesKpiLabels
                : _movementReports.contains(name)
                    ? movementLabels
                    : name == 'tenders'
                        ? tenderLabels
                        : const {});
      }
      final message = await saveTextFile('${snapshot['name']}-${DateTime.now().millisecondsSinceEpoch}.csv', '\uFEFF$csv');
      if (mounted) context.appRead.toast(message);
    } catch (error) {
      if (mounted) context.appRead.toast(errorText(error));
    }
  }

  /// WS-F: the whole report as an Excel workbook (built by the server).
  Future<void> exportExcel() async {
    final snapshot = report!;
    final app = context.appRead;
    try {
      final query = {...filters(), 'format': 'xlsx-json', if (snapshot['revision'] != null) 'revision': '${snapshot['revision']}'};
      final data = await app.api('/reports/$name?${Uri(queryParameters: query).query}');
      final message = await saveBytesFile('${snapshot['name']}-${DateTime.now().millisecondsSinceEpoch}.xlsx', base64Decode('${data['base64']}'),
          mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
      if (mounted) context.appRead.toast(message);
    } catch (error) {
      if (mounted) context.appRead.toast(errorText(error));
    }
  }

  /// Filter width: fixed on wide screens, the full row on phones.
  double fieldWidth(double fixed) => MediaQuery.sizeOf(context).width < 600 ? double.infinity : fixed;

  Widget filter(String title, String value, List<(String, String)> choices, ValueChanged<String> setValue) => SizedBox(
    width: fieldWidth(200),
    child: DropdownButtonFormField<String>(
      key: ValueKey((title, value)),
      initialValue: choices.any((choice) => choice.$1 == value) ? value : '',
      isExpanded: true,
      decoration: InputDecoration(labelText: title),
      items: [const DropdownMenuItem(value: '', child: Text('All')), for (final choice in choices) DropdownMenuItem(value: choice.$1, child: Text(choice.$2, overflow: TextOverflow.ellipsis))],
      // A changed filter refreshes the figures straight away, as a date preset
      // does, instead of blanking them until Run is pressed again.
      onChanged: busy ? null : (value) => _applyFilter(() => setValue(value ?? '')),
    ),
  );

  bool get hasExtraFilters => category.isNotEmpty || supplier.isNotEmpty || cashier.isNotEmpty || payment.isNotEmpty;

  /// Applies [change] and runs the report again when it has a period to run for.
  void _applyFilter(VoidCallback change) {
    changeFilter(change);
    if (range == null && !_snapshotReports.contains(name)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && report == null && !busy) run();
    });
  }

  void _applyDatePreset(DateTimeRange next) => _applyFilter(() => range = next);

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final names = _allowedReports(app);
    if (!names.contains(name)) name = names.first;
    final categories = app.products.map((p) => '${p['category'] ?? ''}'.trim()).where((value) => value.isNotEmpty).toSet().toList()..sort();
    final users = <String>{
      for (final user in app.list('users')) '${user['id']}',
      for (final shift in app.list('shifts')) '${shift['userId']}',
      for (final invoice in app.list('invoices')) '${invoice['cashierId']}',
    }..remove('null');
    final rows = ((report?['rows'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final serverPaged = report?['totalRows'] is int;
    final totalRows = serverPaged ? report!['totalRows'] as int : rows.length;
    void goToPage(int next) {
      if (serverPaged) {
        run(nextPage: next, continuing: true);
      } else {
        setState(() => page = next);
      }
    }
    final keys = <String>{
      for (final r in rows)
        for (final e in r.entries)
          if (!_hidden.contains(e.key) && e.value is! Map && e.value is! List) e.key,
    }.toList();
    final visibleKeys = _reportColumns[name]?.where(keys.contains).toList() ?? keys.take(8).toList();
    final branch = app.branchName('${report?['branchId'] ?? app.session?.branchId}');
    final period = _snapshotReports.contains(name)
        ? 'Stock as of now'
        : range == null
            ? 'All dates'
            : range!.start == range!.end
                ? formatDay(range!.start)
                : '${formatDay(range!.start)} – ${formatDay(range!.end)}';
    final now = app.businessTime(DateTime.now());
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final datePresets = <(String, DateTimeRange)>[
      ('Today', DateTimeRange(start: today, end: today)),
      ('Yesterday', DateTimeRange(start: yesterday, end: yesterday)),
      ('This week', DateTimeRange(start: DateTime(today.year, today.month, today.day - (today.weekday - 1)), end: today)),
      ('Last 7 days', DateTimeRange(start: DateTime(today.year, today.month, today.day - 6), end: today)),
      ('This month', DateTimeRange(start: DateTime(today.year, today.month, 1), end: today)),
      ('Last month', DateTimeRange(start: DateTime(today.year, today.month - 1, 1), end: DateTime(today.year, today.month, 0))),
      // Indian financial year (1 April – 31 March), for GST and accounts.
      if (app.settings['currency'] == 'INR')
        ('This financial year', DateTimeRange(start: DateTime(today.month >= 4 ? today.year : today.year - 1, 4, 1), end: today)),
    ];
    final canOpenDocument = const {'sales', 'discounts', 'margin', 'returns', 'tax', 'cores', 'fitment'}.contains(name);
    final canOpenPart = app.canStock && const {'valuation', 'stock-by-bin', 'low-stock', 'fast-moving', 'slow-moving', 'aging'}.contains(name);
    final rowHint = rows.isEmpty
        ? null
        : name == 'shifts'
            ? 'Tap a row to open shift summary'
            : canOpenDocument
                ? 'Tap a row to open receipt'
                : canOpenPart
                    ? 'Tap a row to edit part'
                    : null;
    final scheme = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // QA #12: the heading names the report on screen.
      Text('${reportTitle(name)} report', key: const ValueKey('report-heading'), style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 10),
      // QA #12: report, period, branch and Run / Export stay together in one
      // group for every report type; per-report filters follow below.
      Wrap(key: const ValueKey('report-primary'), spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
        SizedBox(
          width: fieldWidth(240),
          child: DropdownButtonFormField<String>(
            key: ValueKey(name),
            isExpanded: true,
            initialValue: name,
            decoration: const InputDecoration(labelText: 'Report'),
            // Grouped like the reports menus of mainstream POS back offices:
            // a section heading (not selectable) above its reports.
            items: [
              for (final (group, members) in reportGroups)
                if (members.any(names.contains)) ...[
                  DropdownMenuItem(
                    value: '§$group',
                    enabled: false,
                    child: Text(group.toUpperCase(), style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700, letterSpacing: 0.6, color: scheme.onSurfaceVariant)),
                  ),
                  for (final n in members)
                    if (names.contains(n))
                      DropdownMenuItem(value: n, child: Padding(
                          padding: const EdgeInsets.only(left: 12),
                          child: Text(reportTitle(n), overflow: TextOverflow.ellipsis))),
                ],
            ],
            selectedItemBuilder: (context) => [
              for (final (group, members) in reportGroups)
                if (members.any(names.contains)) ...[
                  Text(group, overflow: TextOverflow.ellipsis),
                  for (final n in members)
                    if (names.contains(n)) Text(reportTitle(n), overflow: TextOverflow.ellipsis),
                ],
            ],
            onChanged: busy ? null : (v) {
              if (v == null || v == name || !names.contains(v)) return;
              _selectReport(v);
              widget.onNameChanged?.call(name);
            },
          ),
        ),
        if (!_snapshotReports.contains(name))
          Row(mainAxisSize: MainAxisSize.min, children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.date_range),
              label: Text(period),
              onPressed: busy ? null : () async {
                final picked = await showDateRangePicker(context: context, firstDate: DateTime(today.year - 5), lastDate: today, initialDateRange: range);
                if (mounted && picked != null) _applyDatePreset(picked);
              },
            ),
            if (range != null) IconButton(tooltip: 'All dates', onPressed: busy ? null : () => changeFilter(() => range = null), icon: const Icon(Icons.close)),
          ]),
        Chip(avatar: const Icon(Icons.store_outlined, size: 18), label: Text(branch), visualDensity: VisualDensity.compact),
        Row(mainAxisSize: MainAxisSize.min, children: [
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: Brand.tealDeep, foregroundColor: Colors.white),
            onPressed: busy ? null : () => run(),
            icon: busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.play_arrow),
            label: const Text('Run report'),
          ),
          const SizedBox(width: 10),
          MenuAnchor(
            alignmentOffset: const Offset(0, 4),
            style: MenuStyle(
              elevation: const WidgetStatePropertyAll(0),
              backgroundColor: WidgetStatePropertyAll(scheme.surface),
              surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
              shape: WidgetStatePropertyAll(RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: scheme.outlineVariant, width: Theme.of(context).dividerTheme.thickness ?? 1),
              )),
            ),
            builder: (context, controller, _) => OutlinedButton.icon(
              // Export needs rows; it stays in place (disabled) so the group never reflows.
              onPressed: busy || rows.isEmpty ? null : () => controller.isOpen ? controller.close() : controller.open(),
              icon: const Icon(Icons.download), label: const Text('Export')),
            menuChildren: [
              MenuItemButton(onPressed: export, leadingIcon: const Icon(Icons.description_outlined), child: const Text('CSV (.csv)')),
              MenuItemButton(onPressed: exportExcel, leadingIcon: const Icon(Icons.grid_on_outlined), child: const Text('Excel (.xlsx)')),
            ],
          ),
        ]),
      ]),
      if (!_snapshotReports.contains(name)) ...[
        const SizedBox(height: 8),
        Builder(builder: (context) {
          final chips = [
            for (final (label, preset) in datePresets)
              ChoiceChip(
                label: Text(label),
                selected: range != null && range!.start == preset.start && range!.end == preset.end,
                visualDensity: VisualDensity.compact,
                onSelected: busy ? null : (_) => _applyDatePreset(preset),
              ),
          ];
          // Phones: one row that scrolls sideways, so the presets do not push
          // the figures below the fold.
          if (MediaQuery.sizeOf(context).width < 600) {
            return SingleChildScrollView(
              key: const ValueKey('report-date-presets'),
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final (i, chip) in chips.indexed) Padding(padding: EdgeInsets.only(left: i == 0 ? 0 : 6), child: chip),
              ]),
            );
          }
          return Wrap(key: const ValueKey('report-date-presets'), spacing: 6, runSpacing: 6, children: chips);
        }),
      ],
      const SizedBox(height: 10),
      Builder(builder: (context) {
        final filterFields = <Widget>[
          if (hasPartFilters && categories.isNotEmpty) filter('Category', category, [for (final value in categories) (value, value)], (value) => category = value),
          if (hasPartFilters && app.list('suppliers').isNotEmpty) filter('Supplier', supplier, optionsOf(app.list('suppliers')), (value) => supplier = value),
          if (_cashierReports.contains(name) && users.isNotEmpty) filter('Cashier', cashier, [for (final user in users) (user, app.userName(user))], (value) => cashier = value),
          if (_tenderFilters.contains(name)) filter('Payment', payment, [
            ('Cash','Cash'), ('Card','Card'), ('UPI','UPI'), if (name == 'tenders') ...[('Online','Online'),('Credit','Credit'),('Advance','Advance'),('Exchange','Exchange')]],
            (value) => payment = value),
        ];
        final clear = hasExtraFilters
            ? TextButton.icon(
                key: const ValueKey('report-clear-filters'),
                onPressed: busy ? null : () => _applyFilter(() {
                  category = '';
                  supplier = '';
                  cashier = '';
                  payment = '';
                }),
                icon: const Icon(Icons.filter_alt_off_outlined),
                label: const Text('Clear filters'),
              )
            : null;
        final tools = <Widget>[
          // WS-F: GSTR-1 and Tally, for the accountant.
          if (app.isManager) OutlinedButton.icon(onPressed: () => showAccountingExports(context, range: range),
              icon: const Icon(Icons.account_balance_outlined), label: const Text('GST & Tally')),
          if (name == 'tenders' && app.isManager && app.settings['currency'] == 'INR')
            OutlinedButton.icon(onPressed: busy ? null : () => compareTenderStatement(context, range: range, method: payment),
              icon: const Icon(Icons.compare_arrows), label: const Text('Compare provider CSV')),
        ];
        // Phones: the filters fold behind one button, so the figures show
        // right under Run report instead of below four full-width dropdowns.
        if (MediaQuery.sizeOf(context).width < 600 && filterFields.isNotEmpty) {
          final active = [category, supplier, cashier, payment].where((v) => v.isNotEmpty).length;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
              OutlinedButton.icon(
                key: const ValueKey('report-filters-toggle'),
                onPressed: () => setState(() => filtersOpen = !filtersOpen),
                icon: Icon(filtersOpen ? Icons.expand_less : Icons.tune),
                label: Text(active == 0 ? 'Filters' : 'Filters ($active)'),
              ),
              ...tools,
              ?clear,
            ]),
            if (filtersOpen) ...[
              const SizedBox(height: 10),
              Wrap(key: const ValueKey('report-filter-fields'), spacing: 10, runSpacing: 10, children: filterFields),
            ],
          ]);
        }
        return Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          ...filterFields,
          ?clear,
          ...tools,
        ]);
      }),
      if (errorMessage != null)
        Padding(
          key: const ValueKey('report-error'),
          padding: const EdgeInsets.only(top: 12),
          child: Wrap(spacing: 12, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(errorMessage!, style: TextStyle(color: scheme.error)),
            OutlinedButton.icon(
              onPressed: busy ? null : () => run(nextPage: page, continuing: page > 0),
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ]),
        ),
      if (report != null && hasExtraFilters)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('Filtered: ${[
            if (category.isNotEmpty) category,
            if (supplier.isNotEmpty) app.list('suppliers').where((s) => '${s['id']}' == supplier).map((s) => '${s['name']}').firstOrNull ?? 'supplier',
            if (cashier.isNotEmpty) app.userName(cashier),
            if (payment.isNotEmpty) payment,
          ].join(' · ')}', style: Theme.of(context).textTheme.bodySmall),
        ),
      // QA #12: a clear prompt instead of a blank area before the first run.
      if (report == null && !busy && errorMessage == null)
        Padding(
          key: const ValueKey('report-empty-prompt'),
          padding: const EdgeInsets.symmetric(vertical: 32),
          child: Column(children: [
            Icon(Icons.bar_chart, size: 40, color: scheme.outline),
            const SizedBox(height: 8),
            Text('Press Run report to see ${reportTitle(name).toLowerCase()} for $period.', textAlign: TextAlign.center),
          ]),
        ),
      if (report != null) ...[
        const SizedBox(height: 12),
        Text('$branch · ${report!['timeZone'] == 'Asia/Kolkata' ? 'IST' : 'UTC'} · Confirmed transactions${rowHint == null ? '' : ' · $rowHint'}'),
        if (name == 'tenders') const Text('Invoice collections include cash after change, Card, UPI and prepaid website sales. Credit, advance use and exchanges settle bills separately. Later account collections appear in the party ledger.'),
        if (salesKpiReports.contains(name))
          Text(salesKpiDefinitions, key: const ValueKey('kpi-definitions'), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 10),
        LayoutBuilder(builder: (context, c) {
          final phone = c.maxWidth < 600;
          final width = phone ? (c.maxWidth - 12) / 2 : 200.0;
          return Wrap(spacing: 12, runSpacing: 12, children: [
            for (final e in (report!['totals'] as Map? ?? {}).entries)
              SizedBox(width: width, child: Metric(columnLabel('${e.key}'), cell('${e.key}', e.value))),
          ]);
        }),
        if ((report!['pendingConflicts'] ?? 0) > 0)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('${report!['pendingConflicts']} offline sale conflict(s) await review and are excluded.'),
          ),
        if (reportCharts[name] case final spec?) ...[
          const SizedBox(height: 16),
          ReportChart(
            spec: spec,
            rows: rows,
            money: (v) => app.money(v),
            label: (v) => spec.labelKey == 'userId' ? app.userName('$v') : cell(spec.labelKey, v),
          ),
        ],
        const SizedBox(height: 16),
        DataGrid(
          key: ValueKey('grid-$name'),
          storageKey: 'report-$name',
          rows: rows,
          pageSize: serverPaged && totalRows > pageSize ? pageSize : 25,
          totalRows: serverPaged && totalRows > pageSize ? totalRows : null,
          page: serverPaged && totalRows > pageSize ? page : 0,
          onPage: serverPaged && totalRows > pageSize ? (next) {
            if (!busy) goToPage(next);
          } : null,
          empty: 'No rows for this period.',
          onRowTap: name == 'shifts'
              ? (r) {
                  if (r['id'] != null) showShiftSummary(context, r);
                }
              : canOpenDocument
                  ? (r) {
                      final credit = app.list('returns').where((item) =>
                          (r['returnId'] != null && item['id'] == r['returnId']) ||
                          (r['document'] ?? r['number']) != null && item['number'] == (r['document'] ?? r['number'])).firstOrNull;
                      final invoice = app.list('invoices').where((i) => i['id'] == r['invoiceId']).firstOrNull;
                      if (credit != null) {
                        showReceipt(context, credit);
                      } else if (invoice != null) {
                        showReceipt(context, invoice);
                      }
                    }
                  : canOpenPart
                      ? (r) {
                          final part = app.productById('${r['productId']}');
                          if (part != null) editProduct(context, part);
                        }
                      : null,
          columns: [
            for (final k in keys)
              GridColumn(k, columnLabel(k), numeric: r0Numeric(rows, k), text: (r) => cell(k, r[k]),
                  sortValue: (k == 'cashierId' || k == 'userId') ? (r) => app.userName('${r[k]}') : null,
                  visible: visibleKeys.contains(k),
                  width: const {'date', 'openedAt', 'closedAt', 'createdAt', 'reason', 'name'}.contains(k) ? 180 : null),
          ],
        ),
      ],
    ]);
  }

  bool r0Numeric(List<Json> rows, String key) => rows.any((r) => r[key] is num);
}
