import 'package:flutter/material.dart';

import '../../core/billing.dart';
import '../../main.dart';
import '../../state/app_state.dart';
import '../orders/exchange.dart' show ExchangeReturnsPanel, exchangeCredit, exchangeReturns; // WS-B
import '../people/account_actions.dart' show availableAdvance; // WS-B
import '../screens/inventory.dart' show editProduct;
import '../screens/people.dart';
import '../shell.dart';
import '../theme.dart';
import '../widgets.dart';
import 'catalog_grid.dart';
import 'counter_actions.dart';
import 'counter_flow.dart';
import 'counter_keys.dart';
import 'fitment_bar.dart';
import 'held_bills.dart';
import 'tender_sheet.dart';

// WS-A: counter layouts. Desktop (>= 1200): 60/40, left pane toggles between a
// dense parts list, the photo grid and quick-tap service tiles; right pane is
// the cart table with a sticky payment dock. Phone: compact rows and a sticky
// cart pill that opens a draggable sheet.

const _figures = [FontFeature.tabularFigures()];

/// Parts for sale matching the search box, category and vehicle (fitment).
List<Json> counterParts(AppState app, String search, String category, {bool services = false, bool showAllFitment = false}) {
  final q = normalize(search);
  final exactIds = {for (final part in app.findByCode(search, forSale: true)) part['id']};
  final vehicle = app.cart['vehicle'] as Map?;
  return app.saleProducts.where((p) {
    if (services != (p['type'] == 'service')) return false;
    if (exactIds.isNotEmpty) return exactIds.contains(p['id']);
    if (category != 'All parts' && p['category'] != category) return false;
    if (q.isNotEmpty &&
        ![p['name'], p['sku'], p['partNumber'], p['description'], ...(p['barcodes'] as List? ?? []), ...(p['oemReferences'] as List? ?? [])]
            .any((v) => normalize(v).contains(q))) {
      return false;
    }
    if (!services && !showAllFitment && vehicle != null && fitment(p, Map<String, dynamic>.from(vehicle)).needsOverride) return false;
    return true;
  }).toList();
}

/// Left pane of the counter: parts list / photo grid / service tiles.
class CounterLeftPane extends StatelessWidget {
  const CounterLeftPane({super.key, required this.category, required this.compact});
  final ValueNotifier<String> category;

  /// Use phone spacing when the counter has a cart sheet.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final counter = CounterScope.maybeOf(context)!;
    final inset = compact ? 12.0 : 20.0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: EdgeInsets.fromLTRB(inset, compact ? 6 : 14, inset, 0),
        child: Row(children: [
          SegmentedButton<bool>(
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.standard),
            segments: const [
              ButtonSegment(value: false, label: Text('Parts')),
              ButtonSegment(value: true, label: Text('Services')),
            ],
            selected: {counter.services},
            onSelectionChanged: (v) => counter.showServices(v.first),
          ),
          if (!counter.services) ...[
            const SizedBox(width: 8),
            IconButton.outlined(
              tooltip: counter.photos ? 'Show parts list' : 'Show parts tiles',
              onPressed: counter.togglePhotos,
              icon: Icon(counter.photos ? Icons.view_list_outlined : Icons.grid_view_rounded),
            ),
          ],
          const Spacer(),
          if (showKeyHints(context))
            TextButton.icon(
              onPressed: () => showCounterKeys(context),
              icon: const Icon(Icons.keyboard_outlined, size: 18),
              label: const Row(mainAxisSize: MainAxisSize.min, children: [Text('Keys'), KeyCap('?')]),
            ),
        ]),
      ),
      Expanded(
        child: counter.services ? const ServiceTiles()
            : counter.photos ? CounterCatalog(category: category, wide: !compact)
            : PartsList(category: category, compact: compact),
      ),
    ]);
  }
}

/// Dense parts list with the fitment bar (vehicle chip + categories).
class PartsList extends StatelessWidget {
  const PartsList({super.key, required this.category, this.compact = false});
  final ValueNotifier<String> category;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final app = context.appRead;
    final shell = ShellScope.of(context);
    final counter = CounterScope.maybeOf(context);
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([shell.search, category, app.catalogState, app.shiftState, app.cartState.terms]),
      builder: (context, _) {
        final saleProducts = app.saleProducts.where((p) => p['type'] != 'service');
        final categories = {
          'All parts',
          ...saleProducts.map((p) => '${p['category'] ?? ''}'.trim()).where((c) => c.isNotEmpty),
        }.toList();
        final current = categories.contains(category.value) ? category.value : 'All parts';
        final vehicle = app.cart['vehicle'] as Map?;
        final showAll = counter?.showAllFitment == true;
        final allMatches = counterParts(app, shell.search.text, current, showAllFitment: true);
        final parts = showAll || vehicle == null
            ? allMatches
            : allMatches.where((p) => !fitment(p, Map<String, dynamic>.from(vehicle)).needsOverride).toList();
        final hiddenByFitment = vehicle == null || showAll ? 0 : allMatches.length - parts.length;
        final pad = compact ? 12.0 : 20.0;
        return CustomScrollView(slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(pad, compact ? 10 : 14, pad, 0),
            sliver: SliverToBoxAdapter(
              child: FitmentBar(
                categories: categories,
                current: current,
                onCategory: (c) => category.value = c,
                hiddenByFitment: hiddenByFitment,
                showAllFitment: showAll && vehicle != null,
                onToggleFitment: counter == null || vehicle == null ? null : counter.toggleShowAllFitment,
              ),
            ),
          ),
          if (parts.isEmpty)
            // Same wording and next step as the photo grid ([CounterCatalog]).
            SliverToBoxAdapter(child: Column(children: [
              EmptyState(message: saleProducts.isEmpty
                  ? 'No parts are available for sale.'
                  : shell.search.text.isEmpty ? 'No parts in this category.' : 'No part matches "${shell.search.text}".'),
              if (saleProducts.isEmpty && app.canStock) TextButton(onPressed: () => shell.open('parts'), child: const Text('Go to parts')),
            ]))
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(pad, 0, pad, compact ? 110 : 20),
              sliver: SliverList.separated(
                itemCount: parts.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, i) => Material(
                  color: theme.colorScheme.surface,
                  child: PartRow(product: parts[i]),
                ),
              ),
            ),
        ]);
      },
    );
  }
}

