// WS-B: Returns desk. Find the original bill (invoice number or scanned receipt,
// phone number or serial), choose what comes back and where it goes (shelf,
// damaged bin or supplier warranty), then settle: exchange at the counter,
// refund through the shift, or store credit on the customer's account.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/billing.dart';
import '../../main.dart';
import '../../state/app_state.dart';
import '../barcode_scan.dart';
import '../screens/receipt.dart';
import '../theme.dart';
import '../widgets.dart';
import 'exchange.dart';

const dispositionLabels = {
  'restock': 'Back on the shelf',
  'damaged': 'Damaged',
  'rma': 'Supplier warranty (RMA)',
};

int _ratio(int value, int numerator, int denominator) =>
    ((BigInt.from(value) * BigInt.from(numerator) + BigInt.from(denominator ~/ 2)) ~/ BigInt.from(denominator)).toInt();

/// Credit for returning [qty] more units of a looked-up line (same rule as the server).
int creditFor(Json line, int qty) {
  final lineQty = (line['qty'] ?? 0) as int;
  if (qty <= 0 || lineQty <= 0) return 0;
  final returned = (line['returnedQty'] ?? 0) as int;
  final value = _ratio((line['refundable'] ?? 0) as int, returned + qty, lineQty) - ((line['refundedSoFar'] ?? 0) as int);
  return value < 0 ? 0 : value;
}

Future<List<Json>> findReturnable(AppState app, String query) async {
  final result = await app.api('/returns/lookup?q=${Uri.encodeQueryComponent(query.trim())}');
  return [for (final row in result as List) Map<String, dynamic>.from(row as Map)];
}

int _returnableUnits(Json invoice) => (invoice['lines'] as List).fold<int>(
      0, (total, line) => total + ((line['returnableQty'] ?? 0) as int));

bool _canReturn(Json invoice) => invoice['voided'] != true && _returnableUnits(invoice) > 0;

/// Orders › Returns & exchange.
class ReturnsPage extends StatefulWidget {
  const ReturnsPage({super.key});
  @override
  State<ReturnsPage> createState() => _ReturnsPageState();
}

class _ReturnsPageState extends State<ReturnsPage> {
  final query = TextEditingController();
  List<Json>? results;
  String? error;
  bool busy = false;
  int _searchRequest = 0;

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  Future<void> _find([String? text]) async {
    if (!mounted) return;
    if (text != null) query.text = text;
    final app = context.appRead;
    final request = ++_searchRequest;
    final queryText = query.text.trim();
    final problem = !app.online ? 'Reconnect to look up bills for a return.'
        : queryText.length < 2 ? 'Enter the invoice number, phone number or serial number.' : null;
    setState(() {
      busy = problem == null;
      error = problem;
      results = null;
    });
    if (problem != null) return;
    try {
      final found = await findReturnable(app, queryText);
      if (mounted && request == _searchRequest) setState(() => results = found);
    } catch (e) {
      if (mounted && request == _searchRequest) setState(() => error = errorText(e));
    } finally {
      if (mounted && request == _searchRequest) setState(() => busy = false);
    }
  }

