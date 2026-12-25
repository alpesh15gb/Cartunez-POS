import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../core/billing.dart';
import '../core/opening_stock_printer.dart';
import '../main.dart';
import '../state/app_state.dart';
import 'barcode_scan.dart';
import 'counter/counter_keys.dart' show showKeyHints;
import 'login.dart';
// WS-B: returns desk, customer 360 and collections.
import 'orders/returns.dart';
import 'people/collections.dart';
import 'people/customer_360.dart';
import 'prefs.dart';
import 'purchasing/cost_changes.dart'; // WS-E
import 'purchasing/reorder.dart'; // WS-E
import 'screens/billing.dart';
import 'screens/bills.dart';
import 'screens/dashboard.dart';
import 'screens/home.dart';
import 'screens/inventory.dart';
import 'screens/opening_stock.dart';
import 'screens/online.dart';
import 'screens/online_orders.dart';
import 'screens/people.dart';
import 'screens/purchasing.dart';
import 'screens/receipt.dart';
import 'screens/reports.dart';
import 'screens/sales.dart';
import 'screens/settings.dart';
import 'screens/tools.dart';
import 'shift/pin_counter.dart' show isLockShortcut, lockCounter; // WS-D
import 'theme.dart';
import 'widgets.dart';
// WS-C (workshop)
import 'workshop/estimates.dart';
import 'workshop/jobs.dart';
import 'workshop/serials.dart';
import 'workshop/vehicles.dart';

const _sellers = ['owner', 'manager', 'cashier'];
const _stock = ['owner', 'manager', 'inventory'];
const _everyone = ['owner', 'manager', 'cashier', 'inventory'];
const _managers = ['owner', 'manager'];

/// Opens the record named in a detail link (for example an invoice receipt).
/// Returns null when the record is not on this device (yet).
typedef DetailOpener = Future<void>? Function(BuildContext context, String id);

/// One sub-tab of a workspace, with its own address.
class TabDef {
  const TabDef(this.id, this.label, this.roles, this.help, this.build,
      {required this.path, this.feature, this.detail, this.takesArg = false, this.search = true, this.argIsRecord = true,
      this.navParent});

  /// Stable id used by [ShellController.open] (kept from the old navigation).
  final String id;
  final String label;
  final List<String> roles;
  final String help;

  /// Builds the screen. [arg] is the trailing path segment for tabs that
  /// [takesArg] (for example /reports/:name); null otherwise.
  final Widget Function(BuildContext context, String? arg) build;

  /// Address of this tab, for example /orders/invoices.
  final String path;
  final String? feature;

  /// When set, `path/:id` opens that record over the list.
  final DetailOpener? detail;
  final bool takesArg;

  /// UI polish: false hides the top bar's "Search this list" box on tabs whose
  /// screen does not read it (dashboards, settings, forms with their own box).
  final bool search;

  /// UI polish: for [takesArg] tabs, whether `path/:arg` is a record page (a
  /// customer, a job card) that gets the compact back-arrow header on phones.
  /// False for arguments that only pick a view (for example /reports/:name).
  final bool argIsRecord;

  /// ID of the visible tab for a tool opened from that tab's actions.
  final String? navParent;

  /// [arg] opens a record page (not a list or a view of one).
  bool isRecordPage(String? arg) => arg != null && takesArg && argIsRecord;

  bool get hasArg => takesArg || detail != null;
  bool visibleTo(AppState app) => roles.contains(app.role) && (feature == null || app.feature(feature!));
}

/// A top-level workspace: a nav destination holding one or more sub-tabs.
class Workspace {
  const Workspace(this.root, this.label, this.short, this.icon, this.tabs);

  /// Address of the workspace itself; opens its first tab you may use.
  final String root;
  final String label;

  /// Label for the phone bottom bar and the narrow rail.
  final String short;
  final IconData icon;
  final List<TabDef> tabs;

  String labelFor(AppState app) => root == '/shift' && !app.canSell ? 'Reports' : label;

  List<TabDef> visibleTabs(AppState app) => [for (final t in tabs) if (t.visibleTo(app)) t];
}

Json? _find(List<Json> rows, String id, [List<String> alsoBy = const []]) {
  for (final row in rows) {
    if ('${row['id']}' == id) return row;
  }
  for (final key in alsoBy) {
    for (final row in rows) {
      if ('${row[key]}' == id) return row;
    }
  }
  return null;
}

Future<void>? _openInvoice(BuildContext context, String id) {
  final app = context.appRead;
  final doc = _find([...app.list('invoices'), ...app.list('returns')], id, ['number']);
  return doc == null ? null : showReceipt(context, doc);
}

Future<void>? _openOnlineOrder(BuildContext context, String id) {
  final order = _find(context.appRead.list('onlineOrders'), id, ['incrementId', 'number']);
  return order == null ? null : showOnlineOrder(context, order);
}

Future<void>? _openBill(BuildContext context, String id) {
  final bill = _find(context.appRead.list('purchaseBills'), id, ['billNumber']);
  return bill == null ? null : showBill(context, bill);
}

DetailOpener _openLedger(String kind) => (context, id) {
      final party = _find(context.appRead.list(kind), id);
      return party == null ? null : showLedger(context, kind, party);
    };