/// One compact part row: name, SKU / part no., stock, price, add.
class PartRow extends StatelessWidget {
  const PartRow({super.key, required this.product});
  final Json product;

  @override
  Widget build(BuildContext context) {
    final app = context.appRead;
    final stock = app.available('${product['id']}');
    final price = app.cart['priceLevel'] == 'wholesale' ? product['wholesalePrice'] : product['retailPrice'];
    final muted = Theme.of(context).textTheme.bodySmall;
    return InkWell(
      onTap: () => addPart(context, product),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${product['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(
                [product['brand'], product['sku'], product['partNumber']].where((v) => '${v ?? ''}'.isNotEmpty).join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
            ]),
          ),
          SizedBox(
            width: 64,
            child: stock <= 0 && beyondStock(app, product)
                ? const Align(alignment: Alignment.centerRight, child: Tooltip(message: 'Out of stock', child: StockCaution('Out')))
                : Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                    Text(stock > 0 ? '$stock' : 'Out', textAlign: TextAlign.right,
                        style: TextStyle(fontFeatures: _figures, color: stock > 0 ? null : Theme.of(context).colorScheme.error)),
                    // A bare number beside the price read as anything; name it.
                    if (stock > 0) Text('in stock', style: muted?.copyWith(fontSize: 11)),
                  ]),
          ),
          SizedBox(
            width: 96,
            child: Text(app.money(price as num?), textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: _figures)),
          ),
          IconButton(tooltip: 'Add ${product['name']}', onPressed: () => addPart(context, product, quick: true), icon: const Icon(Icons.add_circle_outline)),
        ]),
      ),
    );
  }
}

/// Quick-tap tiles for services (fitting, wiring, polishing…): one tap adds one.
class ServiceTiles extends StatelessWidget {
  const ServiceTiles({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.appRead;
    final shell = ShellScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([shell.search, app.catalogState, app.cartState.terms]),
      builder: (context, _) {
        final services = counterParts(app, shell.search.text, 'All parts', services: true);
        if (services.isEmpty) {
          final empty = !app.saleProducts.any((p) => p['type'] == 'service');
          return EmptyState(
          message: empty ? 'No services yet.' : 'No service matches "${shell.search.text}".',
          icon: Icons.build_outlined,
          action: empty && app.canStock
              ? FilledButton.icon(
                  onPressed: () => editProduct(context, const {'type': 'service', 'universal': true}),
                  icon: const Icon(Icons.add),
                  label: const Text('Create service'),
                )
              : null,
        );
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (app.canStock)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => editProduct(context, const {'type': 'service', 'universal': true}),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Create service'),
              ),
            ),
          ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(20),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 220, mainAxisExtent: 100, crossAxisSpacing: 10, mainAxisSpacing: 10),
            itemCount: services.length,
            itemBuilder: (context, i) {
              final s = services[i];
              final price = app.cart['priceLevel'] == 'wholesale' ? s['wholesalePrice'] : s['retailPrice'];
              final scheme = Theme.of(context).colorScheme;
              return Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => addPart(context, s, quick: true),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(child: Text('${s['name']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
                        const SizedBox(width: 8),
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(color: scheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(Tokens.rSm)),
                          child: Icon(Icons.build_outlined, size: 15, color: scheme.onSurfaceVariant),
                        ),
                      ]),
                      const Spacer(),
                      Text(app.money(price as num?), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, fontFeatures: _figures)),
                    ]),
                  ),
                ),
              );
            },
          ),
        ),
      ]);
      },
    );
  }
}

/// Customer / vehicle chip for the cart header (F2).
class CustomerVehicleChip extends StatelessWidget {
  const CustomerVehicleChip({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.appRead;
    return ListenableBuilder(
      listenable: app.cartState.terms,
      builder: (context, _) {
        final customer = app.customerById('${app.cart['customerId']}');
        final vehicle = app.cart['vehicle'] as Map?;
        final reg = '${app.cart['regNo'] ?? ''}';
        final text = [
          customer?['name'] ?? 'Walk-in',
          if (reg.isNotEmpty) reg,
          if (vehicle != null) '${vehicle['make']} ${vehicle['model']}',
        ].join(' · ');
        return ActionChip(
          avatar: CircleAvatar(
            backgroundColor: customer == null ? Theme.of(context).colorScheme.surfaceContainerHigh : Theme.of(context).colorScheme.primary,
            child: Icon(customer == null ? Icons.person_outline : Icons.person, size: 15,
                color: customer == null ? Theme.of(context).colorScheme.onSurfaceVariant : Colors.white),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          label: Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(child: Text(text, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
            const KeyCap('F2'),
          ]),
          onPressed: () => editCustomerVehicle(context),
        );
      },
    );
  }
}

/// Compact balance / advance badge for the selected customer on the counter.
class _CustomerAccountHint extends StatelessWidget {
  const _CustomerAccountHint({this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 6)});
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) {
    final app = context.appRead;
    return ListenableBuilder(
      listenable: Listenable.merge([app.cartState.terms, app]),
      builder: (context, _) {
        final customer = app.customerById('${app.cart['customerId']}');
        if (customer == null) return const SizedBox.shrink();
        final id = '${customer['id']}';
        final balance = app.partyBalance('customers', id);
        final advance = availableAdvance(app, id);
        final phone = '${customer['phone'] ?? ''}'.trim();
        if (balance == 0 && advance == 0 && phone.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: padding,
          child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            if (phone.isNotEmpty)
              Text(phone, style: Theme.of(context).textTheme.bodySmall),
            if (balance > 0)
              Text('Owes ${app.money(balance)}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Brand.danger)),
            if (advance > 0)
              Text('Advance ${app.money(advance)}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Brand.teal)),
          ]),
        );
      },
    );
  }
}