  Future<void> _return(Json invoice) {
    final request = _searchRequest;
    return startReturn(context, invoice, onRecorded: () {
      if (mounted && request == _searchRequest) unawaited(_find());
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final rows = results;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Find the original bill', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: TextField(
            controller: query,
            autofocus: true,
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              labelText: 'Invoice number, receipt barcode, phone or serial',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (_) {
              _searchRequest++;
              if (busy || error != null || results != null) {
                setState(() {
                  busy = false;
                  error = null;
                  results = null;
                });
              }
            },
            onSubmitted: (_) => _find(),
          ),
        ),
        FilledButton.icon(onPressed: busy || !app.online ? null : _find, icon: const Icon(Icons.search), label: const Text('Find bill')),
        if (supportsBarcodeCamera)
          OutlinedButton.icon(
            onPressed: busy || !app.online
                ? null
                : () async {
                    final code = await requestBarcode(context);
                    if (code != null && code.trim().isNotEmpty) await _find(code);
                  },
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('Scan receipt'),
          ),
      ]),
      if (!app.online)
        const Padding(padding: EdgeInsets.only(top: 8), child: Text('Reconnect to look up bills for a return.')),
      if (error != null && app.online)
        Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: const TextStyle(color: Brand.danger))),
      const SizedBox(height: 16),
      if (busy) const LinearProgressIndicator(),
      if (rows != null)
        DataList(
          rows: rows,
          empty: app.role == 'cashier'
              ? 'No matching bill in the last 180 days. Ask a manager about older receipts.'
              : 'No bill found. Check the number, or try the customer\'s phone number.',
          onTap: rows.any(_canReturn) ? (row) { if (_canReturn(row)) _return(row); } : null,
          columns: [
            Col('Invoice', (r) => Text('${r['number']}', style: const TextStyle(fontWeight: FontWeight.w700))),
            Col('Date', (r) => Text(formatDocumentDate(app, r))),
            Col('Customer', (r) => Text('${r['customer']?['name'] ?? 'Walk-in'}')),
            Col('Returnable', (r) {
              final left = _returnableUnits(r);
              return r['voided'] == true ? const StatusChip('Voided') : left == 0 ? const StatusChip('Returned') : Text('$left item(s)');
            }),
            Col('Total', (r) => Text(app.money(r['total'] as num)), numeric: true),
          ],
          actions: (r) => [
            if (_canReturn(r)) OutlinedButton(onPressed: () => _return(r), child: const Text('Return items')),
          ],
        ),
    ]);
  }
}

/// Opens the return form for a looked-up bill. A refund or store credit shows
/// the credit note (print or share); an exchange goes to the counter.
Future<void> startReturn(BuildContext context, Json invoice, {VoidCallback? onRecorded}) async {
  final app = context.appRead;
  if (invoice['voided'] == true) return app.toast('This invoice was voided. Nothing on it can be returned.');
  if (_returnableUnits(invoice) == 0) {
    return app.toast('Everything on this invoice has already been returned.');
  }
  final outcome = await showDialog<Object>(
    context: context,
    builder: (_) => AppScope(state: app, child: ReturnDialog(invoice: invoice)),
  );
  if (!context.mounted) return;
  if (outcome == 'exchange') {
    GoRouter.maybeOf(context)?.go('/counter');
  } else if (outcome is Map) {
    onRecorded?.call();
    await showReceipt(context, Map<String, dynamic>.from(outcome));
  }
}

bool _openingInvoiceReturn = false;

/// Opens a return from an invoice already on this device (Invoices list).
Future<void> startReturnForInvoice(BuildContext context, Json invoice) async {
  if (_openingInvoiceReturn) return;
  final app = context.appRead;
  if (!app.online) return app.toast('Reconnect to take a return.');
  _openingInvoiceReturn = true;
  try {
    final found = (await findReturnable(app, '${invoice['number']}')).where((r) => r['id'] == invoice['id']);
    if (!context.mounted) return;
    if (found.isEmpty) return app.toast('That invoice could not be found on the server.');
    await startReturn(context, found.first);
  } catch (e) {
    app.toast(errorText(e));
  } finally {
    _openingInvoiceReturn = false;
  }
}

class ReturnDialog extends StatefulWidget {
  const ReturnDialog({super.key, required this.invoice});
  final Json invoice;
  @override
  State<ReturnDialog> createState() => ReturnDialogState();
}

class ReturnDialogState extends State<ReturnDialog> {
  final transactionId = uuid();
  final qty = <String, int>{};
  final disposition = <String, String>{};
  final supplier = <String, String>{};
  final serials = <String, Set<String>>{};
  final reason = TextEditingController();
  final approval = TextEditingController();
  // QA #7: refund vs exchange is an explicit choice (null until the cashier picks one).
  String? settle;
  // QA #3: defaults to how the bill was paid; [originalTender] sends no refundType
  // so the server pays each tender back by itself (returns.ts refundBreakdown).
  late String refundType;
  final refundReference = TextEditingController();
  final referencesByMethod = <String, String>{};
  bool busy = false;
  String? error;

