import 'package:flutter/material.dart';

import '../counter/counter_keys.dart';
import '../counter/counter_panes.dart';

export '../counter/cart_table.dart' show CartPanel;
export '../counter/counter_actions.dart';
export '../counter/counter_flow.dart' show expressCash, afterSale, parkWithPrompt, editCustomerVehicle;
export '../counter/counter_keys.dart' show CounterKeyboard, counterKeyMap, showCounterKeys;
export '../counter/held_bills.dart' show showParked, counterHolds;
export '../counter/tender_sheet.dart' show startCheckout, openShiftDialog, CheckoutDialog;

final billingKey = GlobalKey();

/// The sales counter.
///
/// * Desktop (>= 1200): 60/40. Left: dense parts list, photo grid or service
///   tiles; right: cart table, customer / vehicle chip and the payment dock.
///   Keyboard first (F-keys, ↑/↓, +/−, Del, ? for help) with a scanner guard.
/// * 840–1199 (tablet): the same left pane with a touch cart side pane.
/// * Narrower: compact rows (phone) or the grid, with a sticky cart pill.
///
/// Rebuild scopes: the catalog listens to the search box, catalog/shift data and
/// the cart's pricing terms; the cart pane listens to the cart. This widget
/// itself does not depend on [AppState], so a scan only rebuilds the cart pane.
class BillingScreen extends StatefulWidget {
  const BillingScreen({super.key});
  @override
  State<BillingScreen> createState() => _BillingScreenState();
}

class _BillingScreenState extends State<BillingScreen> {
  final category = ValueNotifier('All parts');
  final counter = CounterController();
  bool _tabletPaneSet = false;

  @override
  void dispose() {
    category.dispose();
    counter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final Widget body;
    if (width >= 1200) {
      // Desktop opens on the part tiles (the switcher still offers the list).
      if (!_tabletPaneSet) {
        _tabletPaneSet = true;
        counter.photos = true;
      }
      final scheme = Theme.of(context).colorScheme;
      body = Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: ListenableBuilder(listenable: counter, builder: (_, _) => CounterLeftPane(category: category, compact: false)),
            ),
            const CounterKeyBar(),
          ]),
        ),
        SizedBox(
          // Wide screens get the full bill grid (with discount and tax columns).
          width: width >= 1700 ? 700 : width >= 1500 ? 580 : 460,
          child: DecoratedBox(
            decoration: BoxDecoration(color: scheme.surface, border: Border(left: BorderSide(color: Theme.of(context).dividerColor))),
            child: const DeskCartPane(),
          ),
        ),
      ]);
    } else if (width >= 840) {
      // Touch tablets open on the photo grid (the switcher still offers the list).
      if (!_tabletPaneSet) {
        _tabletPaneSet = true;
        counter.photos = true;
      }
      // UI polish: tablets keep the cart on screen as a side pane (no bottom sheet).
      final scheme = Theme.of(context).colorScheme;
      body = Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: ListenableBuilder(listenable: counter, builder: (_, _) => CounterLeftPane(category: category, compact: false)),
        ),
        Container(
          width: width >= 1000 ? 400 : 360,
          decoration: BoxDecoration(color: scheme.surface, border: Border(left: BorderSide(color: Theme.of(context).dividerColor))),
          child: const TabletCartPane(),
        ),
      ]);
    } else {
      body = Stack(children: [
        ListenableBuilder(listenable: counter, builder: (_, _) => CounterLeftPane(category: category, compact: true)),
        const Positioned(left: 0, right: 0, bottom: 0, child: CartPill()),
      ]);
    }
    return CounterKeyboard(controller: counter, child: KeyedSubtree(key: billingKey, child: body));
  }
}
