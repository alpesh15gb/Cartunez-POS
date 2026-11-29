import 'dart:async';

import '../state/app_state.dart';
import 'api.dart';
import 'billing.dart';
import 'label_layout.dart';
import 'label_printer.dart';
import 'zpl.dart';

const openingLabelLayout = LabelLayout(
  widthMm: 50,
  heightMm: 30,
  sku: false,
  price: 'none',
);
const openingLabelDpi = 203;

String openingLabelZpl(List<Json> labels) {
  final plans = <LabelPlan>[];
  final quantities = <int>[];
  for (final label in labels) {
    final data = LabelData(
      name: label['name'] as String,
      code: label['code'] as String,
    );
    final plan = planLabel(openingLabelLayout, data, dpi: openingLabelDpi);
    if (plan.printProblem case final problem?) {
      throw FormatException('${data.name}: $problem');
    }
    plans.add(plan);
    quantities.add(label['copies'] as int);
  }
  return zplFromPlans(
    plans,
    openingLabelLayout,
    dpi: openingLabelDpi,
    quantities: quantities,
  );
}

String? openingPrinterName(AppState app) {
  final session = app.session;
  final setting = app.openingPrinter;
  if (session == null ||
      setting['api'] != session.api ||
      setting['organization'] != session.organizationId ||
      setting['branch'] != session.branchId)
    return null;
  return setting['name'] as String?;
}

/// Runs from the signed-in Windows shell, including while another POS page is open.
class OpeningStockPrinter {
  OpeningStockPrinter(this.app) {
    if (canPrintToInstalledPrinter) {
      _timer = Timer.periodic(
        const Duration(seconds: 5),
        (_) => unawaited(_poll()),
      );
    }
  }

  final AppState app;
  Timer? _timer;
  bool _busy = false;
  bool _disposed = false;
  (Session, Json)? _result;

  void dispose() {
    _disposed = true;
    _timer?.cancel();
  }

  Future<void> _poll() async {
    final session = app.session;
    final name = openingPrinterName(app);
    final device = app.openingPrinter['device'];
    if (_disposed ||
        _busy ||
        session == null ||
        !app.isManager ||
        name == null ||
        device == null)
      return;
    _busy = true;
    try {
      final pending = _result;
      if (pending != null) {
        if (pending.$1.api == session.api &&
            pending.$1.organizationId == session.organizationId &&
            pending.$1.branchId == session.branchId) {
          await app.api('/opening-stock/printer/finish', body: pending.$2);
          _result = null;
        } else {
          return;
        }
      }
      final response = await app.api(
        '/opening-stock/printer/claim',
        body: {'device': device},
      ) as Json;
      final job = response['job'] as Json?;
      if (job == null) return;
      final result = <String, dynamic>{
        'device': device,
        'jobId': job['id'],
        'status': 'failed',
      };
      try {
        if (_disposed ||
            !identical(app.session, session) ||
            openingPrinterName(app) != name) {
          throw StateError('The printer station changed before submission.');
        }
        final labels = (job['labels'] as List).cast<Json>();
        final zpl = openingLabelZpl(labels);
        if (!(await installedPrinters()).contains(name)) {
          throw StateError(
            'The configured Zebra printer is unavailable in Windows.',
          );
        }
        if (_disposed ||
            !identical(app.session, session) ||
            openingPrinterName(app) != name) {
          throw StateError('The printer station changed before submission.');
        }
        // Once submission starts Windows may have accepted part or all of the job.
        result['status'] = 'check-printer';
        await printRawToInstalled(name, zpl);
        result['status'] = 'sent';
      } catch (error) {
        final message = error.toString().replaceAll(RegExp(r'\s+'), ' ');
        result['error'] = message.length > 280
            ? message.substring(0, 280)
            : message;
      }
      _result = (session, result);
      if (identical(app.session, session)) {
        await app.api('/opening-stock/printer/finish', body: result);
        _result = null;
      }
    } on ApiError catch (error) {
      if (error.status == 404 && _result != null) _result = null;
    } on OfflineError {
      // The next poll reports the previous result before claiming another job.
    } finally {
      _busy = false;
    }
  }
}