  List<Json> get lines => [
        for (final l in widget.invoice['lines'] as List)
          if (((l['returnableQty'] ?? 0) as int) > 0) Map<String, dynamic>.from(l as Map),
      ];
  bool get hasCustomer => '${widget.invoice['customerId'] ?? ''}'.isNotEmpty;
  bool get onlyAccount => funding.isNotEmpty && funding.every((t) => t == 'Credit' || t == 'Advance');
  Set<String> get funding => {
    ...paidBy.keys,
    for (final t in widget.invoice['tenders'] as List? ?? [])
      if (!_refundMethods.contains(t['type']) && (t['amount'] ?? 0) > 0) '${t['type']}',
  };

  static const originalTender = 'original';
  static const _refundMethods = ['Cash', 'Card', 'UPI'];

  /// What each paying tender of the bill brought in (cash net of change), Cash/Card/UPI only.
  Map<String, int> get paidBy {
    final out = <String, int>{};
    for (final t in widget.invoice['tenders'] as List? ?? []) {
      final type = '${t['type']}';
      if (_refundMethods.contains(type)) out[type] = (out[type] ?? 0) + ((t['amount'] ?? 0) as num).toInt();
    }
    final change = ((widget.invoice['change'] ?? 0) as num).toInt();
    if (change > 0 && out.containsKey('Cash')) out['Cash'] = out['Cash']! - change;
    out.removeWhere((_, v) => v <= 0);
    return out;
  }

  /// Methods offered in "Refund by": the shop's Cash/Card/UPI tenders plus whatever paid this bill.
  List<String> get refundMethods {
    final app = context.appRead;
    return [for (final t in _refundMethods) if (app.tenderTypes.contains(t) || paidBy.containsKey(t)) t];
  }

  @override
  void initState() {
    super.initState();
    final paid = paidBy;
    final methods = refundMethods;
    refundType = funding.length > 1 || (paid.isEmpty && funding.isNotEmpty)
        ? originalTender
        : paid.length == 1
            ? paid.keys.first
            : methods.contains('Cash') || methods.isEmpty
                ? 'Cash'
                : methods.first;
    if (onlyAccount && hasCustomer) settle = 'credit';
    final all = lines;
    for (final l in all) {
      disposition['${l['lineId']}'] = 'restock';
      supplier['${l['lineId']}'] = '${l['supplierId'] ?? ''}';
      serials['${l['lineId']}'] = {};
      if (all.length == 1 && (l['serials'] as List? ?? []).isEmpty) qty['${l['lineId']}'] = 1;
    }
  }

  @override
  void dispose() {
    reason.dispose();
    approval.dispose();
    refundReference.dispose();
    super.dispose();
  }

  bool _serialised(Json l) => (l['serials'] as List? ?? []).isNotEmpty;
  int _qty(Json l) => _serialised(l) ? serials['${l['lineId']}']!.length : qty['${l['lineId']}'] ?? 0;
  int get credit => lines.fold(0, (n, l) => n + creditFor(l, _qty(l)));

  List<Json> _chosen() => [
        for (final l in lines)
          if (_qty(l) > 0)
            {
              'lineId': l['lineId'],
              'productId': l['productId'],
              'name': l['name'],
              'quantity': _qty(l),
              'disposition': disposition['${l['lineId']}'],
              if (l['onlineOnly'] == true) 'onlineOnly': true,
              'serials': serials['${l['lineId']}']!.toList(),
              if (disposition['${l['lineId']}'] == 'rma' && supplier['${l['lineId']}']!.isNotEmpty) 'supplierId': supplier['${l['lineId']}'],
              'credit': creditFor(l, _qty(l)),
            },
      ];

