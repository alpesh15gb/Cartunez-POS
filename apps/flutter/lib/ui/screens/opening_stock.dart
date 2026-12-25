import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/api.dart';
import '../../core/billing.dart';
import '../../core/label_printer.dart';
import '../../core/opening_stock_printer.dart';
import '../../main.dart';
import '../../state/app_state.dart';
import '../barcode_scan.dart';
import '../widgets.dart';
import 'inventory.dart' show editBin;
import 'opening_stock_quick_entry.dart';

const _path = '/opening-stock';

Future<dynamic> _post(
  AppState app,
  String path,
  Json body, {
  String? transactionId,
}) async {
  final session = app.session;
  final payload = {...body, 'transactionId': transactionId ?? uuid()};
  try {
    return await app.api('$_path$path', body: payload);
  } on OfflineError {
    if (!identical(session, app.session)) rethrow;
    return app.api('$_path$path', body: payload);
  }
}

class OpeningStockScreen extends StatefulWidget {
  const OpeningStockScreen({super.key});

  @override
  State<OpeningStockScreen> createState() => _OpeningStockScreenState();
}

class _OpeningStockScreenState extends State<OpeningStockScreen> {
  Timer? _timer;
  Json _overview = {};
  Json? _shelf;
  List<Json> _jobs = [];
  final _newProducts = <String, Json>{};
  String? _problem;
  bool _busy = false;
  int _loadVersion = 0;

  String? get _shelfId => _shelf?['id'] as String?;
  List<Json> get _lines => (_shelf?['lines'] as List? ?? []).cast<Json>();
  bool get _confirmed => _shelf?['status'] == 'confirmed';
  bool get _hasDraft =>
      !_confirmed && _lines.any((line) => line['posted'] != true);

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
    _timer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (!_busy) unawaited(_refresh());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh({String? shelfId}) async {
    final app = context.appRead;
    final load = ++_loadVersion;
    final selected = shelfId ?? _shelfId;
    try {
      final overview = await app.api(_path) as Json;
      final detail = selected == null
          ? null
          : await app.api('$_path/${Uri.encodeComponent(selected)}') as Json;
      if (!mounted || load != _loadVersion) return;
      setState(() {
        _overview = overview;
        _problem = null;
        if (detail != null) {
          _shelf = detail['shelf'] as Json;
          _jobs = (detail['jobs'] as List).cast<Json>();
        }
      });
    } catch (error) {
      if (mounted && load == _loadVersion)
        setState(() => _problem = errorText(error));
    }
  }

