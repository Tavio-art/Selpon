import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../theme/app_theme.dart';

/// Shared page header used by Home, Inventory, Dashboard (and Profile title).
///
/// Keeps height, padding, and typography consistent. Parent screens should
/// still wrap with [SafeArea] (top) so status-bar insets stay correct.
class AppPageHeader extends StatelessWidget {
  /// Optional leading visual, such as a page icon.
  final Widget? leading;

  /// Page title.
  final String title;

  /// Optional secondary line below [title].
  final String? subtitle;

  /// Trailing actions (cart, notifications, etc.).
  final List<Widget> actions;

  /// Optional colors for headers shown on a non-default background.
  final Color? titleColor;
  final Color? subtitleColor;

  const AppPageHeader({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.titleColor,
    this.subtitleColor,
  });

  /// Circular leading icon matching Inventory / Dashboard chrome.
  static Widget iconBadge({
    required BuildContext context,
    required IconData icon,
  }) {
    final sari = context.sari;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: sari.fieldFill,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: sari.cardBorder, width: 1),
      ),
      child: Icon(icon, color: scheme.primary, size: 22),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sari = context.sari;

    final titleStyle = GoogleFonts.outfit(
      color: titleColor ?? scheme.onSurface,
      fontSize: 18,
      fontWeight: FontWeight.w800,
      height: 1.2,
    );
    final subtitleStyle = GoogleFonts.outfit(
      color: subtitleColor ?? sari.mutedText,
      fontSize: 12.5,
      fontWeight: FontWeight.w500,
      height: 1.2,
    );

    final textBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: titleStyle,
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(
            subtitle!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: subtitleStyle,
          ),
        ],
      ],
    );

    final identity = Row(
      children: [
        if (leading != null) ...[leading!, const SizedBox(width: 12)],
        Expanded(child: textBlock),
      ],
    );

    final rightPad = actions.isEmpty ? 0.0 : 4.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(0, 6, rightPad, 4),
      child: SizedBox(
        height: 56,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: identity),
            if (actions.isNotEmpty) ...[
              const SizedBox(width: 8),
              ...actions.map(
                (action) => Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: action,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
