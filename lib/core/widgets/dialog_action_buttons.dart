import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';

/// Shared equal-size Cancel / Save (or confirm) button pair for dialogs.
class DialogActionButtons extends StatelessWidget {
  const DialogActionButtons({
    super.key,
    required this.onCancel,
    required this.onConfirm,
    this.cancelLabel = 'Cancel',
    this.confirmLabel = 'Save',
    this.isDestructive = false,
    this.busy = false,
  });

  final VoidCallback onCancel;
  final VoidCallback onConfirm;
  final String cancelLabel;
  final String confirmLabel;
  final bool isDestructive;
  final bool busy;

  static const double height = 44;
  static const BorderRadius _radius = BorderRadius.all(Radius.circular(24));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sari = context.sari;
    final labelStyle = GoogleFonts.outfit(
      fontSize: 14,
      fontWeight: FontWeight.w700,
    );

    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: busy ? null : onCancel,
            style: OutlinedButton.styleFrom(
              foregroundColor: scheme.onSurface,
              side: BorderSide(color: sari.cardBorder),
              minimumSize: const Size.fromHeight(height),
              maximumSize: const Size.fromHeight(height),
              shape: const RoundedRectangleBorder(borderRadius: _radius),
              textStyle: labelStyle,
            ),
            child: Text(cancelLabel, style: labelStyle),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ElevatedButton(
            onPressed: busy ? null : onConfirm,
            style: ElevatedButton.styleFrom(
              backgroundColor: isDestructive ? sari.danger : scheme.primary,
              foregroundColor: isDestructive ? scheme.onError : scheme.onPrimary,
              elevation: 0,
              minimumSize: const Size.fromHeight(height),
              maximumSize: const Size.fromHeight(height),
              shape: const RoundedRectangleBorder(borderRadius: _radius),
              textStyle: labelStyle,
            ),
            child: busy
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: scheme.onPrimary,
                    ),
                  )
                : Text(confirmLabel, style: labelStyle),
          ),
        ),
      ],
    );
  }
}