  Future<void> _submit() async {
    final app = context.appRead;
    final chosen = _chosen();
    setState(() => error = null);
    if (chosen.isEmpty) return setState(() => error = 'Choose at least one item coming back.');
    if (settle == null) return setState(() => error = 'Choose how to settle the return.');
    for (final c in chosen) {
      if (c['disposition'] == 'rma' && c['supplierId'] == null) {
        return setState(() => error = 'Choose the supplier to claim the warranty on ${c['name']} from.');
      }
    }
    if (settle == 'exchange') {
      final draft = app.cart;
      final existing = exchangeReturns(app.cart);
      if (existing.isNotEmpty && existing.first['invoiceId'] != widget.invoice['id']) {
        final replace = await confirm(context, 'Replace the exchange?',
            'The counter already has items coming back from ${existing.first['invoiceNumber']}. Exchange items from one bill at a time.',
            action: 'Replace');
        if (!replace || !mounted) return;
      }
      final invoiceCustomerId = '${widget.invoice['customerId'] ?? ''}';
      final currentCustomerId = '${draft['customerId'] ?? ''}';
      if (currentCustomerId.isNotEmpty && currentCustomerId != invoiceCustomerId) {
        final currentName = app.customerById(currentCustomerId)?['name'] ?? 'the selected customer';
        final invoiceName = widget.invoice['customer']?['name'] ?? 'Walk-in';
        final switchCustomer = await confirm(context, 'Use the original bill customer?',
            'An exchange must use the same customer as the original bill. Switch from $currentName to $invoiceName, including any replacement items already on the counter.',
            action: 'Switch & add');
        if (!switchCustomer || !mounted) return;
      }
      if (!identical(app.cart, draft)) {
        return setState(() => error = 'The sale changed. Review the counter before adding this exchange.');
      }
      addExchangeReturns(app, widget.invoice, chosen, reason.text.trim());
      app.toast('Items added to the counter as an exchange. Add the replacement and take payment.');
      if (mounted) Navigator.pop(context, 'exchange');
      return;
    }
    if (reason.text.trim().isEmpty) return setState(() => error = 'Enter the reason for the return.');
    if (!app.isManager && approval.text.trim().isEmpty) {
      return setState(() => error = 'A manager approval ID is needed. Reference $transactionId');
    }
    setState(() => busy = true);
    try {
      final note = await app.mutate('/invoices/${widget.invoice['id']}/returns', {
        'transactionId': transactionId,
        if (!app.isManager) 'approvalId': approval.text.trim(),
        'reason': reason.text.trim(),
        if (settle == 'credit') 'refundType': 'Credit' else if (refundType != originalTender) 'refundType': refundType,
        if (settle == 'refund' && const ['Card','UPI'].contains(refundType) && refundReference.text.trim().isNotEmpty)
          'refundReference': refundReference.text.trim(),
        'lines': [
          for (final c in chosen)
            {
              'lineId': c['lineId'],
              'quantity': c['quantity'],
              'disposition': c['disposition'],
              'serials': c['serials'],
              if (c['supplierId'] != null) 'supplierId': c['supplierId'],
            },
        ],
      });
      if (note is Map) app.toast('Return recorded. ${refundInstructions(app, note)}');
      if (mounted) Navigator.pop(context, note is Map ? note : null);
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// What the cashier does for the chosen refund method, and what it does to the drawer.
  String refundInstruction(AppState app) {
    final amount = app.money(credit, currency: widget.invoice['currency'] as String?);
    final paid = paidBy;
    if (funding.any((t) => !_refundMethods.contains(t)) || refundType == originalTender) {
      return 'Original payment: ${funding.join(' + ')}. Pay the amounts on the issued credit note after recording the return.';
    }
    return switch (refundType) {
      'UPI' => 'After recording the return, send $amount back by UPI to the customer. The cash drawer is not affected.',
      'Card' => 'After recording the return, reverse $amount on the card machine. The cash drawer is not affected.',
      'Cash' => 'After recording the return, give $amount from the cash drawer. Expected cash at shift close goes down by $amount.'
          '${paid.isNotEmpty && !paid.containsKey('Cash') ? ' This bill was paid by ${paid.keys.join(' and ')}, not cash.' : ''}',
      _ => 'Each part goes back the way it was paid (${paid.keys.join(', ')}): cash from the drawer, UPI by UPI, card on the card machine.',
    };
  }

  Widget _line(BuildContext context, AppState app, Json l) {
    final id = '${l['lineId']}';
    final left = (l['returnableQty'] ?? 0) as int;
    final service = l['type'] == 'service';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${l['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
          Text('${l['sku'] ?? ''} · $left of ${l['qty']} can come back', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          if (_serialised(l))
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final s in (l['serials'] as List).map((e) => '$e'))
                FilterChip(
                  label: Text(s),
                  selected: serials[id]!.contains(s),
                  onSelected: (on) => setState(() => on ? serials[id]!.add(s) : serials[id]!.remove(s)),
                ),
            ])
          else
            Row(children: [
              IconButton.outlined(
                tooltip: 'Fewer of ${l['name']}',
                onPressed: (qty[id] ?? 0) > 0 ? () => setState(() => qty[id] = (qty[id] ?? 0) - 1) : null,
                icon: const Icon(Icons.remove, size: 16),
              ),
              SizedBox(width: 40, child: Text('${qty[id] ?? 0}', key: ValueKey('qty-$id'), textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
              IconButton.outlined(
                tooltip: 'More of ${l['name']}',
                onPressed: (qty[id] ?? 0) < left ? () => setState(() => qty[id] = (qty[id] ?? 0) + 1) : null,
                icon: const Icon(Icons.add, size: 16),
              ),
              const Spacer(),
              Text(app.money(creditFor(l, _qty(l))), style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
          if (!service && _qty(l) > 0) ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: ValueKey('disposition-$id'),
              initialValue: disposition[id],
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Where does it go?'),
              items: [for (final e in dispositionLabels.entries) DropdownMenuItem(value: e.key,
                child: Text(l['onlineOnly'] == true && e.key == 'restock' ? 'Return outside shop stock' : e.value))],
              onChanged: (v) => setState(() => disposition[id] = v ?? 'restock'),
            ),
            // Security: cashiers get no supplier list; the part's usual supplier is used.
            if (disposition[id] == 'rma' && app.list('suppliers').isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('The claim goes to the usual supplier of this part. A manager can change it later.'),
              )
            else if (disposition[id] == 'rma')
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: DropdownButtonFormField<String>(
                  initialValue: supplier[id]!.isEmpty ? null : supplier[id],
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Claim from supplier'),
                  items: [for (final s in app.list('suppliers')) DropdownMenuItem(value: '${s['id']}', child: Text('${s['name']}'))],
                  onChanged: (v) => setState(() => supplier[id] = v ?? ''),
                ),
              ),
          ],
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final customer = widget.invoice['customer'] as Map?;
    final dialog = AlertDialog(
      scrollable: true,
      title: Text('Return from ${widget.invoice['number']}'),
      content: SizedBox(
        width: 520,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${formatDocumentDate(app, widget.invoice)} · ${customer?['name'] ?? 'Walk-in'} · ${app.money(widget.invoice['total'] as num?)}',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          for (final l in lines) _line(context, app, l),
          Text('Credit for these items: ${app.money(credit)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final (value, label) in [('exchange', 'Exchange'), ('refund', 'Refund'), if (hasCustomer) ('credit', 'Store credit')])
                ChoiceChip(
                  label: Text(label),
                  selected: settle == value,
                  onSelected: busy ? null : (_) => setState(() {
                    settle = value;
                    error = null;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            switch (settle) {
              null => hasCustomer
                  ? 'Choose a refund, an exchange at the counter, or store credit on the customer account.'
                  : 'Choose a refund or an exchange at the counter. Store credit requires an invoice billed to a named customer.',
              'exchange' => 'Add a replacement item to complete the exchange. For a return without a replacement, choose Refund or Store credit.',
              'credit' => 'Eligible amounts go on ${customer?['name'] ?? 'the customer'}\'s account.',
              _ => refundInstruction(app),
            },
            key: const ValueKey('settle-instruction'),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: settle == 'refund' && refundType == 'Cash' && paidBy.isNotEmpty && !paidBy.containsKey('Cash') ? Brand.warning : null),
          ),
          if (credit > 0 && (settle == 'credit' ||
              (settle == 'refund' && (funding.length > 1 || funding.any((t) => !_refundMethods.contains(t))))))
            _RefundPreview(invoice: widget.invoice, method: settle == 'credit' ? 'Credit' : refundType,
              lines: [for (final l in lines) if (_qty(l) > 0) {'lineId': l['lineId'], 'quantity': _qty(l)}]),
          if (settle == 'refund') ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: ValueKey('refund-by-$refundType'),
              initialValue: refundType,
              decoration: const InputDecoration(labelText: 'Refund by'),
              items: [
                if (funding.length > 1 || paidBy.isEmpty && funding.isNotEmpty)
                  const DropdownMenuItem(value: originalTender, child: Text('Same as paid')),
                for (final t in refundMethods)
                  DropdownMenuItem(
                      value: t,
                      child: Text(paidBy.length == 1 && paidBy.containsKey(t)
                          ? '$t (as paid)'
                          : t == 'Cash'
                              ? 'Cash from the drawer'
                              : t)),
              ],
              onChanged: (v) => setState(() {
                referencesByMethod[refundType] = refundReference.text;
                refundType = v ?? refundType;
                refundReference.text = referencesByMethod[refundType] ?? '';
              }),
            ),
            if (refundType == 'UPI' || refundType == 'Card')
              TextField(
                controller: refundReference,
                decoration: InputDecoration(labelText: refundType == 'UPI' ? 'UPI reference (optional)' : 'Card approval code (optional)'),
              ),
          ],
          const SizedBox(height: 8),
          TextField(controller: reason, decoration: InputDecoration(labelText: settle == 'exchange' ? 'Reason (optional)' : 'Reason')),
          if (settle != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(spacing: 6, runSpacing: 4, children: [
                for (final r in const ['Wrong part / fitment', 'Defective / damaged', 'Customer changed mind', 'Not needed'])
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(r, style: const TextStyle(fontSize: 12)),
                    onPressed: busy ? null : () => setState(() => reason.text = r),
                  ),
              ]),
            ),
          if (!app.isManager && settle != 'exchange' && settle != null)
            TextField(
              controller: approval,
              decoration: InputDecoration(labelText: 'Manager approval ID', helperText: 'Reference $transactionId'),
            ),
          if (error != null)
            Padding(padding: const EdgeInsets.only(top: 10), child: Text(error!, style: const TextStyle(color: Brand.danger, fontWeight: FontWeight.w600))),
        ]),
      ),
      actions: [
        TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton.icon(
          onPressed: busy || settle == null || (!app.online && settle != 'exchange') ? null : _submit,
          icon: Icon(settle == 'exchange' ? Icons.point_of_sale_outlined : Icons.check),
          label: Text(switch (settle) {
            null => 'Choose a settlement method',
            'exchange' => 'Add to counter',
            _ => 'Record return',
          }),
        ),
      ],
    );
    return PopScope(canPop: !busy, child: dialog);
  }
}

class _RefundPreview extends StatefulWidget {
  _RefundPreview({required this.invoice, required this.method, required this.lines})
    : super(key: ValueKey((invoice['id'], method, jsonEncode(lines))));
  final Json invoice;
  final String method;
  final List<Json> lines;
  @override
  State<_RefundPreview> createState() => _RefundPreviewState();
}

class _RefundPreviewState extends State<_RefundPreview> {
  late final future = context.appRead.api('/returns/preview', body: {
    'invoiceId': widget.invoice['id'], 'number': widget.invoice['number'], 'lines': widget.lines,
    if (widget.method != ReturnDialogState.originalTender) 'refundType': widget.method,
  });

  @override
  Widget build(BuildContext context) => FutureBuilder<dynamic>(future: future, builder: (context, state) {
    if (state.hasError) return Text('Refund preview unavailable. ${errorText(state.error!)}');
    if (!state.hasData) return const LinearProgressIndicator();
    final result = state.data as Map;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Refund preview', style: TextStyle(fontWeight: FontWeight.w700)),
      for (final p in refundParts(result))
        Text("${p.type == 'Credit' ? 'Customer account' : p.type} · ${context.appRead.money(p.amount, currency: result['currency'] as String?)}"),
    ]);
  });
}