/// A wide table or a stacked list, depending on the cart's own available width.
class CartTable extends StatelessWidget {
  const CartTable({super.key, this.padding = const EdgeInsets.symmetric(horizontal: 16)});
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final app = context.appRead;
    final counter = CounterScope.maybeOf(context);
    return ListenableBuilder(
      listenable: Listenable.merge([app.cartState, app.catalogState, ?counter]),
      builder: (context, _) {
        final lines = (app.cart['lines'] as List).cast<Map>();
        final hasExchange = exchangeReturns(app.cart).isNotEmpty;
        final bill = app.bill;
        if (lines.isEmpty) {
          // Short windows (a 1280 × 600 laptop browser) leave little room above
          // the payment dock: scroll the message instead of overflowing.
          return LayoutBuilder(builder: (context, constraints) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Center(
                    child: EmptyState(
                      message: hasExchange
                          ? 'Exchange credit on this bill.\nScan a barcode or tap a replacement part.'
                          : 'No items yet.\nScan a barcode or tap a part.',
                      icon: hasExchange ? Icons.swap_horiz : Icons.qr_code_2,
                    ),
                  ),
                ),
              ));
        }
        final head = Theme.of(context).textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w700, letterSpacing: 0.4, color: Theme.of(context).colorScheme.onSurfaceVariant);
        return LayoutBuilder(builder: (context, constraints) {
          final compact = constraints.maxWidth < 540;
          // The full grid (discount and tax per line) when the pane has room.
          final full = constraints.maxWidth >= 640;
          final taxColumn = full && !app.noTax;
          return Column(children: [
            if (!compact) ...[
              Padding(
                padding: padding.add(const EdgeInsets.symmetric(vertical: 6)),
                child: Row(children: [
                  SizedBox(width: 30, child: Text('#', style: head)),
                  Expanded(child: Text('ITEM', style: head)),
                  SizedBox(width: 112, child: Text('QTY', textAlign: TextAlign.center, style: head)),
                  SizedBox(width: 78, child: Text('RATE', textAlign: TextAlign.right, style: head)),
                  if (full) SizedBox(width: 70, child: Text('DISC', textAlign: TextAlign.right, style: head)),
                  if (taxColumn) SizedBox(width: 70, child: Text('TAX', textAlign: TextAlign.right, style: head)),
                  SizedBox(width: 88, child: Text('AMOUNT', textAlign: TextAlign.right, style: head)),
                  const SizedBox(width: 32),
                ]),
              ),
              const Divider(height: 1),
            ],
            Expanded(
              child: ListView.separated(
                itemCount: lines.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, i) => _TableLine(
                  index: i,
                  raw: Map<String, dynamic>.from(lines[i]),
                  line: bill?.lines.elementAtOrNull(i),
                  selected: counter?.selected == i,
                  padding: padding,
                  compact: compact,
                  full: full,
                  taxColumn: taxColumn,
                ),
              ),
            ),
          ]);
        });
      },
    );
  }
}

