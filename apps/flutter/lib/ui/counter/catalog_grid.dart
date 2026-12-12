import 'package:flutter/material.dart';

import '../../core/billing.dart';
import '../../main.dart';
import '../photos.dart';
import '../widgets.dart';
import '../shell.dart';
import '../theme.dart';
import 'counter_actions.dart';
import 'counter_keys.dart';
import 'fitment_bar.dart';

/// The parts grid with its header and category chips. Rebuilds when the search
/// text, the catalog/shift data or the cart's pricing terms change; NOT when a
/// line is added to the cart.
class CounterCatalog extends StatelessWidget {
  const CounterCatalog({super.key, required this.category, required this.wide});
  final ValueNotifier<String> category;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final app = context.appRead;
    final shell = ShellScope.of(context);
    final counter = CounterScope.maybeOf(context);
    return ListenableBuilder(
      listenable: Listenable.merge([shell.search, category, app.catalogState, app.shiftState, app.cartState.terms]),
      builder: (context, _) {
        final search = shell.search.value;
        final q = normalize(search.text);
        final exactIds = {for (final part in app.findByCode(search.text, forSale: true)) part['id']};
        final vehicle = app.cart['vehicle'] as Map?;
        final saleProducts = app.saleProducts.where((p) => p['type'] != 'service');
        final categories = {
          'All parts',
          ...saleProducts.map((p) => '${p['category'] ?? ''}'.trim()).where((c) => c.isNotEmpty),
        }.toList();
        final currentCategory = categories.contains(category.value) ? category.value : 'All parts';
        final showAll = counter?.showAllFitment == true;
        var hiddenByFitment = 0;
        final parts = saleProducts.where((p) {
          if (exactIds.isNotEmpty) return exactIds.contains(p['id']);
          if (currentCategory != 'All parts' && p['category'] != currentCategory) return false;
          if (q.isNotEmpty &&
              ![p['name'], p['sku'], p['partNumber'], p['description'], ...(p['barcodes'] as List? ?? []), ...(p['oemReferences'] as List? ?? [])]
                  .any((v) => normalize(v).contains(q))) {
            return false;
          }
          if (vehicle != null && fitment(p, Map<String, dynamic>.from(vehicle)).needsOverride) {
            if (!showAll) {
              hiddenByFitment++;
              return false;
            }
          }
          return true;
        }).toList();
        return CustomScrollView(slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(wide ? 20 : 16, 14, wide ? 20 : 16, 0),
            sliver: SliverToBoxAdapter(
              child: FitmentBar(
                categories: categories,
                current: currentCategory,
                onCategory: (c) => category.value = c,
                hiddenByFitment: hiddenByFitment,
                showAllFitment: showAll && vehicle != null,
                onToggleFitment: counter == null || vehicle == null ? null : counter.toggleShowAllFitment,
              ),
            ),
          ),
          if (parts.isEmpty)
            SliverToBoxAdapter(child: Column(children: [
              EmptyState(message: saleProducts.isEmpty ? 'No parts are available for sale.' : q.isEmpty ? 'No parts in this category.' : 'No part matches "${search.text}".'),
              if (saleProducts.isEmpty && app.canStock) TextButton(onPressed: () => shell.open('parts'), child: const Text('Go to parts')),
            ]))
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(wide ? 20 : 16, 0, wide ? 20 : 16, wide ? 24 : 96),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 196,
                  mainAxisExtent: 212,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
                itemCount: parts.length,
                itemBuilder: (context, i) => PartCard(product: parts[i]),
              ),
            ),
        ]);
      },
    );
  }
}

/// Soft tile colours for parts without a photo, picked from the part name.
const _tileTints = [
  (Color(0xFFE4EDFD), Color(0xFF1D4FB8)),
  (Color(0xFFE1F4E8), Color(0xFF12703A)),
  (Color(0xFFFFF0DB), Color(0xFF9A5B00)),
  (Color(0xFFEDE7FB), Color(0xFF5B34C9)),
  (Color(0xFFFDE8EA), Color(0xFFB4232F)),
  (Color(0xFFDDF4F8), Color(0xFF0B6E86)),
  (Color(0xFFF1ECE4), Color(0xFF6E5530)),
  (Color(0xFFE9ECF2), Color(0xFF3F4A5E)),
];

