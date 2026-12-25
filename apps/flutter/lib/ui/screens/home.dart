import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../main.dart';
import '../../state/app_state.dart';
import '../../core/billing.dart' show Json;
import '../counter/held_bills.dart' show showParked, counterHolds;
import '../purchasing/reorder.dart' show reorderAlerts;
import '../shell.dart';
import '../shift/shift_dialogs.dart';
import '../shift/shift_summary.dart';
import '../theme.dart';
import '../widgets.dart';

/// What each workspace is for, on its launcher tile.
const _blurbs = {
  '/counter': 'Scan parts, bill customers and take payment',
  '/orders': 'Invoices, returns, estimates and job cards',
  '/catalog': 'Parts, prices, bins, labels and stock counts',
  '/purchasing': 'Supplier bills, purchase orders and reorders',
  '/people': 'Customers, credit, vehicles and staff',
  '/shift': 'Cash drawer, dashboard and reports',
  '/settings': 'Business details, counter and sync',
};

/// Sales on the bills of [shift], in minor units.
int shiftSales(AppState app, Json shift) => app
    .list('invoices')
    .where((i) => i['shiftId'] == shift['id'] && i['status'] != 'void')
    .fold(0, (sum, i) => sum + ((i['total'] as num?) ?? 0).toInt());

/// The home launcher: the cashier's session card and quick actions, then one
/// coloured tile per section ("Choose where you want to work").
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final textTheme = Theme.of(context).textTheme;
    final name = '${app.session?.user['name'] ?? ''}'.trim().split(RegExp(r'\s+')).first;
    final shop = '${app.business['tradingName'] ?? app.business['legalName'] ?? ''}'.trim();
    final now = app.businessTime(DateTime.now());
    final greeting = now.hour < 12 ? 'Good morning' : now.hour < 17 ? 'Good afternoon' : 'Good evening';
    final sections = [for (final ws in visibleWorkspaces(app)) if (ws.root != '/home') ws];
    final width = MediaQuery.sizeOf(context).width;
    final pad = width < 600 ? 16.0 : 32.0;
    return ListView(
      key: const ValueKey('home-launcher'),
      padding: EdgeInsets.fromLTRB(pad, pad, pad, 40),
      children: [
        Text(name.isEmpty ? greeting : '$greeting, $name',
            style: textTheme.headlineSmall?.copyWith(fontSize: width < 600 ? 24 : 28, fontWeight: FontWeight.w800, letterSpacing: -0.8)),
        const SizedBox(height: 4),
        Text([if (shop.isNotEmpty) shop, formatDay(now)].join(' · '), style: textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 22),
        if (app.canSell) ...[
          const _QuickActions(),
          const SizedBox(height: 14),
          const SessionCard(),
          const SizedBox(height: 30),
        ],
        Text('Choose where you want to work', style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, c) {
          final columns = c.maxWidth >= 1000 ? 3 : c.maxWidth >= 560 ? 2 : 1;
          final tileWidth = (c.maxWidth - 12 * (columns - 1)) / columns;
          return Wrap(spacing: 12, runSpacing: 12, children: [
            for (final ws in sections)
              ConstrainedBox(
                // One width and at least one height for every tile, so a row
                // lines up whether its description takes one line or two.
                constraints: BoxConstraints.tightFor(width: tileWidth).copyWith(minHeight: 92),
                child: ModuleTile(
                  key: ValueKey('home-tile-${ws.root}'),
                  title: navLabel(ws, app) == 'Reports' && ws.root == '/shift' ? ws.labelFor(app) : ws.label,
                  subtitle: _blurbs[ws.root] ?? ws.visibleTabs(app).first.help,
                  icon: ws.icon,
                  color: Brand.module(ws.root),
                  badge: _badge(app, ws.root),
                  onTap: () => context.go(ws.visibleTabs(app).first.path),
                ),
              ),
          ]);
        }),
      ],
    );
  }

  String? _badge(AppState app, String root) {
    switch (root) {
      case '/purchasing':
        if (!app.canStock) return null;
        final n = reorderAlerts(app).length;
        return n == 0 ? null : '$n to reorder';
      case '/settings':
        return app.pending.isEmpty ? null : '${app.pending.length} waiting';
      default:
        return null;
    }
  }
}

/// A coloured launcher tile for one section.
class ModuleTile extends StatelessWidget {
  const ModuleTile({super.key, required this.title, required this.subtitle, required this.icon, required this.color, required this.onTap, this.badge});
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: scheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(Tokens.rMd)),
              child: Icon(icon, color: scheme.onSurface, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5))),
                  if (badge != null) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: Brand.warningTint, borderRadius: BorderRadius.circular(99)),
                      child: Text(badge!, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Brand.warning)),
                    ),
                  ],
                ]),
                const SizedBox(height: 3),
                Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
              ]),
            ),
            const SizedBox(width: 8),
            Icon(Icons.arrow_forward, size: 18, color: scheme.onSurfaceVariant),
          ]),
        ),
      ),
    );
  }
}