final workspaces = <Workspace>[
  // The launcher: session card, quick actions and one tile per section.
  Workspace('/home', 'Home', 'Home', Icons.home_outlined, [
    TabDef('home', 'Home', _everyone, 'Choose where you want to work.', (_, _) => const HomeScreen(),
        path: '/home', search: false),
  ]),
  Workspace('/counter', 'Counter', 'Counter', Icons.point_of_sale_outlined, [
    TabDef('billing', 'Counter', _sellers, 'Scan or pick parts, then take payment.', (_, _) => const BillingScreen(),
        path: '/counter'),
  ]),
  Workspace('/orders', 'Orders & bills', 'Orders', Icons.receipt_long_outlined, [
    TabDef('invoices', 'Invoices & returns', _sellers, 'Reprint receipts, take returns, void invoices and see credit notes.',
        (_, _) => const InvoicesScreen(),
        path: '/orders/invoices', detail: _openInvoice),
    // WS-B
    TabDef('sales-returns', 'Returns & exchange', _sellers,
        'Find a bill by number, receipt barcode, phone or serial. Refund, exchange or give store credit on a customer account.',
        (_, _) => const ReturnsPage(),
        path: '/orders/returns', search: false),
    TabDef('online-orders', 'Online orders', _managers, 'Orders from your Magento store: reserved, sold, waiting for stock or cancelled.',
        (_, _) => const OnlineOrdersScreen(),
        path: '/orders/online', feature: 'onlineStore', detail: _openOnlineOrder),
    // WS-C (workshop)
    TabDef('estimates', 'Estimates', _everyone, 'Quotes for parts, labour and kits; share on WhatsApp, then open a job card.',
        (_, id) => EstimatesScreen(id: id),
        path: '/orders/estimates', search: false, takesArg: true),
    TabDef('jobs', 'Job cards', _everyone, 'Vehicles in the workshop: check-in, work, parts, photos, then one-click invoice.',
        (_, id) => JobsScreen(id: id),
        path: '/orders/jobs', search: false, takesArg: true),
  ]),
  Workspace('/catalog', 'Catalog & stock', 'Stock', Icons.inventory_2_outlined, [
    TabDef('parts', 'Parts', _everyone, 'Parts, prices, stock and labels.', (_, _) => const PartsScreen(), path: '/catalog/parts'),
    TabDef('bins', 'Bins', _stock, 'Racks and bins where stock is kept.', (_, _) => const BinsScreen(), path: '/catalog/bins'),
    TabDef('opening-stock', 'Opening Stock', _stock, 'Count showcase shelves and print their barcode labels.', (_, _) => const OpeningStockScreen(),
        path: '/catalog/opening-stock', search: false),
    TabDef('fitment', 'Fitment', _stock, 'Which vehicles each part fits.', (_, _) => const FitmentScreen(),
        path: '/catalog/fitment', search: false, feature: 'fitment'),
    TabDef('transfers', 'Transfers', _stock, 'Stock sent between branches.', (_, _) => const TransfersScreen(),
        path: '/catalog/transfers', search: false, feature: 'transfers'),
    TabDef('warranty', 'Claims & core refunds', _stock, 'Supplier warranty claims and core deposit refunds.',
        (_, _) => const WarrantyScreen(),
        path: '/catalog/warranty', search: false, feature: 'warranty', navParent: 'serials'),
    TabDef('counts', 'Stock counts', _stock, 'Count a bin and review the difference before stock changes.',
        (_, _) => const StockCountsPage(),
        path: '/catalog/counts', search: false, navParent: 'parts'),
    TabDef('import', 'Import', _stock, 'Add or update many parts from a CSV file.', (_, _) => const CatalogImportPage(),
        path: '/catalog/import', search: false, navParent: 'parts'),
    TabDef('labels', 'Labels', _everyone, 'Barcode labels for parts and bins.', (_, _) => const LabelsPage(),
        path: '/catalog/labels', search: false, navParent: 'parts'),
    TabDef('online', 'Online products', _managers, 'Publish parts to your Magento store and set online prices and availability.',
        (_, _) => const OnlineStoreScreen(),
        path: '/catalog/online', feature: 'onlineStore'),
    // WS-C (workshop)
    TabDef('serials', 'Warranty', _everyone, 'Look up a serial or IMEI, review warranty and find the original bill.',
        (_, _) => const SerialLookupScreen(),
        path: '/catalog/serials', search: false),
  ]),
  Workspace('/purchasing', 'Purchasing', 'Purchasing', Icons.local_shipping_outlined, [
    TabDef('bills', 'Supplier bills', _stock,
        'Enter what suppliers deliver: items, cost, photo of their note. Adds stock and the supplier balance.',
        (_, _) => const BillsScreen(),
        path: '/purchasing/bills', detail: _openBill),
    TabDef('orders', 'Purchase orders', _stock, 'Order from suppliers; enter the bill when the goods arrive.',
        (_, _) => const OrdersScreen(),
        path: '/purchasing/orders'),
    // WS-E: reorder alerts → draft POs; supplier cost rises found while receiving.
    TabDef('reorder', 'Reorder alerts', _stock, 'Parts at or below their reorder level. Make draft purchase orders per supplier in one click.',
        (_, _) => const ReorderScreen(),
        path: '/purchasing/reorder', search: false),
    TabDef('cost-changes', 'Cost changes', _stock, 'Supplier costs that rose since the last purchase, and their effect on your margin.',
        (_, _) => const CostChangesScreen(),
        path: '/purchasing/cost-changes', search: false),
    TabDef('suppliers', 'Suppliers', _stock, 'Suppliers, what you owe each one, payments and returns.',
        (_, _) => const ContactsScreen(kind: 'suppliers'),
        path: '/purchasing/suppliers', detail: _openLedger('suppliers')),
  ]),
  Workspace('/people', 'People & vehicles', 'People', Icons.people_outline, [
    // WS-B: /people/customers/:id opens the customer 360 page.
    TabDef('customers', 'Customers', _sellers, 'Customers, credit (udhaar) balances and payments received.',
        (_, id) => id == null ? const ContactsScreen(kind: 'customers') : Customer360Page(id: id),
        path: '/people/customers', takesArg: true),
    TabDef('collections', 'Collections', _sellers, 'Customers who owe you: collect payments and send WhatsApp reminders.',
        (_, _) => const CollectionsPage(),
        path: '/people/collections'),
    TabDef('staff', 'Staff', _managers /* WS-D: managers set counter PINs */, 'Staff accounts, roles, PINs and who can sign in.', (_, _) => const StaffScreen(),
        path: '/people/staff', search: false),
    // WS-C (workshop)
    TabDef('vehicles', 'Vehicles', _everyone, 'Customer vehicles by registration number, with their jobs and invoices.',
        (_, id) => VehiclesScreen(id: id),
        path: '/people/vehicles', takesArg: true),
  ]),
  Workspace('/shift', 'Shift & reports', 'Shift', Icons.insights_outlined, [
    TabDef('shifts', 'Shifts', _sellers, 'Open and close the cash drawer.', (_, _) => const ShiftsScreen(), path: '/shift'),
    TabDef('tender', 'Tender check', _managers, 'Compare card and UPI takings with your statement.',
        (_, _) => const TenderComparisonPage(),
        path: '/shift/tender', search: false),
    TabDef('dashboard', 'Dashboard', _everyone, 'Today at a glance.', (_, _) => const DashboardScreen(), path: '/dashboard', search: false),
    TabDef('reports', 'Reports', _stock, 'Sales, stock and tax reports with CSV export.',
        (context, name) => ReportsScreen(initial: name, onNameChanged: (next) => context.go('/reports/$next')),
        path: '/reports', argIsRecord: false, search: false, takesArg: true),
  ]),
  // Settings is its own section (the rail shows it at the bottom), not a tab
  // of Shift & reports, so it has one place and one heading.
  Workspace('/settings', 'Settings', 'Settings', Icons.settings_outlined, [
    TabDef('settings', 'Business & counter', _everyone, 'Business details, branches, labels and this counter.',
        (_, _) => const SettingsScreen(),
        path: '/settings', search: false),
    TabDef('sync', 'Sync & audit', _sellers, 'Sales waiting to send and the audit trail.', (_, _) => const SyncScreen(),
        path: '/settings/sync', search: false),
  ]),
];