(Color, Color) tileTint(Object? key, {bool dark = false}) {
  final text = '${key ?? ''}';
  var hash = 0;
  for (final unit in text.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  final (tint, ink) = _tileTints[hash % _tileTints.length];
  // Dark theme: a deep wash of the colour with light initials.
  return dark ? (ink.withValues(alpha: 0.28), Color.lerp(ink, Colors.white, 0.6)!) : (tint, ink);
}

String tileInitials(String name) {
  final words = name.split(RegExp(r'[\s\-/]+')).where((w) => w.isNotEmpty && RegExp(r'[A-Za-z0-9]').hasMatch(w[0])).toList();
  if (words.isEmpty) return '?';
  if (words.length == 1) return words.first.substring(0, words.first.length.clamp(1, 2)).toUpperCase();
  return (words[0][0] + words[1][0]).toUpperCase();
}

/// One part in the counter grid: a tap tile with photo (or coloured initials),
/// name, price and stock. Its parent [CounterCatalog] rebuilds it when stock,
/// price level or vehicle change, so it reads state without listening.
class PartCard extends StatelessWidget {
  const PartCard({super.key, required this.product});
  final Json product;

  @override
  Widget build(BuildContext context) {
    final app = context.appRead;
    final scheme = Theme.of(context).colorScheme;
    final service = product['type'] == 'service';
    final stock = app.available('${product['id']}');
    final low = !service && stock > 0 && stock <= (product['reorderLevel'] ?? 0);
    final out = !service && stock <= 0;
    final price = app.cart['priceLevel'] == 'wholesale' ? product['wholesalePrice'] : product['retailPrice'];
    final vehicle = app.cart['vehicle'] as Map?;
    final hasPhoto = app.photosOf('${product['id']}').isNotEmpty;
    // Parts without a photo get a quiet neutral tile, so price and stock lead.
    final tint = scheme.surfaceContainerHigh;
    final ink = scheme.onSurfaceVariant;
    final fit = vehicle == null ? null : titleCase(fitment(product, Map<String, dynamic>.from(vehicle)).status);
    final sub = [
      ?fit,
      ...[product['brand'], product['partNumber'] ?? product['sku']].where((v) => '${v ?? ''}'.trim().isNotEmpty),
    ].join(' · ');
    final (badgeBg, badgeFg, badge) = service
        ? (scheme.surface, scheme.onSurfaceVariant, 'Service')
        : out
            ? (Brand.dangerTint, Brand.danger, 'Out')
            : low
                ? (Brand.warningTint, Brand.warning, '$stock left')
                : (scheme.surface, scheme.onSurfaceVariant, '$stock in stock');
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        // POS tiles: a tap adds one; long-press (or right-click) asks for quantity and bin.
        onTap: () => addPart(context, product, quick: true),
        onLongPress: () => addPart(context, product),
        onSecondaryTap: () => addPart(context, product),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
            child: ClipRRect(
            borderRadius: BorderRadius.circular(Tokens.rMd - 2),
            child: SizedBox(
            height: 92,
            child: Stack(fit: StackFit.expand, children: [
              if (hasPhoto)
                ColoredBox(color: scheme.surfaceContainer, child: PartPhoto(product: product, iconSize: 32, cacheWidth: 320))
              else
                ColoredBox(
                  color: tint,
                  child: Center(
                    child: Text(tileInitials('${product['name'] ?? ''}'),
                        style: TextStyle(color: ink, fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.5)),
                  ),
                ),
              Positioned(
                right: 6,
                top: 6,
                child: Tooltip(
                  message: service ? 'Service' : out ? (beyondStock(app, product) ? 'Out of stock (can still sell)' : 'Out of stock') : '$stock in stock',
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(99)),
                    child: Text(badge,
                        style: TextStyle(color: badgeFg, fontSize: 11, fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()])),
                  ),
                ),
              ),
            ]),
          ),
          ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${product['name']}',
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: scheme.onSurface, fontWeight: FontWeight.w600, fontSize: 13.5, height: 1.25)),
                if (sub.isNotEmpty)
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11)),
                    ),
                  ),
                const Spacer(),
                Row(children: [
                  Expanded(
                    child: Text(app.money(price as num?),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: scheme.onSurface, fontWeight: FontWeight.w800, fontSize: 15.5, letterSpacing: -0.3,
                            fontFeatures: const [FontFeature.tabularFigures()])),
                  ),
                  SizedBox(
                    width: 34,
                    height: 34,
                    child: IconButton.filled(
                      padding: EdgeInsets.zero,
                      iconSize: 19,
                      style: IconButton.styleFrom(
                        backgroundColor: scheme.primary,
                        foregroundColor: scheme.onPrimary,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Tokens.rSm + 2)),
                      ),
                      tooltip: 'Add ${product['name']}',
                      onPressed: () => addPart(context, product, quick: true),
                      icon: const Icon(Icons.add),
                    ),
                  ),
                ]),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