/// The cashier's session: business date, drawer figures and drawer actions.
class SessionCard extends StatelessWidget {
  const SessionCard({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final shift = app.openShift;
    final scheme = Theme.of(context).colorScheme;
    final offline = app.online ? null : 'Reconnect to record this.';
    final figures = shift == null
        ? <(String, String)>[]
        : [
            ('Opened', formatDate(shift['openedAt'])),
            ('Opening cash', app.money(shift['openingCash'] as num?)),
            ('Sales this shift', app.money(shiftSales(app, shift))),
            ('Bills', '${app.list('invoices').where((i) => i['shiftId'] == shift['id']).length}'),
            ('Expected in drawer', app.money(app.expectedCash(shift))),
          ];
    Widget action(String label, IconData icon, VoidCallback? onTap, {bool primary = false}) => Tooltip(
          message: onTap == null ? (offline ?? '') : '',
          child: (primary ? FilledButton.icon : OutlinedButton.icon)(
            key: ValueKey('session-$label'),
            onPressed: onTap,
            icon: Icon(icon, size: 18),
            label: Text(label),
          ),
        );
    return Card(
      key: const ValueKey('session-card'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: shift == null ? scheme.surfaceContainerHigh : Brand.payTint, borderRadius: BorderRadius.circular(99)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.circle, size: 8, color: shift == null ? scheme.outline : Brand.pay),
                const SizedBox(width: 7),
                Text(shift == null ? 'Drawer closed' : 'Shift open',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: shift == null ? scheme.onSurface : Brand.payDeep)),
              ]),
            ),
            const SizedBox(width: 12),
            // At the right edge on every width; phones drop the word "Business"
            // so the date itself is never cut off.
            Expanded(
              child: Text(
                  '${MediaQuery.sizeOf(context).width < 480 ? 'Date' : 'Business date'} ${formatDay(app.businessTime(DateTime.now()))}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end, style: Theme.of(context).textTheme.bodySmall),
            ),
          ]),
          const SizedBox(height: 12),
          if (shift == null)
            Text('Open a shift with the cash in the drawer to start selling.', style: Theme.of(context).textTheme.bodyMedium)
          else
            Wrap(spacing: 28, runSpacing: 10, children: [
              for (final (label, value) in figures)
                Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(label, style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 2),
                  Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.3, fontFeatures: [FontFeature.tabularFigures()])),
                ]),
            ]),
          const SizedBox(height: 14),
          Wrap(spacing: 10, runSpacing: 10, children: [
            if (shift == null)
              action('Open shift', Icons.lock_open, app.online ? () => showOpenShiftDialog(context) : null, primary: true)
            else ...[
              action('Cash in', Icons.add_circle_outline, app.online ? () => recordDrawerMovement(context, shift, 'in') : null),
              action('Cash out', Icons.remove_circle_outline, app.online ? () => recordDrawerMovement(context, shift, 'out') : null),
              action('Summary', Icons.receipt_long_outlined, app.online ? () => showShiftSummary(context, shift) : null),
              action('Close shift', Icons.lock_outline, app.online ? () => closeShift(context, shift) : null),
            ],
          ]),
        ]),
      ),
    );
  }
}

/// Big one-tap actions for the counter's everyday jobs.
class _QuickActions extends StatelessWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final holds = counterHolds(app).length;
    final actions = <(String, IconData, VoidCallback)>[
      ('New sale', Icons.point_of_sale, () => context.go('/counter')),
      ('Held bills${holds > 0 ? ' ($holds)' : ''}', Icons.pause_circle_outline, () => showParked(context, ShellScope.of(context))),
      ('Returns & refunds', Icons.assignment_return_outlined, () => context.go('/orders/returns')),
      ('Reprint receipt', Icons.print_outlined, () => context.go('/orders/invoices')),
      ('Job cards', Icons.build_circle_outlined, () => context.go('/orders/jobs')),
      ('Estimates', Icons.request_quote_outlined, () => context.go('/orders/estimates')),
    ];
    final scheme = Theme.of(context).colorScheme;
    // The everyday job stands out. Ink black reads on the light look; on the
    // dark look it would match the other tiles, so it turns the pay green.
    final dark = Theme.of(context).brightness == Brightness.dark;
    final lead = dark ? Brand.payDeep : Brand.ink;
    final leadIcon = dark ? Colors.white.withValues(alpha: 0.18) : Brand.pay;
    return LayoutBuilder(builder: (context, c) {
      final columns = c.maxWidth >= 900 ? 6 : c.maxWidth >= 560 ? 3 : 2;
      final w = (c.maxWidth - 10 * (columns - 1)) / columns;
      return Wrap(spacing: 10, runSpacing: 10, children: [
        for (final (i, (label, icon, onTap)) in actions.indexed)
          SizedBox(
            width: w,
            height: 100,
            child: Material(
              // The everyday job stands out; the rest stay quiet.
              color: i == 0 ? lead : scheme.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(Tokens.rLg),
                side: i == 0 ? BorderSide.none : BorderSide(color: scheme.outlineVariant),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: ValueKey('quick-$label'),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: i == 0 ? leadIcon : scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(Tokens.rSm + 2),
                      ),
                      child: Icon(icon, color: i == 0 ? Colors.white : scheme.onSurface, size: 19),
                    ),
                    Text(label, maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: i == 0 ? Colors.white : scheme.onSurface, fontWeight: FontWeight.w700, fontSize: 14)),
                  ]),
                ),
              ),
            ),
          ),
      ]);
    });
  }
}