class _TableLine extends StatelessWidget {
  const _TableLine({required this.index, required this.raw, required this.line, required this.selected, required this.padding, required this.compact,
    this.full = false, this.taxColumn = false});
  final bool full;
  final bool taxColumn;
  final int index;
  final Json raw;
  final QuoteLine? line;
  final bool selected;
  final EdgeInsets padding;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final app = context.appRead;
    final product = app.productById('${raw['productId']}');
    final serial = product?['serialTracked'] == true;
    final qty = raw['qty'] as int;
    final scheme = Theme.of(context).colorScheme;
    final staff = '${raw['staffId'] ?? ''}';
    final title = Text('${product?['name'] ?? raw['productId']}', style: const TextStyle(fontWeight: FontWeight.w700));
    final staffAction = InkWell(
      onTap: () => tagLineStaff(context, index),
      child: Text(staff.isEmpty ? '+ staff' : app.userName(staff), style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.primary)),
    );
    final amounts = Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
      IconButton(
        visualDensity: VisualDensity.compact,
        tooltip: 'Decrease quantity',
        onPressed: serial || qty <= 1 ? null : () => setLineQuantity(context, index, qty - 1),
        icon: const Icon(Icons.remove, size: 16),
      ),
      _QtyButton(index: index, qty: qty, enabled: !serial),
      IconButton(
        visualDensity: VisualDensity.compact,
        tooltip: 'Increase quantity',
        onPressed: serial || product?['salesStopped'] == true || (product != null && isOnlineOnly(product))
            ? null : () => setLineQuantity(context, index, qty + 1),
        icon: const Icon(Icons.add, size: 16),
      ),
    ]));
    final remove = IconButton(
      visualDensity: VisualDensity.compact,
      tooltip: 'Remove',
      onPressed: () => setLineQuantity(context, index, 0),
      icon: const Icon(Icons.close, size: 16),
    );
    final total = Text(app.money(line?.total ?? 0), textAlign: TextAlign.right,
        style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: _figures));
    final stockWarning = raw['binId'] != null && beyondStock(app, product) &&
        qty > app.available('${raw['productId']}', '${raw['binId']}');
    final serialList = (raw['serials'] as List? ?? const []).map((e) => '$e').where((e) => e.isNotEmpty).toList();
    final overrideReason = '${raw['overrideReason'] ?? ''}'.trim();
    final meta = Theme.of(context).textTheme.bodySmall;
    final plusTax = (line?.tax ?? 0) > 0 && app.bill?.taxMode != 'inclusive';
    return Material(
      color: selected ? scheme.primaryContainer.withValues(alpha: 0.6) : Colors.transparent,
      child: InkWell(
        onTap: () => CounterScope.read(context)?.select(index),
        child: Padding(
          padding: padding.add(const EdgeInsets.symmetric(vertical: 7)),
          child: compact
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [Expanded(child: title), remove]),
                  // The rate is before tax; say so, or 1 × ₹649 next to ₹765.82 reads as a mistake.
                  Row(children: [
                    Text('$qty × ${app.money(line?.unitPrice ?? 0)}', style: meta),
                    if (plusTax) Text(' + tax', style: meta),
                  ]),
                  if (serialList.isNotEmpty) Text('Serials: ${serialList.join(', ')}', style: meta),
                  if (overrideReason.isNotEmpty) Text('Fitment override: $overrideReason', style: meta),
                  if (stockWarning) const StockCaution('This sale exceeds available stock.'),
                  Row(children: [
                    Expanded(child: staffAction),
                    amounts,
                    Flexible(child: Align(alignment: Alignment.centerRight, child: total)),
                  ]),
                ])
              : Row(children: [
            SizedBox(
              width: 30,
              child: Align(
                alignment: Alignment.centerLeft,
                child: CircleAvatar(
                  radius: 11,
                  backgroundColor: selected ? scheme.primary : scheme.surfaceContainerHigh,
                  child: Text('${index + 1}',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, fontFeatures: _figures,
                          color: selected ? Colors.white : scheme.onSurfaceVariant)),
                ),
              ),
            ),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                title,
                staffAction,
                if (serialList.isNotEmpty) Text('Serials: ${serialList.join(', ')}', style: meta),
                if (overrideReason.isNotEmpty) Text('Fitment override: $overrideReason', style: meta),
                if (stockWarning) const StockCaution('Exceeds available stock'),
              ]),
            ),
            SizedBox(width: 112, child: Center(child: amounts)),
            SizedBox(width: 78, child: Text(app.money(line?.unitPrice ?? 0), textAlign: TextAlign.right, style: const TextStyle(fontFeatures: _figures))),
            if (full)
              SizedBox(width: 70, child: Text((line?.discount ?? 0) == 0 ? '—' : '−${app.money(line!.discount)}', textAlign: TextAlign.right,
                  style: TextStyle(fontFeatures: _figures, color: (line?.discount ?? 0) == 0 ? scheme.onSurfaceVariant : Brand.danger))),
            if (taxColumn)
              SizedBox(width: 70, child: Text(app.money(line?.tax ?? 0), textAlign: TextAlign.right,
                  style: TextStyle(fontFeatures: _figures, color: scheme.onSurfaceVariant))),
            SizedBox(width: 88, child: total),
            SizedBox(width: 32, child: remove),
          ]),
        ),
      ),
    );
  }
}

/// The quantity between − and +: tap it to type a number (24 bolts, 5 litres).
class _QtyButton extends StatelessWidget {
  const _QtyButton({required this.index, required this.qty, required this.enabled, this.fontSize = 14});
  final int index;
  final int qty;
  final bool enabled;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final text = Text('$qty', style: TextStyle(fontWeight: FontWeight.w700, fontSize: fontSize, fontFeatures: _figures));
    if (!enabled) return Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: text);
    return Tooltip(
      message: 'Type quantity',
      child: InkWell(
        key: ValueKey('line-qty-$index'),
        borderRadius: BorderRadius.circular(6),
        onTap: () => editLineQuantity(context, index),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 28, minHeight: 36),
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Theme.of(context).colorScheme.outline, width: 1))),
              child: text,
            ),
          ),
        ),
      ),
    );
  }
}

/// Sticky payment dock: totals, discount, big total and the Pay buttons.
class PaymentDock extends StatelessWidget {
  const PaymentDock({super.key, this.onDone, this.dense = false, this.onRecall});

  /// Called after a completed or parked sale (the phone sheet closes itself).
  final VoidCallback? onDone;

  /// Replaces the Recall action (the phone sheet closes before the held bills open).
  final VoidCallback? onRecall;