/// Old section ids that are not a tab id any more.
const _aliases = {
  'credit-notes': 'invoices', 'returns': 'invoices', 'products': 'parts',
  'tender-comparison': 'tender', 'people-suppliers': 'suppliers',
};

TabDef? tabById(String id) {
  final key = _aliases[id] ?? id;
  for (final ws in workspaces) {
    for (final tab in ws.tabs) {
      if (tab.id == key) return tab;
    }
  }
  return null;
}

/// The address for a tab id such as 'suppliers' (null when unknown).
String? pathForId(String id) => tabById(id)?.path;

Workspace workspaceOf(TabDef tab) => workspaces.firstWhere((ws) => ws.tabs.contains(tab));

/// The tab (and trailing argument) shown at [path], or null.
({TabDef tab, String? arg})? matchPath(String path) {
  final clean = path.length > 1 && path.endsWith('/') ? path.substring(0, path.length - 1) : path;
  for (final ws in workspaces) {
    for (final tab in ws.tabs) {
      if (clean == tab.path) return (tab: tab, arg: null);
    }
  }
  for (final ws in workspaces) {
    for (final tab in ws.tabs) {
      if (!tab.hasArg || !clean.startsWith('${tab.path}/')) continue;
      final rest = clean.substring(tab.path.length + 1);
      if (rest.isNotEmpty && !rest.contains('/')) return (tab: tab, arg: Uri.decodeComponent(rest));
    }
  }
  return null;
}

List<Workspace> visibleWorkspaces(AppState app) => [for (final ws in workspaces) if (ws.visibleTabs(app).isNotEmpty) ws];

/// Where a signed-in user lands: the first tab their role may use.
String homePath(AppState app) {
  if (app.role == 'inventory') return '/catalog/parts';
  for (final ws in workspaces) {
    // Staff land where they work (the counter); Home is one tap away.
    if (ws.root == '/home') continue;
    final tabs = ws.visibleTabs(app);
    if (tabs.isNotEmpty) return tabs.first.path;
  }
  return '/settings';
}

/// Navigation and the shared search box.
class ShellController extends ChangeNotifier {
  ShellController({this.navigate});

  /// Id of the tab on screen (for example 'billing' or 'parts').
  String section = '';
  final search = TextEditingController();
  final searchFocus = FocusNode();

  /// Set by the app shell: moves the router to an address. Without it (single
  /// screen widget tests) [open] only switches [section].
  void Function(String path)? navigate;

  /// Opens a tab by id ('suppliers', 'bins', ...) or by address ('/orders/invoices/42').
  void open(String id) {
    final path = id.startsWith('/') ? id : pathForId(id);
    if (navigate != null && path != null) {
      navigate!(path);
      return;
    }
    if (section == id) return;
    section = id;
    search.clear();
    notifyListeners();
  }

  /// The router moved to another tab (link, back button or [open]).
  void arrived(String id) {
    if (section == id) return;
    section = id;
    // Clear after this frame: the search box listeners are being built now.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      search.clear();
      notifyListeners();
    });
  }

  @override
  void dispose() {
    search.dispose();
    searchFocus.dispose();
    super.dispose();
  }
}

class ShellScope extends InheritedNotifier<ShellController> {
  const ShellScope({super.key, required ShellController controller, required super.child}) : super(notifier: controller);
  static ShellController of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ShellScope>()!.notifier!;
}

/// Layout classes. Desktop: full rail and dense content. Tablet / small web:
/// collapsible rail. Phone: bottom navigation bar with a More sheet.
enum DeviceLayout {
  phone,
  tablet,
  desktop;

  static DeviceLayout of(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width >= 1200) return desktop;
    if (width >= 600) return tablet;
    return phone;
  }
}

/// The frame around every workspace: navigation, the top bar and the routed page.
class Shell extends StatefulWidget {
  const Shell({super.key, required this.location, required this.child});

  /// Current address path, for example /orders/invoices.
  final String location;

