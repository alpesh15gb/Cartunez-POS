part of 'app_state.dart';

/// Session, server calls, the offline sales queue, the online flag and the
/// 15-second refresh. Notifies on session, connection and sync-status changes;
/// when the server data (snapshot) or the queue changes it also pokes the
/// catalog and shift controllers so their listeners refresh.
class SyncState extends ChangeNotifier {
  SyncState._(this._app);
  final AppState _app;

  late LocalStore _store;
  bool online = false;
  Future<void>? _syncTask;
  bool get syncing => _syncTask != null;
  /// Dedicated notifier for top-bar sync indicator and sync buttons so starting/ending
  /// a background sync never rebuilds the entire application tree.
  final ValueNotifier<bool> syncingNotifier = ValueNotifier(false);
  Session? session;
  Json connection = {'api': 'https://pos.cartunez.in/api/v1', 'organizationId': '', 'branchId': ''};
  Json snapshot = {};
  List<Json> pending = [];
  String? lastSync;
  String? sessionProblem;
  Timer? _timer;

  /// One-line messages for the snackbar; the shell listens to this.
  final messages = StreamController<String>.broadcast();
  void toast(String text) => messages.add(text);

  Object? _settingsSource;
  Json _settingsCache = const <String, dynamic>{};
  final Map<String, Object?> _listSource = {};
  final Map<String, List<Json>> _listCache = {};

  Json get settings {
    final raw = snapshot['settings'];
    if (raw is! Map) return <String, dynamic>{};
    if (!identical(_settingsSource, raw)) {
      _settingsSource = raw;
      _settingsCache = raw is Json ? raw : Map<String, dynamic>.from(raw);
    }
    return _settingsCache;
  }

  List<Json> list(String key) {
    final raw = snapshot[key];
    if (raw is! List || raw.isEmpty) return <Json>[];
    if (!identical(_listSource[key], raw)) {
      _listSource[key] = raw;
      _listCache[key] = _jsonList(raw);
    }
    return List<Json>.of(_listCache[key]!);
  }

  Object? _seenSnapshot;
  int _seenPending = 0;
  Session? _seenSession;

  /// Notifies sync listeners, and the catalog/shift controllers when the data
  /// they derive from (snapshot, queue, signed-in cashier) has changed.
  void _changed() {
    if (!identical(_seenSnapshot, snapshot) || _seenPending != pending.length || !identical(_seenSession, session)) {
      _seenSnapshot = snapshot;
      _seenPending = pending.length;
      _seenSession = session;
      _app.catalogState._touch();
      _app.shiftState._touch();
    }
    notifyListeners();
  }

  // ---------- lifecycle ----------
  /// On the web the app is served by the shop server itself, so it signs in to
  /// that same server. installation.json (written by the VPS release) adds the
  /// organization and branch codes.
  Future<Json> _installationDefaults() async {
    final defaults = {...connection, 'api': '${Uri.base.origin}/api/v1'};
    try {
      final data = await fetchJson(Uri.base.resolve('/installation.json'));
      if (data is Map) {
        return {
          ...defaults,
          if (data['apiUrl'] is String) 'api': data['apiUrl'],
          if (data['organizationId'] is String) 'organizationId': data['organizationId'],
          if (data['branchId'] is String) 'branchId': data['branchId'],
        };
      }
    } catch (_) {}
    return defaults;
  }

  Future<void> _loadConnection() async {
    final saved = await _store.read('connection');
    if (saved is Map) {
      connection = {...connection, ...Map<String, dynamic>.from(saved)};
    } else if (kIsWeb) {
      connection = await _installationDefaults();
    }
  }

  Future<void> _loadWorkspace() async {
    session = Session.fromJson(await _store.read('session'));
    if (session != null && !_validSession(session!)) {
      session = null;
      sessionProblem = 'Sign in again to open your saved register.';
    }
    if (session != null) {
      final results = await Future.wait([
        _store.read(session!.scope),
        _store.read('${session!.scope}:cart'),
      ]);
      final workspace = results[0];
      final savedCart = results[1];
      if (workspace is Map) {
        snapshot = Map<String, dynamic>.from(workspace['snapshot'] as Map? ?? {});
        pending = _jsonList(workspace['pending']);
        lastSync = workspace['lastSync'] as String?;
        final cartMap = savedCart is Map ? savedCart : (workspace['cart'] is Map ? workspace['cart'] as Map : null);
        if (cartMap != null) _app.cartState._restore(Map<String, dynamic>.from(cartMap));
      } else {
        session = null;
      }
    }
    _changed();
  }