  /// The phone cart sheet: the tightest layout, so the cart lines above it
  /// keep most of the screen. Same totals and actions, smaller buttons.
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final app = context.appRead;
    return ListenableBuilder(
      listenable: Listenable.merge([app.cartState, app]),
      builder: (context, _) {
        final lines = app.cart['lines'] as List;
        final exchange = exchangeReturns(app.cart).isNotEmpty;
        final hasSale = lines.isNotEmpty || exchange;
        final exCredit = exchange ? exchangeCredit(app.cart) : 0;
        final bill = app.bill;
        final blocker = hasSale ? checkoutBlocker(app) : null;
        final can = hasSale && blocker == null && app.canSell;
        final scheme = Theme.of(context).colorScheme;
        final shell = shellOf(context);
        // Short windows (laptop browsers, landscape tablets) fold subtotal and
        // tax into the total and tighten the buttons so cart lines stay visible.
        final compact = dense || MediaQuery.sizeOf(context).height < 760;
        Future<void> run(Future<void> Function() action) async {
          final before = app.cart['transactionId'];
          await action();
          if (app.cart['transactionId'] != before) onDone?.call();
        }

        Widget pay(String label, String key, IconData icon, Future<void> Function() action,
            {bool primary = false, Color? color, Color? tint}) =>
            LayoutBuilder(builder: (context, constraints) {
              final stackHint = primary && key.length > 4;
              final hasHint = showKeyHints(context) && constraints.maxWidth >= (stackHint ? 90 : 118);
              final text = Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
              final onPressed = can ? () => run(action) : null;
              if (primary) {
                final child = hasHint && stackHint
                    ? Column(mainAxisSize: MainAxisSize.min, children: [
                        Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 20), const SizedBox(width: 8), Flexible(child: text)]),
                        const SizedBox(height: 2),
                        FittedBox(child: KeyCap(key, onDark: true)),
                      ])
                    : Row(mainAxisSize: MainAxisSize.min, children: [
                        if (constraints.maxWidth >= 130) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
                        Flexible(child: text),
                        if (hasHint) KeyCap(key, onDark: true),
                      ]);
                final button = FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: Size(0, dense ? 44 : compact ? 48 : 54),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    backgroundColor: Brand.pay,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    textStyle: const TextStyle(fontFamily: appFont, fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: -0.2),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Tokens.rLg)),
                  ),
                  onPressed: onPressed,
                  child: child,
                );
                return hasHint ? button : Tooltip(message: 'Pay & print ($key)', child: button);
              }
              // Tender tiles: icon over the label, coloured by tender. The phone
              // sheet sets them side by side on one short row.
              return OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: Size(0, dense ? 42 : compact ? 48 : 56),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  backgroundColor: scheme.surface,
                  foregroundColor: scheme.onSurface,
                  textStyle: const TextStyle(fontFamily: appFont, fontSize: 13.5, fontWeight: FontWeight.w600),
                  side: BorderSide(color: scheme.outlineVariant),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Tokens.rMd)),
                ),
                onPressed: onPressed,
                child: dense
                    ? Row(mainAxisSize: MainAxisSize.min, children: [
                        if (constraints.maxWidth >= 112) ...[
                          Icon(icon, size: 18, color: onPressed == null ? null : (color ?? scheme.onSurfaceVariant)),
                          const SizedBox(width: 6),
                        ],
                        Flexible(child: text),
                      ])
                    : Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(icon, size: 20, color: onPressed == null ? null : (color ?? scheme.onSurfaceVariant)),
                        const SizedBox(height: 2),
                        Row(mainAxisSize: MainAxisSize.min, children: [Flexible(child: text), if (hasHint) KeyCap(key)]),
                      ]),
              );
            });

        final netTotal = (bill?.total ?? 0) - exCredit;
        final dark = Theme.of(context).brightness == Brightness.dark;
        final small = Theme.of(context).textTheme.bodySmall?.copyWith(fontFeatures: _figures);
        Widget summary(String label, String value) => Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Row(children: [
                Expanded(child: Text(label, style: small)),
                Text(value, style: small?.copyWith(color: scheme.onSurface, fontWeight: FontWeight.w600)),
              ]),
            );
        final taxName = '${app.settings['taxDisplayName'] ?? 'Tax'}';
        final totalLabel = exchange
            ? (netTotal >= 0 ? 'Customer pays' : 'Refund due')
            : [
                '${app.cartState.units} ${app.cartState.units == 1 ? 'item' : 'items'}',
                if (compact && !app.noTax) '$taxName ${app.money(bill?.tax ?? 0)}',
              ].join(dense ? '\n' : ' · ');

        return Container(
          padding: EdgeInsets.fromLTRB(16, dense ? 6 : 10, 16, dense ? 10 : 14),
          decoration: BoxDecoration(
            color: scheme.surface,
            border: Border(top: BorderSide(color: scheme.outlineVariant)),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!compact) summary('Subtotal', app.money(bill?.subtotal ?? 0)),
            if (!compact && !app.noTax) summary(taxName, app.money(bill?.tax ?? 0)),
            if ((bill?.core ?? 0) != 0) summary('Core', app.money(bill!.core)),
            if ((bill?.rounding ?? 0) != 0) summary('Rounding', app.money(bill!.rounding)),
            if (exchange) summary('Exchange', '−${app.money(exCredit)}'),
            Row(children: [
              Expanded(child: Text('Discount', style: small)),
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(0, 30), padding: const EdgeInsets.symmetric(horizontal: 6), visualDensity: VisualDensity.compact),
                onPressed: lines.isEmpty ? null : () => editDiscount(context),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text((bill?.discount ?? 0) > 0 ? 'Discount −${app.money(bill!.discount)}' : 'Add discount'),
                  const KeyCap('F8'),
                ]),
              ),
            ]),
            if (blocker != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: blocker.startsWith('Record the fitment')
                    ? OutlinedButton.icon(onPressed: () => approveFitment(context), icon: const Icon(Icons.verified_user_outlined), label: Text(blocker))
                    : Text(blocker, style: TextStyle(color: scheme.error, fontWeight: FontWeight.w600)),
              ),
            const SizedBox(height: 2),
            const _DashedRule(),
            Padding(
              padding: EdgeInsets.fromLTRB(0, compact ? 6 : 10, 0, compact ? 4 : 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(exchange ? totalLabel : 'Total', style: TextStyle(color: scheme.onSurface, fontWeight: FontWeight.w700, fontSize: 15)),
                    if (!exchange) Text(totalLabel, style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12.5)),
                  ]),
                ),
                const SizedBox(width: 8),
                Flexible(
                  flex: 2,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(app.money(exchange ? netTotal.abs() : (bill?.total ?? 0)),
                        key: const ValueKey('dock-total'),
                        style: TextStyle(
                          fontSize: dense ? 28 : compact ? 30 : 34,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.2,
                          height: 1.05,
                          fontFeatures: _figures,
                          color: exchange && netTotal < 0 ? (dark ? Brand.cyan : Brand.teal) : scheme.onSurface,
                        )),
                  ),
                ),
              ]),
            ),
            SizedBox(height: dense ? 4 : 8),
            Row(children: [
              Expanded(child: pay('Exact cash', 'F9', Icons.payments_outlined, () => expressCash(context),
                  color: dark ? const Color(0xFF7EE2A6) : Brand.pay, tint: dark ? Brand.pay.withValues(alpha: 0.22) : Brand.payTint)),
              const SizedBox(width: 8),
              if (app.tenderTypes.contains('UPI')) ...[
                Expanded(child: pay('UPI', 'F6', Icons.qr_code_2, () => startCheckout(context, tender: 'UPI'),
                    color: dark ? const Color(0xFFC9B8FF) : Brand.upi, tint: dark ? Brand.upi.withValues(alpha: 0.3) : Brand.upiTint)),
                const SizedBox(width: 8),
              ],
              Expanded(child: pay('Split', 'F10', Icons.call_split, () => startCheckout(context, split: true))),
            ]),
            SizedBox(height: dense ? 6 : compact ? 8 : 10),
            // Secondary bill actions, then the one primary action full-width at
            // the bottom where the thumb rests and the eye lands last.
            ...() {
              final holdTip = exchange ? 'Complete or remove the exchange instead of holding' : 'Hold this bill';
              final onHold = lines.isEmpty || exchange || !app.online ? null : () => run(() => parkWithPrompt(context));
              final onRecall = this.onRecall ?? (shell == null ? null : () => showParked(context, shell));
              final payButton = pay('Pay & print', payPrintShortcut, Icons.print_outlined, () => startCheckout(context, print: true), primary: true);
              Widget recallBadge(Widget child) => Badge(
                    isLabelVisible: counterHolds(app).isNotEmpty,
                    label: Text('${counterHolds(app).length}'),
                    child: child,
                  );
              if (dense) {
                // Phone sheet: Hold and Recall sit as small tiles beside the
                // primary button, saving a whole row for the cart lines.
                final tile = OutlinedButton.styleFrom(
                  minimumSize: const Size(60, 50),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  side: BorderSide(color: scheme.outlineVariant),
                  foregroundColor: scheme.onSurface,
                  textStyle: const TextStyle(fontFamily: appFont, fontSize: 12, fontWeight: FontWeight.w600),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Tokens.rMd)),
                );
                Widget small(IconData icon, String label) => Column(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 18), const SizedBox(height: 2), Text(label)]);
                return <Widget>[
                  SizedBox(
                    height: 50,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Tooltip(message: holdTip, child: OutlinedButton(style: tile, onPressed: onHold, child: small(Icons.pause, 'Hold'))),
                      const SizedBox(width: 8),
                      recallBadge(Tooltip(message: 'Recall a held bill', child: OutlinedButton(style: tile, onPressed: onRecall, child: small(Icons.history, 'Recall')))),
                      const SizedBox(width: 8),
                      Expanded(child: payButton),
                    ]),
                  ),
                ];
              }
              final side = OutlinedButton.styleFrom(minimumSize: const Size(0, 46), padding: const EdgeInsets.symmetric(horizontal: 10), side: BorderSide(color: scheme.outlineVariant), foregroundColor: scheme.onSurface);
              return <Widget>[
                Row(children: [
                  Expanded(
                    child: Tooltip(
                      message: holdTip,
                      child: OutlinedButton(
                        style: side,
                        onPressed: onHold,
                        child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.pause, size: 18), SizedBox(width: 6), Text('Hold'), SizedBox(width: 6), KeyCap('F4')]),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: recallBadge(Tooltip(
                      message: 'Recall a held bill',
                      child: OutlinedButton(
                        style: side,
                        onPressed: onRecall,
                        child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.history, size: 18), SizedBox(width: 6), Text('Recall'), SizedBox(width: 6), KeyCap('F5')]),
                      ),
                    )),
                  ),
                ]),
                const SizedBox(height: 8),
                SizedBox(height: compact ? 52 : 60, child: payButton),
              ];
            }(),
          ]),
        );
      },
    );
  }
}