  /// The routed workspace page.
  final Widget child;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  late final controller = ShellController(navigate: (path) {
    if (mounted) GoRouter.of(context).go(path);
  });
  StreamSubscription<String>? _messages;
  late final OpeningStockPrinter _openingPrinter;
  final _buffer = StringBuffer();
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    controller.section = matchPath(widget.location)?.tab.id ?? '';
    _openingPrinter = OpeningStockPrinter(context.appRead);
    _messages = context.appRead.messages.stream.listen((text) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 5)));
    });
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void didUpdateWidget(Shell old) {
    super.didUpdateWidget(old);
    final id = matchPath(widget.location)?.tab.id;
    if (id != null) controller.arrived(id);
  }

  @override
  void dispose() {
    _messages?.cancel();
    _openingPrinter.dispose();
    HardwareKeyboard.instance.removeHandler(_onKey);
    controller.dispose();
    super.dispose();
  }

  bool _typingInField() {
    final focus = FocusManager.instance.primaryFocus;
    final context = focus?.context;
    if (context == null) return false;
    return context.widget is EditableText || context.findAncestorStateOfType<EditableTextState>() != null;
  }

  /// Keyboard-wedge barcode scanners type fast and end with Enter. Capture them
  /// wherever the cursor is, unless the user is typing into a field.
  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    // WS-D: Ctrl+L / F11 locks the counter for the next person (the cart is kept).
    // Checked first, so it also works on the counter.
    if (isLockShortcut(event)) {
      _buffer.clear();
      unawaited(lockCounter(context.appRead));
      return true;
    }
    // WS-A: on the counter, CounterKeyboard owns the keys (F1 search, F2
    // customer/vehicle, F6 UPI, ...) and the scanner guard. Elsewhere F2 still
    // focuses the search box.
    if (controller.section == 'billing' && CounterKeyboard.active > 0) {
      _buffer.clear();
      return false;
    }
    if (event.synthesized || Navigator.of(context).canPop() ||
        HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isAltPressed ||
        HardwareKeyboard.instance.isMetaPressed) {
      _buffer.clear();
      return false;
    }
    if (event.logicalKey == LogicalKeyboardKey.f2) {
      final match = matchPath(widget.location);
      if (match == null || !match.tab.search || match.tab.isRecordPage(match.arg)) return false;
      controller.searchFocus.requestFocus();
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.f6 && controller.section == 'billing') {
      final context = billingKey.currentContext;
      if (context != null && ModalRoute.of(context)?.isCurrent == true) {
        startCheckout(context, tender: context.appRead.tenderTypes.contains('UPI') ? 'UPI' : null);
      }
      return true;
    }
    if (_typingInField() || !{'billing', 'parts', 'bins'}.contains(controller.section)) {
      _buffer.clear();
      return false;
    }
    final now = DateTime.now();
    if (now.difference(_last).inMilliseconds > 100) _buffer.clear();
    _last = now;
    if (event.logicalKey == LogicalKeyboardKey.enter || event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      final code = _buffer.toString();
      _buffer.clear();
      if (code.isNotEmpty) {
        handleScan(context, controller, code);
        return true;
      }
      return false;
    }
    final char = event.character;
    if (char != null && char.length == 1 && _buffer.length < 512 &&
        (char.codeUnitAt(0) >= 32 || char == '\x1d')) {
      _buffer.write(char);
    }
    return false;
  }

  void _go(String path) => GoRouter.of(context).go(path);

  void _openWorkspace(Workspace ws, AppState app) {
    final tabs = ws.visibleTabs(app);
    // The button reads "Reports" for managers ([navLabel]), so it opens Reports.
    final reports = tabs.where((t) => t.id == 'reports').firstOrNull;
    if (navLabel(ws, app) == 'Reports' && reports != null) return _go(reports.path);
    if (tabs.isNotEmpty) _go(tabs.first.path);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final visible = visibleWorkspaces(app);
    final match = matchPath(widget.location);
    final tab = match?.tab;
    final active = tab == null ? null : workspaceOf(tab);
    final onManagerDashboard = tab?.id == 'dashboard' && app.isManager;
    // UI polish: the search box only where the screen reads it, never on record pages.
    final searchable = tab == null || (tab.search && !tab.isRecordPage(match?.arg));
    if (tab != null && controller.section.isEmpty) controller.section = tab.id;
    final layout = DeviceLayout.of(context);
    final theme = Theme.of(context);

    if (layout == DeviceLayout.phone) {
      return ShellScope(
        controller: controller,
        child: Scaffold(
          body: SafeArea(
            bottom: false,
            child: Column(children: [
              _TopBar(controller: controller, layout: layout, searchable: searchable),
              Expanded(child: widget.child),
            ]),
          ),
          bottomNavigationBar: _PhoneNav(
            visible: visible,
            active: onManagerDashboard ? null : active,
            onOpen: (ws) => _openWorkspace(ws, app),
            onScan: () async {
              final code = await requestBarcode(context);
              if (code != null && context.mounted) handleScan(context, controller, code);
            },
            onMore: () => _moreSheet(context, visible, app),
          ),
        ),
      );
    }

    final desktop = layout == DeviceLayout.desktop;
    final content = desktop
        ? Theme(data: theme.copyWith(visualDensity: VisualDensity.compact), child: widget.child)
        : widget.child;
    return ShellScope(
      controller: controller,
      child: Scaffold(
        body: Row(children: [
          _Rail(
            workspaces: visible,
            active: onManagerDashboard ? null : active,
            onOpen: (ws) => _openWorkspace(ws, app),
            onDashboard: app.isManager ? () => _go('/dashboard') : null,
            onHome: () => _go('/home'),
            dashboardSelected: onManagerDashboard,
            onSettings: () => _go('/settings'),
            settingsSelected: active?.root == '/settings',
          ),
          Expanded(
            child: Column(children: [
              _TopBar(controller: controller, layout: layout, searchable: searchable),
              Expanded(child: content),
            ]),
          ),
        ]),
      ),
    );
  }

  void _moreSheet(BuildContext context, List<Workspace> visible, AppState app) {
    final prefs = UiPrefsScope.maybeOf(context);
    final entries = <(IconData, String, String)>[
      for (final ws in visible)
        if (!_phoneRoots.contains(ws.root)) (ws.icon, ws.label, ws.visibleTabs(app).first.path),
      // Settings comes from its workspace above; Sync & audit stays one tap away.
      for (final id in const ['import', 'labels', 'counts', 'reports', 'dashboard', 'sync'])
        // Not twice: no Reports entry when the bottom bar already says Reports.
        if (tabById(id)!.visibleTo(app) && !(id == 'reports' && visible.any((ws) => ws.root == '/shift' && navLabel(ws, app) == 'Reports'))) (_moreIcons[id]!, tabById(id)!.label, tabById(id)!.path),
    ];
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * 0.8),
          child: ListView(shrinkWrap: true, children: [
            for (final (icon, label, path) in entries)
              ListTile(
                leading: Icon(icon),
                title: Text(label),
                selected: widget.location == path || widget.location.startsWith('$path/'),
                onTap: () {
                  Navigator.pop(sheet);
                  _go(path);
                },
              ),
            if (prefs != null) ...[
              const Divider(),
              ListTile(
                leading: Icon(prefs.appearance.icon),
                title: const Text('Appearance'),
                trailing: Text(prefs.appearance.label),
                onTap: () => prefs.setAppearance(prefs.appearance.next),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

/// One-word label for the rail and the phone bar. Shift & reports reads
/// "Reports" for owners and managers, who mostly come for figures, and
/// "Shift" for cashiers, who come to open and close the drawer.
String navLabel(Workspace ws, AppState app) =>
    ws.root == '/shift' ? (app.isManager || !app.canSell ? 'Reports' : 'Shift') : ws.short;

/// Workspaces on the phone bottom bar; the rest live under More. The counter
/// sits in the middle as the raised "sell" button.
const _phoneRoots = ['/orders', '/catalog', '/counter', '/shift'];

const _moreIcons = {
  'import': Icons.upload_file,
  'labels': Icons.qr_code_2,
  'counts': Icons.fact_check_outlined,
  'reports': Icons.bar_chart_outlined,
  'dashboard': Icons.insights_outlined,
  'settings': Icons.tune_outlined,
  'sync': Icons.sync,
};

class _PhoneNav extends StatelessWidget {
  const _PhoneNav({required this.visible, required this.active, required this.onOpen, required this.onScan, required this.onMore});
  final List<Workspace> visible;
  final Workspace? active;
  final void Function(Workspace) onOpen;
  final VoidCallback onScan;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final primary = [for (final root in _phoneRoots) ...visible.where((ws) => ws.root == root)];
    final index = active == null ? -1 : primary.indexOf(active!);
    final scheme = Theme.of(context).colorScheme;
    Widget icon(Workspace ws, bool selected) {
      if (ws.root == '/counter') {
        // The everyday job gets a raised button in the middle of the bar.
        return Container(
          key: const ValueKey('phone-nav-sell'),
          width: 46,
          height: 34,
          decoration: BoxDecoration(
            color: selected ? scheme.primary : scheme.onSurface,
            borderRadius: BorderRadius.circular(12),
            boxShadow: const [BoxShadow(color: Color(0x2917181C), blurRadius: 10, offset: Offset(0, 4))],
          ),
          // The icon takes the matching "on" colour so it stays visible in the
          // dark look too, where onSurface is a light fill.
          child: Icon(Icons.point_of_sale, color: selected ? scheme.onPrimary : scheme.surface, size: 21),
        );
      }
      final data = ws.root == '/catalog' ? Icons.qr_code_scanner : (selected ? (_filled[ws.root] ?? ws.icon) : ws.icon);
      return Icon(data);
    }

    return DecoratedBox(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: scheme.outlineVariant))),
      child: NavigationBar(
        selectedIndex: index < 0 ? primary.length : index,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        indicatorColor: Colors.transparent,
        onDestinationSelected: (i) {
          if (i >= primary.length) return onMore();
          // Tapping Stock again opens the camera scanner.
          if (i == index && primary[i].root == '/catalog' && supportsBarcodeCamera) return onScan();
          onOpen(primary[i]);
        },
        destinations: [
          for (final ws in primary)
            NavigationDestination(
              icon: icon(ws, false),
              selectedIcon: icon(ws, true),
              label: navLabel(ws, context.app),
              tooltip: ws.root == '/catalog' ? 'Stock (tap again to scan)' : ws.label,
            ),
          const NavigationDestination(icon: Icon(Icons.more_horiz), label: 'More'),
        ],
      ),
    );
  }
}

