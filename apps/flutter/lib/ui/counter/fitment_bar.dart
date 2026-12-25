import 'package:flutter/material.dart';

import '../../main.dart';
import '../shell.dart';
import '../theme.dart';
import '../shift/shift_dialogs.dart' show showOpenShiftDialog;
import 'counter_actions.dart';
import 'vehicle_chip.dart';

/// Counter header: title, vehicle (fitment) chip, shift hint and category chips.
/// The part search itself lives in the shell's top bar ([ShellController.search]).
class FitmentBar extends StatelessWidget {
  const FitmentBar({
    super.key,
    required this.categories,
    required this.current,
    required this.onCategory,
    this.hiddenByFitment = 0,
    this.showAllFitment = false,
    this.onToggleFitment,
  });
  final List<String> categories;
  final String current;
  final ValueChanged<String> onCategory;
  final int hiddenByFitment;
  final bool showAllFitment;
  final VoidCallback? onToggleFitment;

  @override
  Widget build(BuildContext context) {
    final app = context.appRead;
    final shell = ShellScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // QA #6: the shift opens right here (no trip to Shifts); focus goes back to item search.
      ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final incompleteBusiness = ('${app.business['legalName'] ?? ''}'.trim().isEmpty || '${app.business['address'] ?? ''}'.trim().isEmpty);
          final closed = app.openShift == null;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (closed && app.canSell)
              _Banner(
                icon: Icons.lock_clock_outlined,
                color: Brand.warning,
                tint: Brand.warningTint,
                text: 'Open a shift to start selling.',
                action: TextButton.icon(
                  key: const ValueKey('counter-open-shift'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    backgroundColor: Brand.warning,
                    foregroundColor: Colors.white,
                    textStyle: const TextStyle(fontFamily: appFont, fontWeight: FontWeight.w700),
                  ),
                  onPressed: app.online ? () => openShiftFromCounter(context, shell) : null,
                  icon: const Icon(Icons.lock_open, size: 18),
                  label: const Text('Open shift'),
                ),
              ),
            if (incompleteBusiness && app.isOwner)
              _Banner(
                icon: Icons.storefront_outlined,
                color: scheme.primary,
                tint: scheme.primaryContainer,
                text: 'Bills need your business name and address.',
                action: TextButton(
                  onPressed: () => shell.open('settings'),
                  child: const Text('Add details'),
                ),
              ),
            Row(children: [
              Expanded(
                child: Text(closed ? (app.canSell ? 'Shift closed' : 'Viewing parts') : 'Scan or pick parts, then take payment.',
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
              ),
              if (app.feature('fitment')) VehicleChip(onTap: () => chooseVehicle(context)),
            ]),
          ]);
        },
      ),
      const SizedBox(height: 10),
      SizedBox(
        height: 40,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          if ((hiddenByFitment > 0 || showAllFitment) && onToggleFitment != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                label: Text(showAllFitment ? 'Fits vehicle only' : 'Show all ($hiddenByFitment hidden)'),
                selected: showAllFitment,
                onSelected: (_) => onToggleFitment!(),
              ),
            ),
          for (final c in categories)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(c),
                selected: c == current,
                showCheckmark: false,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                onSelected: (_) => onCategory(c),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 12),
    ]);
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.color, required this.tint, required this.text, required this.action});
  final IconData icon;
  final Color color;
  final Color tint;
  final String text;
  final Widget action;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
        decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(12)),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 6,
          children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 10),
              // Wraps onto a second line on narrow phones instead of running off the edge.
              Flexible(child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700))),
            ]),
            action,
          ],
        ),
      );
}

/// Opens the shift inline from the Counter, then puts the cursor back in item search.
Future<bool> openShiftFromCounter(BuildContext context, ShellController shell) async {
  final opened = await showOpenShiftDialog(context);
  if (opened) shell.searchFocus.requestFocus();
  return opened;
}