  Future<void> _run(Future<void> Function() operation) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await operation();
    } catch (error) {
      if (mounted) context.appRead.toast(errorText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openShelf(String binId) => _run(() async {
    final app = context.appRead;
    await app.api('$_path/start', body: {'binId': binId});
    if (mounted) await _refresh(shelfId: binId);
  });

  Iterable<Json> _matches(AppState app, String query) {
    final text = query.trim().toLowerCase();
    final seen = <String>{};
    return [
      ...app.findByCode(query),
      ..._newProducts.values,
      ...app.stockParts,
    ].where((p) {
      if (p['type'] == 'service' ||
          p['onlineOnly'] == true ||
          !seen.add(p['id'] as String))
        return false;
      return text.isEmpty ||
          [
            p['name'],
            p['sku'],
            p['partNumber'],
            p['brand'],
            ...(p['barcodes'] as List? ?? []),
            ...(p['oemReferences'] as List? ?? []),
            ...(p['supplierReferences'] as List? ?? []),
          ].any(
            (value) => value != null && '$value'.toLowerCase().contains(text),
          );
    });
  }

  Future<void> _saveAndPrint(Json body, String transactionId) async {
    if (_busy)
      throw FormProblem('Wait for the current shelf action to finish.');
    final app = context.appRead;
    final shelfId = _shelfId!;
    setState(() => _busy = true);
    try {
      final result = await _post(
        app,
        '/${Uri.encodeComponent(shelfId)}/save-print',
        body,
        transactionId: transactionId,
      ) as Json;
      if (!mounted) return;
      final product = result['product'] as Json;
      final line = result['line'] as Json;
      final job = result['job'] as Json;
      final copies = job['copies'];
      setState(() {
        _loadVersion++;
        _newProducts[product['id'] as String] = product;
        _shelf = {
          ..._shelf!,
          'lines': [
            ..._lines.where((entry) => entry['productId'] != line['productId']),
            line,
          ],
        };
        _jobs = [
          job,
          ..._jobs.where((entry) => entry['id'] != job['id']),
        ].take(30).toList();
      });
      app.toast(
        '${line['name']} saved · $copies ${copies == 1 ? 'label' : 'labels'} queued',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pick({bool noBarcode = false}) async {
    final app = context.appRead;
    var barcode = '';
    if (!noBarcode) {
      barcode = await requestBarcode(context) ?? '';
      if (!mounted || barcode.isEmpty) return;
      final exact = {
        for (final product in [
          ...app.findByCode(barcode),
          ..._newProducts.values.where(
            (p) =>
                p['sku'] == barcode ||
                (p['barcodes'] as List? ?? []).contains(barcode),
          ),
        ])
          product['id']: product,
      };
      if (exact.length == 1) return _enter(product: exact.values.single);
    }
    if (!mounted) return;
    var query = barcode;
    final choice = await showDialog<Json>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(
            noBarcode ? 'Find by part number or name' : 'Match scanned barcode',
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: query,
                  autofocus: true,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Part number, barcode or name',
                  ),
                  onChanged: (value) => update(() => query = value),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final p in _matches(app, query).take(12))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('${p['name']}'),
                          subtitle: Text(
                            [p['sku'], p['brand'], p['partNumber']]
                                .where((v) => v != null && '$v'.isNotEmpty)
                                .join(' · '),
                          ),
                          onTap: () => Navigator.pop(dialog, p),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, <String, dynamic>{}),
              child: const Text('Add new product'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    final partHint = query.trim();
    await _enter(
      product: choice.isEmpty ? null : choice,
      barcode: barcode,
      noBarcode: noBarcode,
      partNumber: noBarcode && RegExp(r'^\S*\d\S*$').hasMatch(partHint)
          ? partHint
          : '',
    );
  }

  Future<void> _enter({
    Json? product,
    Json? saved,
    String barcode = '',
    String partNumber = '',
    bool noBarcode = false,
  }) async {
    final app = context.appRead;
    final shelfId = _shelfId;
    if (shelfId == null) return;
    saved ??= _lines
        .where((line) => line['productId'] == product?['id'])
        .firstOrNull;
    if (saved?['posted'] == true) {
      app.toast('Opening stock is already posted for ${saved!['name']}.');
      return;
    }
    final prior = saved;
    final productId = saved?['productId'] ?? product?['id'];
    final existing =
        product ??
        app.productById(productId as String?) ??
        _newProducts[productId];
    final isNew = productId == null;
    final transactionId = uuid();
    final result = await showFormDialog<Json>(
      context,
      title: isNew
          ? 'Add new product'
          : '${saved?['name'] ?? existing?['name']}',
      submit: 'Save to shelf',
      header: Text(app.locationName(shelfId)),
      fields: [
        if (isNew) ...[
          const FieldSpec('name', 'Product name', required: true),
          FieldSpec(
            'partNumber',
            'Manufacturer part number',
            value: partNumber,
          ),
          const FieldSpec('brand', 'Brand'),
          FieldSpec(
            'barcode',
            'Manufacturer barcode',
            value: barcode,
            barcodeInput: true,
            advanced: barcode.isEmpty,
            help: 'Leave blank to generate an in-store barcode.',
          ),
        ],
        FieldSpec(
          'quantity',
          'Total units on this shelf',
          kind: FieldKind.number,
          value: prior?['quantity'] ?? 1,
          required: true,
        ),
        FieldSpec(
          'copies',
          'Label copies for this shelf',
          kind: FieldKind.number,
          value: prior?['copies'],
          help: noBarcode
              ? 'Blank uses the counted quantity for products without a barcode.'
              : 'Blank queues no labels.',
        ),
        if (isNew) ...[
          const FieldSpec(
            'retailPrice',
            'Selling price',
            kind: FieldKind.money,
            advanced: true,
            help: 'Leave blank for manager review before selling.',
          ),
          const FieldSpec(
            'cost',
            'Unit cost',
            kind: FieldKind.money,
            advanced: true,
          ),
          const FieldSpec('category', 'Category', advanced: true),
          if (app.gst) const FieldSpec('hsnSac', 'HSN / SAC', advanced: true),
          if (!app.noTax)
            const FieldSpec(
              'taxRate',
              'Tax rate (%)',
              kind: FieldKind.money,
              advanced: true,
            ),
          const FieldSpec(
            'serialTracked',
            'Track serial numbers',
            kind: FieldKind.toggle,
            advanced: true,
          ),
        ],
        if (isNew ||
            existing?['serialTracked'] == true ||
            (prior?['serials'] as List? ?? []).isNotEmpty)
          FieldSpec(
            'serials',
            'Serial numbers',
            kind: FieldKind.multiline,
            advanced: isNew,
            value: (prior?['serials'] as List? ?? []).join('\n'),
            help: 'One serial per unit, on separate lines.',
          ),
      ],
      onSubmit: (values) async {
        final copies = values.remove('copies');
        final quantity = values.remove('quantity');
        final serials = '${values.remove('serials') ?? ''}'
            .split(RegExp(r'[\r\n,]+'))
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)
            .toList();
        values.removeWhere((_, value) => value == '');
        for (final field in ['retailPrice', 'cost', 'taxRate']) {
          if (values[field] case final String input)
            values[field] = parsePaymentAmount(input);
        }
        return await _post(app, '/${Uri.encodeComponent(shelfId)}/line', {
          if (productId != null) 'productId': productId,
          if (prior != null) 'previousQuantity': prior['quantity'],
          if (isNew) 'product': values,
          'quantity': quantity,
          if (copies != '' && copies != null)
            'copies': copies
          else if (noBarcode && values['barcode'] == null)
            'copies': quantity,
          'serials': serials,
        }, transactionId: transactionId) as Json;
      },
    );
    if (!mounted || result == null) return;
    final savedProduct = result['product'] as Json;
    _newProducts[savedProduct['id'] as String] = savedProduct;
    final line = result['line'] as Json;
    app.toast(
      '${line['name']} saved · ${line['code']}${line['needsReview'] == true ? ' · review selling details in Parts' : ''}',
    );
    await _refresh();
  }

  Future<void> _remove(Json line) async {
    final okay = await _ask(
      'Remove shelf line?',
      'Remove ${line['name']} from this draft count?',
      'Remove',
    );
    if (!mounted || !okay) return;
    await _change('/line', {
      'productId': line['productId'],
      'previousQuantity': line['quantity'],
      'remove': true,
    });
  }

  Future<bool> _ask(String title, String message, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _change(String suffix, Json body) => _run(() async {
    final app = context.appRead;
    final shelfId = _shelfId!;
    await _post(app, '/${Uri.encodeComponent(shelfId)}$suffix', body);
    if (!mounted) return;
    await _refresh();
    if (suffix == '/confirm') {
      app.toast('Opening stock posted.');
      unawaited(app.sync(afterMutation: true));
    }
    if (suffix == '/print') app.toast('Labels queued for the Windows printer.');
  });

  Future<void> _printOne(Json line) async {
    final app = context.appRead;
    final shelfId = _shelfId!;
    final transactionId = uuid();
    final result = await showFormDialog<Json>(
      context,
      title: 'Print ${line['name']}',
      submit: 'Send to Windows printer',
      fields: [
        FieldSpec(
          'copies',
          'Label copies',
          kind: FieldKind.number,
          value: line['copies'] == 0 ? 1 : line['copies'],
          required: true,
        ),
      ],
      onSubmit: (v) async => await _post(
        app,
        '/${Uri.encodeComponent(shelfId)}/print',
        {'productId': line['productId'], 'copies': v['copies']},
        transactionId: transactionId,
      ) as Json,
    );
    if (mounted && result != null) {
      app.toast('Labels queued for the Windows printer.');
      await _refresh();
    }
  }

  Future<void> _printer() => _run(() async {
    final app = context.appRead;
    final printers = await installedPrinters();
    if (!mounted) return;
    if (printers.isEmpty)
      throw FormProblem('Install the Zebra printer in Windows first.');
    final zebra = printers
        .where((name) => name.toLowerCase().contains('zdesigner'))
        .firstOrNull;
    final name = openingPrinterName(app) ?? zebra;
    final picked = await showFormDialog<String>(
      context,
      title: 'Windows label printer',
      header: const Text(
        'Use the installed Zebra ZPL printer. Opening Stock uses 50 × 30 mm at 203 dpi.',
      ),
      submit: 'Connect printer',
      fields: [
        FieldSpec(
          'name',
          'Installed printer',
          kind: FieldKind.select,
          value: name,
          options: [for (final p in printers) (p, p)],
          required: true,
        ),
      ],
      onSubmit: (v) async {
        final printer = v['name'] as String;
        final session = app.session!;
        final device = app.openingPrinter['device'] as String? ?? uuid();
        await _post(app, '/printer', {'device': device, 'name': printer});
        await app.saveOpeningPrinter({
          'device': device,
          'name': printer,
          'api': session.api,
          'organization': session.organizationId,
          'branch': session.branchId,
        });
        return printer;
      },
    );
    if (mounted && picked != null) await _refresh();
  });

  Future<void> _testPrint(String name) async {
    if (!await _ask(
          'Print one test label?',
          'Send a 50 × 30 mm sample to $name.',
          'Print test',
        ) ||
        !mounted)
      return;
    await _run(() async {
      await printRawToInstalled(
        name,
        openingLabelZpl([
          {'name': 'Cartunez test label', 'code': 'CT-12345678', 'copies': 1},
        ]),
      );
      if (mounted) context.appRead.toast('Test label sent to Windows.');
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final saved = {
      for (final shelf in (_overview['shelves'] as List? ?? []).cast<Json>())
        shelf['id']: shelf,
    };
    final printer = _overview['printer'] as Json?;
    final seen = DateTime.tryParse('${printer?['lastSeen'] ?? ''}');
    final active =
        seen != null &&
        DateTime.now().difference(seen) < const Duration(seconds: 75);
    final localName = openingPrinterName(app);
    final muted = Theme.of(context).textTheme.bodySmall;
    return _readableWidth(ListView(
      shrinkWrap: true,
      primary: false,
      padding: const EdgeInsets.only(bottom: 14),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Icon(Icons.print_outlined, size: 18, color: muted?.color),
            Text(
              printer == null
                  ? 'Windows label printer has not been connected.'
                  : '${printer['name']} · ${active ? 'Ready' : 'Waiting for Windows'} · 50 × 30 mm',
              style: muted,
            ),
            if (canPrintToInstalledPrinter && app.isManager) ...[
              OutlinedButton(
                onPressed: _busy ? null : _printer,
                child: const Text('Connect Windows printer'),
              ),
              if (localName != null)
                TextButton(
                  onPressed: _busy ? null : () => _testPrint(localName),
                  child: const Text('Print test label'),
                ),
            ],
            IconButton(
              tooltip: 'Refresh',
              onPressed: _busy ? null : () => _refresh(),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (_problem != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              _problem!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (_shelf == null) ...[
          const SizedBox(height: 12),
          Text(
            'Choose a showcase shelf',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const Text(
            'Opening Stock adds the first recorded quantity for each product in a bin.',
          ),
          if (app.sellableBins.isEmpty)
            const Text('Add a sellable bin for your first showcase shelf.'),
          const SizedBox(height: 10),
          if (app.sellableBins.isNotEmpty)
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final (i, bin) in app.sellableBins.indexed) ...[
                    if (i > 0) const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.shelves),
                      title: Text(
                        app.binName(bin),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(switch (saved[bin['id']]) {
                        final Json s =>
                          '${s['count']} products${(s['pending'] as int? ?? 0) > 0 ? ' · Draft counts' : ''}',
                        _ => 'Start opening stock',
                      }),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _busy
                          ? null
                          : () => _openShelf(bin['id'] as String),
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => editBin(context, {}),
            icon: const Icon(Icons.add),
            label: const Text('Add showcase bin'),
          ),
        ] else ...[
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _loadVersion++;
                      _shelf = null;
                      _jobs = [];
                    }),
              icon: const Icon(Icons.arrow_back),
              label: const Text('All shelves'),
            ),
          ),
          Text(
            app.locationName(_shelfId),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text(
            '${_lines.length} products · ${_lines.fold<int>(0, (sum, line) => sum + (line['quantity'] as int))} units'
            '${_hasDraft ? ' · Draft counts' : ''}',
          ),
          const SizedBox(height: 8),
          if (app.isManager)
            OpeningStockQuickEntry(
              key: ValueKey(_shelfId),
              gst: app.gst,
              busy: _busy,
              onSave: _saveAndPrint,
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!_confirmed) ...[
                FilledButton.icon(
                  onPressed: _busy ? null : () => _pick(),
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Scan barcode'),
                ),
                OutlinedButton(
                  onPressed: _busy ? null : () => _pick(noBarcode: true),
                  child: const Text('No barcode'),
                ),
                if (app.isManager && _hasDraft)
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            if (await _ask(
                                  'Confirm opening stock?',
                                  'Post the saved quantities to this shelf.',
                                  'Confirm shelf',
                                ) &&
                                mounted) {
                              await _change('/confirm', {});
                            }
                          },
                    child: const Text('Confirm shelf'),
                  )
                else if (!app.isManager && _hasDraft)
                  const Text('A manager can confirm this shelf.'),
              ],
              if (_confirmed)
                FilledButton.icon(
                  onPressed: _busy ? null : () => _change('/print', {}),
                  icon: const Icon(Icons.print_outlined),
                  label: const Text('Print shelf labels'),
                ),
            ],
          ),
          if (_lines.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('No products counted yet.'),
            ),
          for (final line in _lines.reversed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${line['name']}'),
              subtitle: Text(
                '${line['code']} · ${line['quantity']} units · ${line['copies']} labels'
                '${line['needsReview'] == true && app.productById(line['productId'] as String)?['salesStopped'] != false ? ' · Review selling details in Parts' : ''}',
              ),
              trailing: PopupMenuButton<String>(
                enabled: !_busy,
                onSelected: (action) {
                  switch (action) {
                    case 'edit':
                      _enter(saved: line);
                    case 'remove':
                      _remove(line);
                    case 'print':
                      _printOne(line);
                  }
                },
                itemBuilder: (_) => [
                  if (!_confirmed && line['posted'] != true)
                    const PopupMenuItem(
                      value: 'edit',
                      child: Text('Edit count'),
                    ),
                  if (!_confirmed && line['posted'] != true)
                    const PopupMenuItem(
                      value: 'remove',
                      child: Text('Remove line'),
                    ),
                  const PopupMenuItem(value: 'print', child: Text('Print now')),
                ],
              ),
            ),
          if (_jobs.isNotEmpty) ...[
            const Divider(),
            Text(
              'Recent print jobs',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final job in _jobs)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${job['copies']} labels · ${switch (job['status']) {
                    'queued' => 'Queued',
                    'sending' => 'Sending',
                    'sent' => 'Sent to printer',
                    'failed' => 'Failed',
                    _ => 'Check printer before reprinting',
                  }}',
                ),
                subtitle: Text(
                  [
                        '${formatDate(job['createdAt'], inTimeZone: app.businessTime)}',
                        job['error'],
                      ]
                      .where((value) => value != null && '$value'.isNotEmpty)
                      .join(' · '),
                ),
                trailing:
                    const {
                      'sent',
                      'failed',
                      'check-printer',
                    }.contains(job['status'])
                    ? TextButton(
                        onPressed: _busy
                            ? null
                            : () async {
                                if (await _ask(
                                      'Reprint labels?',
                                      'Check what came out of the Zebra before sending these labels again.',
                                      'Reprint',
                                    ) &&
                                    mounted) {
                                  await _change('/print', {'jobId': job['id']});
                                }
                              },
                        child: const Text('Reprint'),
                      )
                    : null,
              ),
          ],
        ],
      ],
    ));
  }

  /// A readable column on wide screens, lined up with the tabs above it.
  Widget _readableWidth(Widget child) => Align(
    alignment: Alignment.topLeft,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 820),
      child: child,
    ),
  );
}