/// Desktop: a labelled sidebar that can fold to icons. Tablet: an icon rail.
class _Rail extends StatelessWidget {
  const _Rail({required this.workspaces, required this.active, required this.onOpen, required this.onDashboard,
    required this.dashboardSelected, required this.onSettings, required this.settingsSelected, required this.onHome});
  final VoidCallback onHome;
  final List<Workspace> workspaces;
  final Workspace? active;
  final void Function(Workspace) onOpen;
  final VoidCallback? onDashboard;
  final bool dashboardSelected;
  final VoidCallback onSettings;
  final bool settingsSelected;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final prefs = UiPrefsScope.maybeOf(context);
    final desktop = DeviceLayout.of(context) == DeviceLayout.desktop;
    final wantExpanded = desktop && !(prefs?.sidebarCollapsed ?? false);
    final scheme = Theme.of(context).colorScheme;
    final attention = app.pending.isNotEmpty || app.list('conflicts').any((c) => c['status'] == 'pending');
    final user = '${app.session?.user['name'] ?? ''}'.trim();
    final initials = user.isEmpty ? '?' : user.split(RegExp(r'\s+')).take(2).map((w) => w[0].toUpperCase()).join();
    final shop = '${app.business['tradingName'] ?? app.business['legalName'] ?? 'Cartunez POS'}';
    final branch = '${app.snapshot['branch']?['name'] ?? app.session?.branchId ?? ''}';
    // Short windows (a 1366x768 laptop browser is ~650 px tall) tighten the rail
    // so every destination stays visible instead of scrolling out of sight.
    final dense = MediaQuery.sizeOf(context).height < 780;
    final avatar = CircleAvatar(
      radius: 16,
      backgroundColor: scheme.primaryContainer,
      child: Text(initials, style: TextStyle(color: scheme.onPrimaryContainer, fontSize: 12, fontWeight: FontWeight.w700)),
    );
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      width: wantExpanded ? 248 : 84,
      decoration: BoxDecoration(color: scheme.surface, border: Border(right: BorderSide(color: scheme.outlineVariant))),
      // While the rail widens, keep the icon layout until the labels fit, so
      // the row of logo, shop name and labels never overflows mid-animation.
      child: LayoutBuilder(builder: (context, size) {
        final expanded = wantExpanded && size.maxWidth >= 200;
        final destinations = <(String, String, IconData, IconData, bool, bool, VoidCallback)>[
          // Settings has its own place at the bottom of the rail.
          for (final ws in workspaces.where((ws) => ws.root != '/settings')) ...[
            (expanded ? ws.labelFor(app) : navLabel(ws, app), ws.labelFor(app), ws.icon, _filled[ws.root] ?? ws.icon,
                ws == active && !settingsSelected, ws.root == '/shift' && attention, () => onOpen(ws)),
            if (ws.root == '/counter' && onDashboard != null)
              ('Dashboard', 'Dashboard', Icons.dashboard_outlined, Icons.dashboard, dashboardSelected, false, onDashboard!),
          ],
        ];
        return SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: EdgeInsets.fromLTRB(expanded ? 14 : 0, dense ? 12 : 18, expanded ? 14 : 0, dense ? 10 : 16),
            child: Tooltip(
              message: '$shop · Home',
              child: expanded
                  ? InkWell(
                      key: const ValueKey('rail-home'),
                      borderRadius: BorderRadius.circular(Tokens.rMd),
                      onTap: onHome,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Row(children: [
                          const BrandMark(size: 36),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                              Text(shop, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, letterSpacing: -0.2, color: scheme.onSurface)),
                              Text(branch.isEmpty ? 'Point of sale' : branch, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                            ]),
                          ),
                        ]),
                      ),
                    )
                  : Center(
                      child: InkWell(
                        key: const ValueKey('rail-home'),
                        borderRadius: BorderRadius.circular(Tokens.rMd),
                        onTap: onHome,
                        child: const BrandMark(size: 40),
                      ),
                    ),
            ),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(26, 0, 14, 6),
              child: Text('WORKSPACE', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.9, color: scheme.onSurfaceVariant)),
            ),
          Expanded(
            child: ListView(padding: EdgeInsets.symmetric(horizontal: expanded ? 12 : 8), children: [
              for (final (label, full, icon, filled, selected, showBadge, open) in destinations)
                _RailItem(label: label, tooltip: full, icon: selected ? filled : icon, selected: selected, badge: showBadge, onTap: open,
                    dense: dense, expanded: expanded),
            ]),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: expanded ? 12 : 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _RailItem(label: 'Settings', tooltip: 'Settings', icon: settingsSelected ? Icons.settings : Icons.settings_outlined,
                  selected: settingsSelected, badge: false, onTap: onSettings, dense: dense, expanded: expanded),
              if (desktop && prefs != null)
                _RailItem(
                  key: const ValueKey('sidebar-toggle'),
                  label: expanded ? 'Collapse' : 'Expand',
                  tooltip: expanded ? 'Collapse sidebar' : 'Expand sidebar',
                  icon: expanded ? Icons.keyboard_double_arrow_left : Icons.keyboard_double_arrow_right,
                  selected: false, badge: false, onTap: prefs.toggleSidebar, dense: dense, expanded: expanded, quiet: true),
            ]),
          ),
          Divider(height: dense ? 12 : 20, indent: 14, endIndent: 14),
          Padding(
            padding: EdgeInsets.fromLTRB(expanded ? 18 : 8, 0, expanded ? 14 : 8, dense ? 10 : 16),
            child: Tooltip(
              message: '$branch\n$user · ${titleCase(app.role)}',
              child: expanded
                  ? Row(children: [
                      avatar,
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                          Text(user.isEmpty ? titleCase(app.role) : user, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: scheme.onSurface)),
                          Text(titleCase(app.role), maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant)),
                        ]),
                      ),
                    ])
                  : Column(children: [
                      avatar,
                      const SizedBox(height: 4),
                      Text(branch, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 10.5)),
                    ]),
            ),
          ),
        ]),
      );
      }),
    );
  }
}

