import 'package:flutter/material.dart';

import '../../core/billing.dart';
import '../widgets.dart';

class OpeningStockQuickEntry extends StatefulWidget {
  const OpeningStockQuickEntry({
    super.key,
    required this.gst,
    required this.busy,
    required this.onSave,
  });

  final bool gst;
  final bool busy;
  final Future<void> Function(Json body, String transactionId) onSave;

  @override
  State<OpeningStockQuickEntry> createState() => _OpeningStockQuickEntryState();
}

class _OpeningStockQuickEntryState extends State<OpeningStockQuickEntry> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _price = TextEditingController();
  final _quantity = TextEditingController(text: '1');
  final _hsn = TextEditingController();
  final _tax = TextEditingController();
  final _nameFocus = FocusNode();
  String? _problem;
  bool _saving = false;
  (String, int, int, String, int?)? _lastInput;
  String? _transactionId;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _quantity.dispose();
    _hsn.dispose();
    _tax.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || widget.busy || !_form.currentState!.validate()) return;
    final name = _name.text.trim();
    final price = parsePaymentAmount(_price.text)!;
    final quantity = int.parse(_quantity.text.trim());
    final hsn = widget.gst ? _hsn.text.trim() : '';
    final tax = widget.gst ? parsePaymentAmount(_tax.text) : null;
    final input = (name, price, quantity, hsn, tax);
    if (_lastInput != input) {
      _lastInput = input;
      _transactionId = uuid();
    }
    setState(() {
      _problem = null;
      _saving = true;
    });
    try {
      await widget.onSave({
        'name': name,
        'retailPrice': price,
        'quantity': quantity,
        if (widget.gst) ...{'hsnSac': hsn, 'taxRate': tax},
      }, _transactionId!);
      if (!mounted) return;
      _form.currentState!.reset();
      _name.clear();
      _price.clear();
      _quantity.text = '1';
      _hsn.clear();
      _tax.clear();
      _lastInput = null;
      _nameFocus.requestFocus();
    } catch (error) {
      if (mounted) setState(() => _problem = errorText(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Add a product', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          TextFormField(
            controller: _name,
            focusNode: _nameFocus,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.next,
            readOnly: _saving,
            decoration: const InputDecoration(labelText: 'Product name'),
            validator: (value) {
              final name = value?.trim() ?? '';
              return name.isEmpty || name.length > 200
                  ? 'Enter a product name up to 200 characters.'
                  : null;
            },
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  controller: _price,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: TextInputAction.next,
                  readOnly: _saving,
                  decoration: const InputDecoration(labelText: 'Selling price'),
                  validator: (value) =>
                      (parsePaymentAmount(value ?? '') ?? 0) > 0
                      ? null
                      : 'Enter a positive price.',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  controller: _quantity,
                  selectAllOnFocus: true,
                  keyboardType: TextInputType.number,
                  textInputAction: widget.gst
                      ? TextInputAction.next
                      : TextInputAction.done,
                  onFieldSubmitted: widget.gst ? null : (_) => _submit(),
                  readOnly: _saving,
                  decoration: const InputDecoration(labelText: 'Quantity'),
                  validator: (value) {
                    final quantity = int.tryParse(value?.trim() ?? '') ?? 0;
                    return quantity >= 1 && quantity <= 99999
                        ? null
                        : 'Enter 1–99,999 units.';
                  },
                ),
              ),
            ],
          ),
          if (widget.gst) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _hsn,
                    textInputAction: TextInputAction.next,
                    readOnly: _saving,
                    decoration: const InputDecoration(labelText: 'HSN / SAC'),
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? 'Enter HSN / SAC.'
                        : null,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: _tax,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _submit(),
                    readOnly: _saving,
                    decoration: const InputDecoration(
                      labelText: 'GST rate (%)',
                    ),
                    validator: (value) {
                      final rate = parsePaymentAmount(value ?? '');
                      return rate != null && rate <= 10000
                          ? null
                          : 'Enter a rate from 0 to 100.';
                    },
                  ),
                ),
              ],
            ),
          ],
          if (_problem case final problem?) ...[
            const SizedBox(height: 8),
            Text(
              problem,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _saving || widget.busy ? null : _submit,
            icon: const Icon(Icons.print_outlined),
            label: Text(_saving ? 'Saving…' : 'Save & Print'),
          ),
        ],
      ),
    ),
  );
}
