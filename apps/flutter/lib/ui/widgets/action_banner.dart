import 'package:flutter/material.dart';

/// A card with an icon, a title, one line of help and one button: the
/// button sits at the right on wide screens and under the text on narrow
/// ones, so the help text is never squeezed into a thin column on a phone.
class ActionBanner extends StatelessWidget {
  const ActionBanner({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.action,
    this.color,
    this.foreground,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? action;

  /// Card colour; the theme's card colour when null.
  final Color? color;

  /// Icon and text colour on [color].
  final Color? foreground;

  /// Below this width the button moves under the text.
  static const narrowWidth = 520.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600, color: foreground)),
      const SizedBox(height: 2),
      Text(subtitle, style: theme.textTheme.bodySmall?.copyWith(color: foreground)),
    ]);
    return Card(
      color: color,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: LayoutBuilder(builder: (context, c) {
          final narrow = c.maxWidth < narrowWidth;
          final leading = Padding(
            padding: const EdgeInsets.only(right: 14, top: 2),
            child: Icon(icon, color: foreground ?? theme.colorScheme.onSurfaceVariant),
          );
          if (narrow) {
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [leading, Expanded(child: text)]),
              if (action != null) ...[
                const SizedBox(height: 10),
                Padding(padding: const EdgeInsets.only(left: 38), child: action!),
              ],
            ]);
          }
          return Row(children: [
            leading,
            Expanded(child: text),
            if (action != null) ...[const SizedBox(width: 16), action!],
          ]);
        }),
      ),
    );
  }
}