const _filled = {
  '/home': Icons.home,
  '/counter': Icons.point_of_sale,
  '/orders': Icons.receipt_long,
  '/catalog': Icons.inventory_2,
  '/purchasing': Icons.local_shipping,
  '/people': Icons.people,
  '/shift': Icons.insights,
  '/settings': Icons.settings,
};

class _RailItem extends StatelessWidget {
  const _RailItem({super.key, required this.label, required this.tooltip, required this.icon, required this.selected, required this.badge,
    required this.onTap, this.dense = false, this.expanded = false, this.quiet = false});
  final bool dense;
  final bool expanded;

  /// A housekeeping entry (collapse): muted and smaller.
  final bool quiet;
  final String label;
  final String tooltip;
  final IconData icon;
  final bool selected;
  final bool badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = selected ? scheme.onPrimaryContainer : quiet ? scheme.onSurfaceVariant : scheme.onSurface;
    final iconColor = selected ? scheme.primary : scheme.onSurfaceVariant;
    final glyph = Badge(
      isLabelVisible: badge,
      backgroundColor: const Color(0xFFF0A43A),
      smallSize: 8,
      child: Icon(icon, size: expanded ? 20 : (dense ? 21 : 22), color: iconColor),
    );
    final Widget body;
    if (expanded) {
      body = Padding(
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: dense ? 8 : 10),
        child: Row(children: [
          glyph,
          const SizedBox(width: 12),
          Expanded(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: fg, fontSize: quiet ? 13 : 14, height: 1.2, fontWeight: selected ? FontWeight.w600 : FontWeight.w500)),
          ),
        ]),
      );
    } else {
      // Full width so every icon and label sits on the rail's centre line,
      // not hugging the left edge at its own text width.
      body = Padding(
        padding: EdgeInsets.fromLTRB(3, dense ? 7 : 9, 3, dense ? 6 : 8),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
          const SizedBox(width: double.infinity),
          glyph,
          SizedBox(height: dense ? 3 : 4),
          Builder(builder: (context) {
            final text = Text(label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: fg, fontSize: 11, height: 1.15, fontWeight: selected ? FontWeight.w700 : FontWeight.w500));
            // One long word (Dashboard, Purchasing) shrinks instead of breaking mid-word.
            return label.contains(' ') ? text : FittedBox(fit: BoxFit.scaleDown, child: text);
          }),
        ]),
      );
    }
    return Padding(
      padding: EdgeInsets.symmetric(vertical: dense ? 1 : 2),
      child: Tooltip(
        message: expanded || tooltip == label ? '' : tooltip,
        waitDuration: const Duration(milliseconds: 400),
        child: Material(
          color: selected ? scheme.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: onTap, child: body),
        ),
      ),
    );
  }
}

/// A routed workspace page: heading, sub-tabs and the tab's screen. Detail
/// links (path/:id) open the record over the list, then return to the list.
class WorkspacePage extends StatefulWidget {
  const WorkspacePage({super.key, required this.tab, this.arg});
  final TabDef tab;
  final String? arg;

  @override
  State<WorkspacePage> createState() => _WorkspacePageState();
}

