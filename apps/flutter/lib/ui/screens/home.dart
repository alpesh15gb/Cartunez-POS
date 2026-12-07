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
    final pad = width < 600 ? 16.0 : 28.0;
    return ListView(
      key: const ValueKey('home-launcher'),
      padding: EdgeInsets.fromLTRB(pad, pad, pad, 40),
      children: [
        Text(name.isEmpty ? greeting : '$greeting, $name', style: textTheme.headlineSmall),
        const SizedBox(height: 2),
        Text([if (shop.isNotEmpty) shop, formatDay(now)].join(' · '), style: textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 20),
        if (app.canSell) ...[
          const SessionCard(),
          const SizedBox(height: 16),
          const _QuickActions(),
          const SizedBox(height: 24),
        ],
        Text('Choose where you want to work', style: textTheme.titleMedium),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, c) {
          final columns = c.maxWidth >= 1000 ? 3 : c.maxWidth >= 560 ? 2 : 1;
          final tileWidth = (c.maxWidth - 12 * (columns - 1)) / columns;
          return Wrap(spacing: 12, runSpacing: 12, children: [
            for (final ws in sections)
              SizedBox(
                width: tileWidth,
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
        child: Container(
          decoration: BoxDecoration(border: Border(left: BorderSide(color: color, width: 4))),
          padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
          child: Row(children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                const SizedBox(height: 2),
                Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                if (badge != null) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: Brand.warningTint, borderRadius: BorderRadius.circular(99)),
                    child: Text(badge!, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Brand.warning)),
                  ),
                ],
              ]),
            ),
            Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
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
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: shift == null ? scheme.outline : Brand.pay, shape: BoxShape.circle),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(shift == null ? 'Drawer closed' : 'Shift open', style: Theme.of(context).textTheme.titleMedium),
            ),
            Text('Business date ${formatDay(app.businessTime(DateTime.now()))}', style: Theme.of(context).textTheme.bodySmall),
          ]),
          const SizedBox(height: 12),
          if (shift == null)
            Text('Open a shift with the cash in the drawer to start selling.', style: Theme.of(context).textTheme.bodyMedium)
          else
            Wrap(spacing: 28, runSpacing: 10, children: [
              for (final (label, value) in figures)
                Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(label, style: Theme.of(context).textTheme.bodySmall),
                  Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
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
    final actions = <(String, IconData, Color, VoidCallback)>[
      ('New sale', Icons.point_of_sale, Brand.pay, () => context.go('/counter')),
      ('Held bills${holds > 0 ? ' ($holds)' : ''}', Icons.pause_circle_outline, const Color(0xFFC2560C),
          () => showParked(context, ShellScope.of(context))),
      ('Returns & refunds', Icons.assignment_return_outlined, Brand.danger, () => context.go('/orders/returns')),
      ('Reprint receipt', Icons.print_outlined, Brand.teal, () => context.go('/orders/invoices')),
      ('Job cards', Icons.build_circle_outlined, const Color(0xFF0E7C86), () => context.go('/orders/jobs')),
      ('Estimates', Icons.request_quote_outlined, Brand.upi, () => context.go('/orders/estimates')),
    ];
    return LayoutBuilder(builder: (context, c) {
      final columns = c.maxWidth >= 900 ? 6 : c.maxWidth >= 560 ? 3 : 2;
      final w = (c.maxWidth - 10 * (columns - 1)) / columns;
      return Wrap(spacing: 10, runSpacing: 10, children: [
        for (final (label, icon, color, onTap) in actions)
          SizedBox(
            width: w,
            height: 92,
            child: Material(
              color: color,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: ValueKey('quick-$label'),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Icon(icon, color: Colors.white, size: 26),
                    Text(label, maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
                  ]),
                ),
              ),
            ),
          ),
      ]);
    });
  }
}
