part of 'app_state.dart';

/// Parts, bins and stock from the server snapshot: what can be sold now,
/// code lookups (barcode, SKU, part number) and photos. Notifies when the
/// snapshot, the offline queue or the resumed parked sale changes.
class CatalogState extends ChangeNotifier {
  CatalogState._(this._app);
  final AppState _app;

  int _rev = 0;
  int _indexRev = -1;
  Object? _idxProductsRaw;
  Object? _idxBinsRaw;
  Object? _idxStockRaw;
  Object? _idxHoldsRaw;
  Object? _idxImagesRaw;
  Object? _idxPendingRaw;
  int _idxPendingLen = -1;
  Object? _idxHoldId;

  List<Json> _products = const [];
  List<Json> _saleProducts = const [];
  List<Json> _stockParts = const [];
  List<Json> _bins = const [];
  List<Json> _stock = const [];
  List<Json> _sellableBins = const [];
  Map<String, Json> _productsById = const {};
  Map<String, Json> _binsById = const {};
  Map<String, List<Json>> _photosByProduct = const {};
  Map<String, int> _availTotal = const {};
  Map<String, int> _availByBin = const {};

  void _touch() {
    _rev++;
    notifyListeners();
  }

  List<Json> _list(String key) => _app.syncState.list(key);

  void _ensureIndex() {
    final sync = _app.syncState;
    final snap = sync.snapshot;
    final productsRaw = snap['products'];
    final binsRaw = snap['locations'];
    final stockRaw = snap['stock'];
    final holdsRaw = snap['holds'];
    final imagesRaw = snap['productImages'];
    final pendingRaw = sync.pending;
    final pendingLen = pendingRaw.length;
    final activeHold = _app.cartState.cart['holdId'];
    if (_indexRev == _rev &&
        identical(_idxProductsRaw, productsRaw) &&
        identical(_idxBinsRaw, binsRaw) &&
        identical(_idxStockRaw, stockRaw) &&
        identical(_idxHoldsRaw, holdsRaw) &&
        identical(_idxImagesRaw, imagesRaw) &&
        identical(_idxPendingRaw, pendingRaw) &&
        _idxPendingLen == pendingLen &&
        _idxHoldId == activeHold) {
      return;
    }

    final products = _list('products');
    final bins = _list('locations');
    final stock = _list('stock');

    final productsById = <String, Json>{};
    final saleProducts = <Json>[];
    final stockParts = <Json>[];
    for (final p in products) {
      final id = p['id'];
      if (id != null) productsById['$id'] = p;
      final onlineOnly = isOnlineOnly(p);
      if (p['salesStopped'] != true && !onlineOnly) saleProducts.add(p);
      if (p['type'] != 'service' && !onlineOnly) stockParts.add(p);
    }

    final binsById = <String, Json>{};
    final sellableBins = <Json>[];
    for (final b in bins) {
      final id = b['id'];
      if (id != null) binsById['$id'] = b;
      if (b['kind'] == 'sellable') sellableBins.add(b);
    }

    final photosByProduct = <String, List<Json>>{};
    for (final image in _list('productImages')) {
      final pid = '${image['productId'] ?? ''}';
      if (pid.isEmpty) continue;
      photosByProduct.putIfAbsent(pid, () => <Json>[]).add(image);
    }
    for (final entry in photosByProduct.values) {
      if (entry.length > 1) {
        entry.sort((a, b) => ((a['position'] as num?) ?? 0).compareTo((b['position'] as num?) ?? 0));
      }
    }

    final availTotal = <String, int>{};
    final availByBin = <String, int>{};
    for (final item in stock) {
      final pid = '${item['productId']}';
      final bid = '${item['binId']}';
      final qty = (item['available'] ?? ((item['quantity'] ?? 0) - (item['reserved'] ?? 0))) as int;
      final key = '$pid\u0000$bid';
      availByBin[key] = (availByBin[key] ?? 0) + qty;
      if (binsById[bid]?['kind'] == 'sellable') {
        availTotal[pid] = (availTotal[pid] ?? 0) + qty;
      }
    }

    final pendingClaims = <String, Map<String, int>>{};
    for (final entry in sync.pending) {
      final transaction = entry['transaction'] as Map;
      final holdId = transaction['holdId'] as String?;
      final claims = holdId == null ? null : pendingClaims.putIfAbsent(holdId, () => {});
      for (final line in transaction['lines'] as List) {
        final pid = '${line['productId']}';
        final location = '${line['binId']}';
        final quantity = line['qty'] as int;
        final key = '$pid\u0000$location';
        availByBin[key] = (availByBin[key] ?? 0) - quantity;
        availTotal[pid] = (availTotal[pid] ?? 0) - quantity;
        if (claims != null) claims[key] = (claims[key] ?? 0) + quantity;
      }
    }

    if (activeHold != null || pendingClaims.isNotEmpty) {
      final snapshotAt = DateTime.tryParse(sync.lastSync ?? '') ?? DateTime.now();
      for (final hold in _list('holds')) {
        final holdId = hold['id'];
        final claims = pendingClaims[holdId];
        if (holdId != activeHold && claims == null) continue;
        final expiry = DateTime.tryParse('${hold['expiresAt'] ?? ''}');
        if (expiry != null && !expiry.isAfter(snapshotAt)) continue;
        for (final line in (hold['cart']['lines'] as List)) {
          final pid = '${line['productId']}';
          final location = '${line['binId']}';
          final quantity = line['qty'] as int;
          final key = '$pid\u0000$location';
          // The server still reserves unused units on a pending hold. Only
          // account for the overlap already covered by the local payment.
          final overlap = claims?.remove(key) ?? 0;
          final reserved = claims == null ? quantity : overlap.clamp(0, quantity);
          if (claims != null && overlap > quantity) claims[key] = overlap - quantity;
          availByBin[key] = (availByBin[key] ?? 0) + reserved;
          availTotal[pid] = (availTotal[pid] ?? 0) + reserved;
        }
      }
    }

    _products = products;
    _saleProducts = saleProducts;
    _stockParts = stockParts;
    _bins = bins;
    _stock = stock;
    _sellableBins = sellableBins;
    _productsById = productsById;
    _binsById = binsById;
    _photosByProduct = photosByProduct;
    _availTotal = availTotal;
    _availByBin = availByBin;

    _indexRev = _rev;
    _idxProductsRaw = productsRaw;
    _idxBinsRaw = binsRaw;
    _idxStockRaw = stockRaw;
    _idxHoldsRaw = holdsRaw;
    _idxImagesRaw = imagesRaw;
    _idxPendingRaw = pendingRaw;
    _idxPendingLen = pendingLen;
    _idxHoldId = activeHold;
  }