class _WorkspacePageState extends State<WorkspacePage> {
  String? _opening;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _maybeOpenDetail();
  }

  @override
  void didUpdateWidget(WorkspacePage old) {
    super.didUpdateWidget(old);
    if (old.arg != widget.arg) _opening = null;
    _maybeOpenDetail();
  }

  void _maybeOpenDetail() {
    final id = widget.arg;
    final opener = widget.tab.detail;
    if (id == null || opener == null || _opening == id) return;
    _opening = id;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || widget.arg != id) return;
      final app = context.appRead;
      final shown = opener(context, id);
      if (shown == null) {
        // Not on this device yet: wait for the first sync before giving up.
        if (app.lastSync == null) {
          _opening = null;
          return;
        }
        app.toast('${widget.tab.label}: "$id" was not found on this register.');
        if (mounted && widget.arg == id) context.go(widget.tab.path);
        return;
      }
      await shown;
      if (mounted && widget.arg == id) context.go(widget.tab.path);
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    if (widget.arg != null && _opening == null) _maybeOpenDetail();
    final tab = widget.tab;
    final body = tab.build(context, tab.takesArg ? widget.arg : null);
    if (tab.id == 'billing' || tab.id == 'home') return body;
    final ws = workspaceOf(tab);
    final managerDashboard = tab.id == 'dashboard' && app.isManager;
    final tabs = [
      for (final destination in ws.visibleTabs(app))
        if (destination.navParent == null && !(destination.id == 'dashboard' && app.isManager)) destination,
    ];
    final layout = DeviceLayout.of(context);
    final pad = switch (layout) { DeviceLayout.phone => 16.0, DeviceLayout.tablet => 28.0, DeviceLayout.desktop => 32.0 };
    final textTheme = Theme.of(context).textTheme;
    // UI polish: on phones a record page (a customer, a job card) gets a
    // compact back-arrow header instead of the workspace heading and tabs.
    if (layout == DeviceLayout.phone && tab.isRecordPage(widget.arg)) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Material(
          key: const ValueKey('record-app-bar'),
          color: Theme.of(context).colorScheme.surface,
          child: SizedBox(
            height: 48,
            child: Row(children: [
              IconButton(
                tooltip: 'Back to ${tab.label.toLowerCase()}',
                onPressed: () => context.go(tab.path),
                icon: const Icon(Icons.arrow_back),
              ),
              Expanded(child: Text(tab.label, overflow: TextOverflow.ellipsis, style: textTheme.titleMedium)),
            ]),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [body]),
        ),
      ]);
    }
    final strip = !managerDashboard && tabs.length > 1;
    final phone = layout == DeviceLayout.phone;
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pad, phone ? 16 : 24, pad, strip ? 4 : 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(managerDashboard ? tab.label : ws.labelFor(app),
                style: (phone ? textTheme.titleLarge?.copyWith(fontSize: 22) : textTheme.headlineSmall?.copyWith(fontSize: 26))
                    ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.6)),
            const SizedBox(height: 4),
            Text(tab.help, style: textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            if (strip) ...[
              SizedBox(height: phone ? 14 : 18),
              WorkspaceTabStrip(tabs: tabs, selected: tab.navParent ?? tab.id, onSelect: (t) => context.go(t.path)),
            ],
          ]),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(pad, phone ? 12 : 16, pad, 0),
          child: body,
        ),
      ],
    );
  }
}

/// Wrap the primary destinations so labels remain readable at narrow widths.
class WorkspaceTabStrip extends StatelessWidget {
  const WorkspaceTabStrip({super.key, required this.tabs, required this.selected, required this.onSelect});
  final List<TabDef> tabs;
  final String selected;
  final ValueChanged<TabDef> onSelect;

  @override
  Widget build(BuildContext context) {
    final reorderCount = tabs.any((tab) => tab.id == 'reorder') ? reorderAlerts(context.app).length : 0;
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 6,
      runSpacing: 8,
      children: [
        for (final tab in tabs)
          ChoiceChip(
            key: ValueKey('workspace-tab-${tab.id}'),
            label: Text(tab.id == 'reorder' && reorderCount > 0 ? '${tab.label} ($reorderCount)' : tab.label),
            selected: tab.id == selected,
            showCheckmark: false,
            side: tab.id == selected ? BorderSide.none : BorderSide(color: scheme.outlineVariant),
            backgroundColor: scheme.surface,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            onSelected: (_) => onSelect(tab),
          ),
      ],
    );
  }
}


class _TopBar extends StatelessWidget {
  const _TopBar({required this.controller, required this.layout, this.searchable = true});
  final ShellController controller;
  final DeviceLayout layout;