  bool _validSession(Session s) =>
      DateTime.tryParse(s.expiresAt)?.isAfter(DateTime.now()) == true;

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _app.sync());
  }

  Future<void> _saveWorkspace() async {
    final s = session;
    if (s == null) return;
    await _store.write(s.scope, {
      'snapshot': snapshot,
      'pending': pending,
      'lastSync': lastSync,
    });
  }

  Future<void> _saveCart() async {
    final s = session;
    if (s == null) return;
    await _store.write('${s.scope}:cart', _app.cartState.cart);
  }

  // ---------- session ----------
  Future<void> login({
    required String api,
    required String organizationId,
    required String branchId,
    required String email,
    required String password,
  }) async {
    final address = api.trim().replaceAll(RegExp(r'/+$'), '');
    final auth = await request(address, '', '/auth/login', body: {
      'email': email.trim(),
      'password': password,
      'organizationId': organizationId.trim(),
      'branchId': branchId.trim(),
    }) as Map;
    await adoptSession(address, organizationId.trim(), branchId.trim(), auth);
  }

  /// WS-D: opens the workspace for a sign-in the server granted (email or PIN):
  /// that person's saved cart and waiting sales come back with them.
  Future<void> adoptSession(String address, String organizationId, String branchId, Map auth) async {
    final next = Session(
      api: address,
      token: '${auth['token']}',
      user: Map<String, dynamic>.from(auth['user'] as Map),
      branchId: '${auth['branchId']}',
      organizationId: '${auth['organizationId']}',
      expiresAt: '${auth['expiresAt']}',
    );
    connection = {'api': address, 'organizationId': organizationId, 'branchId': branchId};
    await _store.write('connection', connection);
    final boot = await request(address, next.token, '/bootstrap') as Map;
    final previousResults = await Future.wait([
      _store.read(next.scope),
      _store.read('${next.scope}:cart'),
    ]);
    final previous = previousResults[0];
    final previousCart = previousResults[1];
    _app.catalogState._photoCache.clear();
    _app.catalogState._resolvedPhotos.clear();
    _listSource.clear();
    _listCache.clear();
    _settingsSource = null;
    session = next;
    snapshot = Map<String, dynamic>.from(boot);
    pending = previous is Map ? _jsonList(previous['pending']) : [];
    final restoredCart = previousCart is Map
        ? previousCart
        : (previous is Map && previous['cart'] is Map ? previous['cart'] as Map : null);
    _app.cartState._restore(restoredCart != null
        ? Map<String, dynamic>.from(restoredCart)
        : emptyCart());
    lastSync = DateTime.now().toIso8601String();
    online = true;
    sessionProblem = null;
    await Future.wait([
      _store.write('session', next.toJson()),
      _saveWorkspace(),
      _saveCart(),
    ]);
    _startTimer();
    _changed();
  }

  Future<void> logout() async {
    final saved = Future.wait([_saveWorkspace(), _saveCart()]);
    _timer?.cancel();
    _app.catalogState._photoCache.clear();
    _app.catalogState._resolvedPhotos.clear();
    _listSource.clear();
    _listCache.clear();
    _settingsSource = null;
    _syncTask = null;
    syncingNotifier.value = false;
    online = false;
    lastSync = null;
    session = null;
    snapshot = {};
    pending = [];
    _app.cartState._reset();
    final signedOut = _store.write('session', null);
    _changed();
    await Future.wait([saved, signedOut]);
  }

  // ---------- server ----------
  Future<dynamic> api(String path, {Object? body, String? method}) {
    final s = session;
    if (s == null) throw ApiError('Sign in to continue.', 401);
    return request(s.api, s.token, path, body: body, method: method);
  }

  Future<void> sync({bool loud = false, bool afterMutation = false}) async {
    final s = session;
    if (s == null) return;
    if (!_validSession(s)) {
      sessionProblem = 'Your session expired. Sign in again to open your saved register.';
      await _app.logout();
      return;
    }
    final active = _syncTask;
    if (active != null) {
      await active;
      if (afterMutation && identical(s, session)) await _app.sync(loud: loud);
      return;
    }
    final task = _refresh(s, loud);
    _syncTask = task;
    syncingNotifier.value = true;
    try {
      await task;
    } finally {
      if (identical(_syncTask, task)) {
        _syncTask = null;
        syncingNotifier.value = false;
      }
    }
  }

  Future<void> _refresh(Session s, bool loud) async {
    var changedPending = false;
    try {
      for (final item in List<Json>.from(pending)) {
        if (!identical(session, s)) return;
        if (item['transaction']['transactionId'] == _app.cartState._posting ||
            item['status'] == 'awaiting-payment' || item['error'] != null) {
          continue;
        }
        try {
          final invoice = await request(s.api, s.token, '/invoices', body: item['transaction']);
          if (!identical(session, s)) return;
          item['postedInvoice'] = invoice;
          pending.remove(item);
          changedPending = true;
        } on ApiError catch (error) {
          if (!error.rejected) rethrow;
          if (!identical(session, s)) return;
          item['error'] = error.message;
          changedPending = true;
        }
      }
      final boot = await request(s.api, s.token, '/bootstrap') as Map;
      if (!identical(session, s)) return;
      final wasOnline = online;
      final wasProblem = sessionProblem;
      final bootChanged = !_sameBoot(snapshot, boot);
      if (bootChanged) {
        snapshot = Map<String, dynamic>.from(boot);
        if (boot['user'] is Map) s.user = {...s.user, ...Map<String, dynamic>.from(boot['user'] as Map)};
      }
      lastSync = DateTime.now().toIso8601String();
      online = true;
      sessionProblem = null;
      if (bootChanged || changedPending) {
        try {
          await _saveWorkspace();
        } catch (_) {
          _app.toast('Register refreshed, but local storage is full or unavailable. Check free space on this counter.');
          _changed();
          return;
        }
      }
      if (bootChanged || changedPending) {
        _changed();
      } else if (!wasOnline || wasProblem != null) {
        notifyListeners();
      }
      if (loud) _app.toast('Up to date.');
    } on ApiError catch (error) {
      if (!identical(session, s)) return;
      final wasOnline = online;
      online = false;
      if (error.status == 401) {
        sessionProblem = 'Your session has ended. Sign in again to open your saved register.';
        await _app.logout();
      } else if (wasOnline || changedPending) {
        if (changedPending) {
          _changed();
        } else {
          notifyListeners();
        }
      }
    } on OfflineError {
      if (!identical(session, s)) return;
      final wasOnline = online;
      online = false;
      if (wasOnline || changedPending) {
        if (changedPending) {
          _changed();
        } else {
          notifyListeners();
        }
      }
    }
  }

  /// Sends a change to the server with a stable transaction ID and retries once
  /// on a network failure, then refreshes the workspace.
  Future<dynamic> mutate(String path, Json body, [String? message]) async {
    final payload = {...body, 'transactionId': body['transactionId'] ?? uuid()};
    final s = session;
    dynamic result;
    try {
      result = await _app.api(path, body: payload);
    } on OfflineError {
      if (!identical(session, s)) rethrow;
      result = await _app.api(path, body: payload);
    }
    if (!identical(session, s)) return result;
    await _app.sync(afterMutation: true);
    if (message != null) _app.toast(message);
    return result;
  }

  // ---------- offline queue ----------
  Future<void> confirmPayment(String transactionId, Json references) async {
    final item = pending.where((e) => e['transaction']['transactionId'] == transactionId).firstOrNull;
    if (item == null || item['status'] != 'awaiting-payment') throw BillingError('Reopen Sync & audit to check this sale.');
    final tenders = item['transaction']['tenders'] as List;
    final confirmed = [
      for (final t in tenders)
        if (t['type'] != 'Cash' && t['confirmed'] != true)
          {...Map<String, dynamic>.from(t as Map), 'confirmed': true, 'reference': references[t['type']]}
        else Map<String, dynamic>.from(t as Map),
    ];
    if (confirmed.any((t) => ['UPI', 'Card'].contains(t['type']) && '${t['reference'] ?? ''}'.trim().isEmpty)) {
      throw BillingError('Enter a provider reference for every card and UPI payment.');
    }
    item['transaction']['tenders'] = confirmed;
    item['status'] = 'pending';
    try {
      await _saveWorkspace();
    } catch (_) {
      item['transaction']['tenders'] = tenders;
      item['status'] = 'awaiting-payment';
      rethrow;
    }
    await _app.sync(afterMutation: true);
  }

  Future<void> retryPendingPayment(Json item) async {
    if (!pending.contains(item) || item['error'] == null || item['status'] == 'awaiting-payment') return;
    final priorError = item.remove('error');
    try { await _saveWorkspace(); } catch (_) { item['error'] = priorError; rethrow; }
    await _app.sync(afterMutation: true);
  }

  Future<void> discardPending(String transactionId) async {
    pending.removeWhere((e) => e['transaction']['transactionId'] == transactionId);
    await _saveWorkspace();
    _changed();
  }

  @override
  void dispose() {
    _timer?.cancel();
    syncingNotifier.dispose();
    messages.close();
    super.dispose();
  }
}

bool _sameBoot(Map a, Map b) {
  if (identical(a, b)) return true;
  final aCount = a.containsKey('lastSync') ? a.length - 1 : a.length;
  final bCount = b.containsKey('lastSync') ? b.length - 1 : b.length;
  if (aCount != bCount) return false;
  for (final entry in a.entries) {
    if (entry.key == 'lastSync') continue;
    if (!b.containsKey(entry.key) || !_deepEquals(entry.value, b[entry.key])) return false;
  }
  return true;
}

bool _deepEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key) || !_deepEquals(entry.value, b[entry.key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_deepEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

List<Json> _jsonList(Object? value) => (value as List? ?? const [])
    .map((e) => e is Json ? e : Map<String, dynamic>.from(e as Map))
    .toList();