  List<Json> get products {
    _ensureIndex();
    return List<Json>.of(_products);
  }

  /// What the counter can sell: not stopped, and not online only (website-only
  /// parts are ordered from the supplier and never sold at the counter).
  List<Json> get saleProducts {
    _ensureIndex();
    return List<Json>.of(_saleProducts);
  }

  /// Parts that carry shop stock (adjust, move, count, transfer, labels).
  List<Json> get stockParts {
    _ensureIndex();
    return List<Json>.of(_stockParts);
  }

  List<Json> get bins {
    _ensureIndex();
    return List<Json>.of(_bins);
  }

  List<Json> get stock {
    _ensureIndex();
    return List<Json>.of(_stock);
  }

  List<Json> get sellableBins {
    _ensureIndex();
    return List<Json>.of(_sellableBins);
  }

  String binName(Json? bin) => bin == null
      ? '—'
      : [bin['area'], bin['rack'], bin['shelf'], bin['bin']].where((e) => e != null && '$e'.isNotEmpty).join(' / ');

  Json? binById(String? id) {
    if (id == null) return null;
    _ensureIndex();
    return _binsById[id];
  }

  String locationName(String? id) {
    final bin = binById(id);
    return bin == null ? (id ?? '—') : binName(bin);
  }

  Json? productById(String? id) {
    if (id == null) return null;
    _ensureIndex();
    return _productsById[id];
  }

  String productName(String? id) => productById(id)?['name'] ?? id ?? '—';