/// Desktop right pane: header, cart table, sticky payment dock.
class DeskCartPane extends StatelessWidget {
  const DeskCartPane({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.appRead;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 8, 4),
        child: Row(children: [
          Expanded(
            child: Row(children: [
              Flexible(
                child: Text('Current sale',
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, fontSize: 18, letterSpacing: -0.3)),
              ),
              const SizedBox(width: 8),
              ListenableBuilder(
                listenable: app.cartState,
                builder: (context, _) {
                  final units = app.cartState.units;
                  if (units == 0) return const SizedBox.shrink();
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(99)),
                    child: Text('$units',
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12, fontWeight: FontWeight.w700)),
                  );
                },
              ),
            ]),
          ),
          ListenableBuilder(
            listenable: app.cartState.terms,
            builder: (context, _) => SegmentedButton<String>(
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: const [ButtonSegment(value: 'retail', label: Text('Retail')), ButtonSegment(value: 'wholesale', label: Text('Wholesale'))],
              selected: {'${app.cart['priceLevel'] ?? 'retail'}'},
              onSelectionChanged: (v) => app.updateCart({'priceLevel': v.first}),
            ),
          ),
          ListenableBuilder(
            listenable: app.cartState,
            builder: (context, _) => (app.cart['lines'] as List).isEmpty && exchangeReturns(app.cart).isEmpty
                ? const SizedBox(width: 8, height: 40)
                : IconButton(
                    tooltip: 'Clear sale',
                    onPressed: () => clearCurrentSale(context),
                    icon: const Icon(Icons.delete_sweep_outlined),
                  ),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 8, 6),
        child: Row(children: [
          const Expanded(child: Align(alignment: Alignment.centerLeft, child: CustomerVehicleChip())),
          IconButton(
            tooltip: 'New customer',
            onPressed: () => editContact(context, 'customers', const {}, onSaved: (saved) => app.updateCart({'customerId': saved['id']})),
            icon: const Icon(Icons.person_add_alt),
          ),
        ]),
      ),
      const _CustomerAccountHint(),
      const Divider(height: 1),
      const Expanded(child: CartTable()),
      const ExchangeReturnsPanel(),
      const PaymentDock(),
    ]);
  }
}