  /// False hides the search box (the tab's screen does not read it).
  final bool searchable;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final narrow = layout == DeviceLayout.phone;
    // UI polish: below ~420 px the connection status is a dot only, so the
    // search box keeps room for its placeholder.
    final tiny = MediaQuery.sizeOf(context).width < 420;
    final scheme = Theme.of(context).colorScheme;
    final prefs = UiPrefsScope.maybeOf(context);
    final offlineInk = Theme.of(context).brightness == Brightness.dark ? const Color(0xFFFFC46B) : Brand.warning;
    final status = Row(mainAxisSize: MainAxisSize.min, children: [
      Tooltip(
        message: app.online ? 'Connected. Tap to refresh.' : 'Offline. Tap to retry.',
        child: Material(
          color: tiny ? Colors.transparent : (app.online ? scheme.surfaceContainer : Brand.warningTint),
          shape: StadiumBorder(side: tiny ? BorderSide.none : BorderSide(color: app.online ? scheme.outlineVariant : Colors.transparent)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => app.sync(loud: true),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: tiny ? 8 : 11, vertical: 7),
              child: ValueListenableBuilder<bool>(
                valueListenable: app.syncState.syncingNotifier,
                builder: (context, syncing, _) => Row(mainAxisSize: MainAxisSize.min, children: [
                  syncing
                      ? const SizedBox(width: 10, height: 10, child: CircularProgressIndicator(strokeWidth: 1.6))
                      : Icon(Icons.circle, size: tiny ? 11 : 8, color: app.online ? Brand.pay : const Color(0xFFE08A1E),
                          semanticLabel: app.online ? 'Online' : 'Offline'),
                  if (!tiny) ...[
                    const SizedBox(width: 7),
                    Text(app.online ? 'Online' : 'Offline',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: app.online ? scheme.onSurfaceVariant : offlineInk)),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ),
      if (!tiny && app.pending.isNotEmpty && app.canSell) ...[
        const SizedBox(width: 6),
        Tooltip(
          message: 'Open Sync & audit to confirm or send waiting sales',
          child: ActionChip(
            visualDensity: VisualDensity.compact,
            backgroundColor: Brand.warningTint,
            side: BorderSide.none,
            label: Text(
              '${app.pending.length} waiting',
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Brand.warning),
            ),
            onPressed: () => controller.open('sync'),
          ),
        ),
      ],
    ]);
    final scans = {'billing', 'parts', 'bins'}.contains(controller.section);
    final quietBorder = OutlineInputBorder(borderRadius: BorderRadius.circular(Tokens.rMd), borderSide: BorderSide(color: scheme.outlineVariant));
    final iconStyle = IconButton.styleFrom(foregroundColor: scheme.onSurfaceVariant);
    return Container(
      height: narrow ? 60 : 64,
      padding: EdgeInsets.symmetric(horizontal: narrow ? 10 : layout == DeviceLayout.desktop ? 24 : 14),
      decoration: BoxDecoration(color: scheme.surface, border: Border(bottom: BorderSide(color: scheme.outlineVariant))),
      child: Row(children: [
        // Phones have no rail, so the logo leads the bar and takes you Home
        // (otherwise only under More). Screens with a search box keep the room.
        if (!searchable && narrow) ...[
          Tooltip(
            message: 'Home',
            child: InkWell(
              key: const ValueKey('top-bar-home'),
              borderRadius: BorderRadius.circular(Tokens.rMd),
              onTap: () => GoRouter.of(context).go('/home'),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const BrandMark(size: 28),
                    // No search box here, so even a small phone has room for the name.
                    if (MediaQuery.sizeOf(context).width >= 340) ...[
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 150),
                        child: Text(
                          '${app.business['tradingName'] ?? app.business['legalName'] ?? 'Cartunez POS'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, letterSpacing: -0.2, color: scheme.onSurface),
                        ),
                      ),
                    ],
                  ]),
                ),
              ),
            ),
          ),
          const Spacer(),
        ] else if (!searchable)
          const Spacer()
        else
          Expanded(
            child: Row(children: [
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: TextField(
                    key: controller.section == 'vehicles' ? const ValueKey('vehicle-list-search') : null,
                    controller: controller.search,
                    focusNode: controller.searchFocus,
                    textInputAction: TextInputAction.search,
                    style: const TextStyle(fontSize: 14.5),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: scheme.surfaceContainer,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      enabledBorder: quietBorder,
                      border: quietBorder,
                      hintText: switch (controller.section) {
                        'billing' => narrow ? 'Find a part' : showKeyHints(context) ? 'Search or scan parts  (F1)' : 'Search or scan parts',
                        'vehicles' => tiny ? 'Find a vehicle' : 'Registration, VIN or owner',
                        'orders' => tiny ? 'Find an order' : 'Find purchase orders',
                        'shifts' => tiny ? 'Find a shift' : 'Find shifts',
                        _ => tiny ? 'Search' : 'Search this list',
                      },
                      prefixIcon: const Icon(Icons.search, size: 20),
                      suffixIcon: ValueListenableBuilder(
                        valueListenable: controller.search,
                        builder: (_, value, _) => value.text.isEmpty
                            ? const SizedBox.shrink()
                            : IconButton(tooltip: 'Clear search', icon: const Icon(Icons.close, size: 18), onPressed: controller.search.clear),
                      ),
                    ),
                    onSubmitted: (value) {
                      if (scans && value.trim().isNotEmpty) handleScan(context, controller, value);
                    },
                  ),
                ),
              ),
              if (scans) ...[
                SizedBox(width: tiny ? 4 : 8),
                IconButton.filledTonal(
                  tooltip: 'Scan barcode',
                  visualDensity: tiny ? VisualDensity.compact : null,
                  style: IconButton.styleFrom(
                    minimumSize: const Size(46, 46),
                    backgroundColor: scheme.primaryContainer,
                    foregroundColor: scheme.onPrimaryContainer,
                  ),
                  onPressed: () async {
                    final code = await requestBarcode(context);
                    if (code != null && context.mounted) handleScan(context, controller, code);
                  },
                  icon: const Icon(Icons.qr_code_scanner),
                ),
              ],
            ]),
          ),
        SizedBox(width: searchable ? (tiny ? 4 : 12) : 0),
        status,
        if (!narrow) const SizedBox(width: 6),
        if (!narrow && prefs != null)
          IconButton(
            style: iconStyle,
            tooltip: 'Appearance: ${prefs.appearance.label} (switch to ${prefs.appearance.next.label})',
            onPressed: () => prefs.setAppearance(prefs.appearance.next),
            icon: Icon(prefs.appearance.icon),
          ),
        // WS-D: switch user / lock the counter.
        IconButton(
          style: iconStyle,
          tooltip: 'Switch user (Ctrl+L)',
          visualDensity: tiny ? VisualDensity.compact : null,
          onPressed: () => lockCounter(app),
          icon: const Icon(Icons.switch_account_outlined),
        ),
        if (app.canSell)
          Badge(
            isLabelVisible: counterHolds(app).isNotEmpty, // Integration: job reservations are not counter bills
            label: Text('${counterHolds(app).length}'),
            offset: const Offset(-4, 4),
            child: IconButton(
              style: iconStyle,
              tooltip: 'Held bills',
              visualDensity: tiny ? VisualDensity.compact : null,
              onPressed: () => showParked(context, controller),
              icon: const Icon(Icons.pause_circle_outline),
            ),
          ),
        if (layout == DeviceLayout.desktop) const _UserChip(),
      ]),
    );
  }
}

/// Shop, branch and the signed-in person, at the right of the desktop top bar.
class _UserChip extends StatelessWidget {
  const _UserChip();

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final scheme = Theme.of(context).colorScheme;
    final user = '${app.session?.user['name'] ?? ''}'.trim();
    final initials = user.isEmpty ? '?' : user.split(RegExp(r'\s+')).take(2).map((w) => w[0].toUpperCase()).join();
    final shop = '${app.business['tradingName'] ?? app.business['legalName'] ?? 'Cartunez POS'}';
    final branch = '${app.snapshot['branch']?['name'] ?? ''}';
    return Container(
      key: const ValueKey('top-user-chip'),
      margin: const EdgeInsets.only(left: 10),
      padding: const EdgeInsets.fromLTRB(12, 0, 0, 0),
      decoration: BoxDecoration(border: Border(left: BorderSide(color: scheme.outlineVariant))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 190),
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
            Text(user.isEmpty ? titleCase(app.role) : '$user · ${titleCase(app.role)}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            Text(branch.isEmpty ? shop : '$shop · $branch',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant)),
          ]),
        ),
        const SizedBox(width: 10),
        CircleAvatar(
          radius: 17,
          backgroundColor: scheme.primary,
          child: Text(initials, style: TextStyle(color: scheme.onPrimary, fontSize: 12, fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }
}