  /// Stock that can be sold now: server snapshot, less sales waiting to send,
  /// plus anything reserved by the parked sale currently on the counter.
  int available(String productId, [String? binId]) {
    _ensureIndex();
    if (binId != null) return _availByBin['$productId\u0000$binId'] ?? 0;
    return _availTotal[productId] ?? 0;
  }

  /// Barcodes first, then SKU, then manufacturer and cross references.
  List<Json> findByCode(String code, {bool forSale = false}) {
    final raw = code.trim();
    if (raw.isEmpty) return [];
    final gtin = canonicalGtin(scannedProductCode(raw));
    final catalog = products;
    List<Json> allowed(List<Json> matches) =>
        forSale ? matches.where((p) => p['salesStopped'] != true && !isOnlineOnly(p)).toList() : matches;
    final barcodeMatches = catalog.where((p) => (p['barcodes'] as List? ?? const []).any((v) {
      final stored = '$v'.trim();
      return stored == raw || (gtin != null && canonicalGtin(stored) == gtin);
    })).toList();
    if (barcodeMatches.isNotEmpty) return allowed(barcodeMatches);
    final key = normalize(code);
    if (key.isEmpty) return [];
    bool exact(Iterable values) => values.any((v) => normalize(v) == key);
    final tiers = <bool Function(Json)>[
      (p) => exact([p['sku']]),
      (p) => exact([
            p['partNumber'],
            ...(p['oemReferences'] as List? ?? const []),
            ...(p['supplierReferences'] as List? ?? const []),
            ...(p['supersedes'] as List? ?? const []),
            ...(p['interchanges'] as List? ?? const []),
          ]),
    ];
    for (final tier in tiers) {
      final found = catalog.where(tier).toList();
      if (found.isNotEmpty) return allowed(found);
    }
    return [];
  }

  String? uniqueProductIdForCode(String code) {
    final matches = findByCode(code);
    return matches.length == 1 ? matches.single['id'] as String : null;
  }

  String? binIdForCode(String code) => bins.where((bin) => normalize(bin['id']) == normalize(code)).firstOrNull?['id'] as String?;

  // ---------- photos and files ----------
  /// Photos of a part, main photo first.
  List<Json> photosOf(String productId) {
    _ensureIndex();
    final list = _photosByProduct[productId];
    return list == null ? <Json>[] : List<Json>.of(list);
  }

  final _photoCache = <String, Future<Uint8List>>{};
  final _resolvedPhotos = <String, Uint8List>{};

  Uint8List? cachedPhotoBytes(String imageId) => _resolvedPhotos[imageId];

  /// A supplier-bill photo or PDF, downloaded once per app session.
  Future<Uint8List> fileBytes(String fileId) {
    final s = _app.session;
    if (s == null) return Future.error(ApiError('Sign in to continue.', 401));
    return _photoCache.putIfAbsent('file:$fileId', () async {
      try {
        return Uint8List.fromList(await fetchBytes(s.api, s.token, '/attachments/$fileId'));
      } catch (e) {
        _photoCache.remove('file:$fileId');
        rethrow;
      }
    });
  }

  /// A photo's bytes, downloaded once per app session (photo IDs never change).
  Future<Uint8List> photoBytes(String imageId) {
    final s = _app.session;
    if (s == null) return Future.error(ApiError('Sign in to continue.', 401));
    final resolved = _resolvedPhotos[imageId];
    if (resolved != null) return SynchronousFuture(resolved);
    return _photoCache.putIfAbsent(imageId, () async {
      try {
        final bytes = Uint8List.fromList(await fetchBytes(s.api, s.token, '/product-images/$imageId'));
        _resolvedPhotos[imageId] = bytes;
        return bytes;
      } catch (e) {
        _photoCache.remove(imageId);
        _resolvedPhotos.remove(imageId);
        rethrow;
      }
    });
  }
}

/// Online only: listed only on the website (shop.cartunez.in) and ordered from
/// the supplier when a customer buys it. Never shop stock, never sold at the counter.
bool isOnlineOnly(Map? product) => product?['onlineOnly'] == true;

/// What the counter says when an online-only part is scanned or chosen.
String onlineOnlyMessage(Map product) => '${product['name']} is online only — sold on the website, not at the counter.';