/// UI polish: tablet (840–1199) right pane: customer / price level, touch
/// friendly cart lines (staff tag, +/−) and the same payment dock as desktop,
/// so the cart stays on screen instead of in a bottom sheet.
class TabletCartPane extends StatelessWidget {
  const TabletCartPane({super.key});
  @override
  Widget build(BuildContext context) {
    final app = context.appRead;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 4, 4),
        child: Row(children: [
          const Expanded(child: Align(alignment: Alignment.centerLeft, child: CustomerVehicleChip())),
          IconButton(
            tooltip: 'New customer',
            onPressed: () => editContact(context, 'customers', const {}, onSaved: (saved) => app.updateCart({'customerId': saved['id']})),
            icon: const Icon(Icons.person_add_alt),
          ),
          ListenableBuilder(
            listenable: app.cartState,
            builder: (context, _) => (app.cart['lines'] as List).isEmpty && exchangeReturns(app.cart).isEmpty
                ? const SizedBox.shrink()
                : IconButton(
                    tooltip: 'Clear sale',
                    onPressed: () => clearCurrentSale(context),
                    icon: const Icon(Icons.delete_sweep_outlined),
                  ),
          ),
        ]),
      ),
      const _CustomerAccountHint(padding: EdgeInsets.fromLTRB(14, 0, 14, 6)),
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        child: ListenableBuilder(
          listenable: app.cartState.terms,
          builder: (context, _) => SegmentedButton<String>(
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: const [ButtonSegment(value: 'retail', label: Text('Retail')), ButtonSegment(value: 'wholesale', label: Text('Wholesale'))],
            selected: {'${app.cart['priceLevel'] ?? 'retail'}'},
            onSelectionChanged: (v) => app.updateCart({'priceLevel': v.first}),
          ),
        ),
      ),
      const Divider(height: 1),
      const Expanded(child: CartTable(padding: EdgeInsets.symmetric(horizontal: 14))),
      const ExchangeReturnsPanel(),
      const PaymentDock(),
    ]);
  }
}

/// Phone / narrow: "3 items • ₹1,250 → Pay" pinned to the bottom.
class CartPill extends StatelessWidget {
  const CartPill({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.appRead;
    return ListenableBuilder(
      listenable: app.cartState,
      builder: (context, _) {
        final lines = app.cart['lines'] as List;
        final exchange = exchangeReturns(app.cart).isNotEmpty;
        if (lines.isEmpty && !exchange) return const SizedBox.shrink();
        final units = app.cartState.units;
        final net = (app.bill?.total ?? 0) - (exchange ? exchangeCredit(app.cart) : 0);
        final summary = lines.isEmpty
            ? 'Exchange credit • ${app.money(exchangeCredit(app.cart))}'
            : '$units ${units == 1 ? 'item' : 'items'} • ${app.money(exchange ? net.abs() : (app.bill?.total ?? 0))}';
        final count = lines.isEmpty ? null : '$units';
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Material(
              color: Brand.ink,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Tokens.rLg + 2)),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const ValueKey('cart-pill'),
                onTap: () => openPhoneCart(context),
                child: Container(
                  height: 62,
                  padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
                  child: Row(children: [
                    Container(
                      width: 42,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(Tokens.rMd)),
                      child: count == null
                          ? Icon(exchange ? Icons.swap_horiz : Icons.shopping_bag_outlined, color: Colors.white, size: 20)
                          : Text(count, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800, fontFeatures: _figures)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(summary,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w600, fontFeatures: _figures)),
                    ),
                    Container(
                      height: 46,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(color: Brand.pay, borderRadius: BorderRadius.circular(Tokens.rMd)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(exchange && lines.isEmpty ? 'View' : 'Pay',
                            style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                        const SizedBox(width: 6),
                        const Icon(Icons.arrow_forward, color: Colors.white, size: 18),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A dashed hairline, like the tear line on a printed receipt.
class _DashedRule extends StatelessWidget {
  const _DashedRule();
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 1,
        child: CustomPaint(painter: _DashPainter(Theme.of(context).colorScheme.outlineVariant), size: const Size(double.infinity, 1)),
      );
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2;
    for (double x = 0; x < size.width; x += 9) {
      canvas.drawLine(Offset(x, 0.5), Offset((x + 5).clamp(0, size.width), 0.5), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter old) => old.color != color;
}

/// The phone cart: a draggable sheet with lines (staff tag), customer,
/// discount and payment (split tender and UPI QR live in checkout).
Future<void> openPhoneCart(BuildContext context) {
  final counterContext = context;
  final app = context.appRead;
  final shell = shellOf(context);
  final counter = CounterScope.read(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheet) {
      Widget scoped(Widget child) {
        Widget w = AppScope(state: app, child: child);
        if (shell != null) w = ShellScope(controller: shell, child: w);
        if (counter != null) w = CounterScope(controller: counter, child: w);
        return w;
      }

      return scoped(DraggableScrollableSheet(
        expand: false,
        // Opens nearly full height so the cart lines get room above the dock.
        initialChildSize: 0.95,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        builder: (context, scroll) => Material(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            Expanded(
              child: ListenableBuilder(
                listenable: app.cartState,
                builder: (context, _) {
                  final lines = (app.cart['lines'] as List).cast<Map>();
                  final hasExchange = exchangeReturns(app.cart).isNotEmpty;
                  final bill = app.bill;
                  return ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), children: [
                    Center(
                      child: Container(
                        width: 40, height: 4, margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(color: Theme.of(context).dividerColor, borderRadius: BorderRadius.circular(2)),
                      ),
                    ),
                    Row(children: [
                      Expanded(
                          child: Text('Current sale',
                              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.4))),
                      if (lines.isNotEmpty || hasExchange)
                        IconButton(
                          tooltip: 'Clear sale',
                          onPressed: () => clearCurrentSale(context),
                          icon: const Icon(Icons.delete_sweep_outlined),
                        ),
                      IconButton(tooltip: 'Close', onPressed: () => Navigator.pop(sheet), icon: const Icon(Icons.close)),
                    ]),
                    Row(children: [
                      const Expanded(child: Align(alignment: Alignment.centerLeft, child: CustomerVehicleChip())),
                      IconButton(
                        tooltip: 'New customer',
                        onPressed: () => editContact(context, 'customers', const {}, onSaved: (saved) => app.updateCart({'customerId': saved['id']})),
                        icon: const Icon(Icons.person_add_alt),
                      ),
                    ]),
                    const _CustomerAccountHint(padding: EdgeInsets.only(top: 2, bottom: 4)),
                    Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 6),
                      child: SegmentedButton<String>(
                        showSelectedIcon: false,
                        style: const ButtonStyle(visualDensity: VisualDensity.compact),
                        segments: const [ButtonSegment(value: 'retail', label: Text('Retail')), ButtonSegment(value: 'wholesale', label: Text('Wholesale'))],
                        selected: {'${app.cart['priceLevel'] ?? 'retail'}'},
                        onSelectionChanged: (v) => app.updateCart({'priceLevel': v.first}),
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (lines.isEmpty)
                      EmptyState(
                        message: hasExchange
                            ? 'Add a replacement part to complete the exchange.\nFor a refund without replacement, use Orders › Returns.'
                            : 'No items yet.',
                        icon: hasExchange ? Icons.swap_horiz : Icons.inbox_outlined,
                      ),
                    for (var i = 0; i < lines.length; i++)
                      _PhoneLine(index: i, raw: Map<String, dynamic>.from(lines[i]), line: bill?.lines.elementAtOrNull(i)),
                  ]);
                },
              ),
            ),
            const ExchangeReturnsPanel(),
            PaymentDock(
              dense: true,
              onDone: () {
                if (Navigator.of(sheet).canPop()) Navigator.pop(sheet);
              },
              // Held bills open in their own sheet; close the cart first so two
              // sheets never stack (resuming a bill fills the cart pill anyway).
              onRecall: shell == null
                  ? null
                  : () {
                      Navigator.pop(sheet);
                      if (counterContext.mounted) showParked(counterContext, shell);
                    },
            ),
          ]),
        ),
      ));
    },
  );
}

class _PhoneLine extends StatelessWidget {
  const _PhoneLine({required this.index, required this.raw, required this.line});
  final int index;
  final Json raw;
  final QuoteLine? line;
  @override
  Widget build(BuildContext context) {
    final app = context.appRead;
    final product = app.productById('${raw['productId']}');
    final qty = raw['qty'] as int;
    final serial = product?['serialTracked'] == true;
    final staff = '${raw['staffId'] ?? ''}';
    final stockWarning = raw['binId'] != null && beyondStock(app, product) &&
        qty > app.available('${raw['productId']}', '${raw['binId']}');
    final serialList = (raw['serials'] as List? ?? const []).map((e) => '$e').where((e) => e.isNotEmpty).toList();
    final overrideReason = '${raw['overrideReason'] ?? ''}'.trim();
    final meta = Theme.of(context).textTheme.bodySmall;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Theme.of(context).colorScheme.outlineVariant))),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${product?['name'] ?? raw['productId']}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            Text('${app.money(line?.unitPrice ?? 0)} each${(line?.tax ?? 0) > 0 && app.bill?.taxMode != 'inclusive' ? ' + tax' : ''}',
                style: meta?.copyWith(fontFeatures: _figures)),
            if (serialList.isNotEmpty) Text('Serials: ${serialList.join(', ')}', style: meta),
            if (overrideReason.isNotEmpty) Text('Fitment override: $overrideReason', style: meta),
            if (stockWarning) const StockCaution('Exceeds available stock'),
            ActionChip(
              visualDensity: VisualDensity.compact,
              avatar: const Icon(Icons.badge_outlined, size: 16),
              label: Text(staff.isEmpty ? 'Staff' : app.userName(staff)),
              onPressed: () => tagLineStaff(context, index),
            ),
          ]),
        ),
        Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              tooltip: 'Decrease quantity',
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              onPressed: serial ? null : () => setLineQuantity(context, index, qty - 1),
              icon: Icon(qty <= 1 ? Icons.delete_outline : Icons.remove),
            ),
            _QtyButton(index: index, qty: qty, enabled: !serial, fontSize: 15),
            IconButton(
              tooltip: 'Increase quantity',
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              onPressed: serial || product?['salesStopped'] == true || (product != null && isOnlineOnly(product))
                  ? null : () => setLineQuantity(context, index, qty + 1),
              icon: const Icon(Icons.add),
            ),
          ]),
        ),
        SizedBox(
          width: 84,
          child: Text(app.money(line?.total ?? 0), textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: _figures)),
        ),
      ]),
    );
  }
}
