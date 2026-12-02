export '../../core/widgets/app_text_field.dart';
export '../../core/widgets/auth_wave_background.dart';
export '../../core/widgets/outlined_pill_button.dart';
export '../../core/widgets/primary_button.dart';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/primary_button.dart';
import '../../core/widgets/outlined_pill_button.dart';

TextStyle authHeadingStyle(
  BuildContext context, {
  double size = 30,
  Color? color,
  FontWeight weight = FontWeight.w700,
  double? height = 1.15,
  double? letterSpacing = -0.6,
}) {
  return GoogleFonts.outfit(
    color: color ?? Theme.of(context).colorScheme.onSurface,
    fontSize: size,
    fontWeight: weight,
    height: height,
    letterSpacing: letterSpacing,
  );
}

TextStyle authBodyStyle(
  BuildContext context, {
  double size = 15,
  Color? color,
  FontWeight weight = FontWeight.w400,
  double? height = 1.4,
}) {
  return GoogleFonts.outfit(
    color: color ?? context.sari.mutedText,
    fontSize: size,
    fontWeight: weight,
    height: height,
  );
}

TextStyle authLabelStyle(
  BuildContext context, {
  Color? color,
  double size = 13,
  FontWeight weight = FontWeight.w600,
}) {
  final theme = Theme.of(context);
  return GoogleFonts.outfit(
    color:
        color ??
        (theme.brightness == Brightness.light
            ? AppColors.lightLabel
            : context.sari.mutedText),
    fontSize: size,
    fontWeight: weight,
  );
}

InputDecoration authInputDecoration(
  BuildContext context, {
  required String hint,
  Widget? prefix,
  Widget? suffix,
  String? errorText,
  double borderRadius = 16,
  double borderWidth = 1,
  Color? fillColor,
  Color? hintColor,
  Color? borderColor,
  Color? focusedColor,
  Color? errorColor,
}) {
  final sari = context.sari;
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  final normalBorderColor =
      borderColor ??
      (theme.brightness == Brightness.light
          ? AppColors.lightInputBorder
          : sari.cardBorder);
  final invalidBorderColor = errorColor ?? sari.danger;

  OutlineInputBorder outline(Color color, double width) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(borderRadius),
    borderSide: BorderSide(color: color, width: width),
  );

  return InputDecoration(
    hintText: hint,
    hintStyle: GoogleFonts.outfit(
      color: hintColor ?? sari.faintText,
      fontSize: 14,
      fontWeight: FontWeight.w500,
    ),
    filled: true,
    fillColor: fillColor ?? sari.fieldFill,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    prefixIcon: prefix,
    suffixIcon: suffix,
    errorText: errorText,
    errorStyle: GoogleFonts.outfit(color: invalidBorderColor, fontSize: 12),
    border: outline(normalBorderColor, borderWidth),
    enabledBorder: outline(normalBorderColor, borderWidth),
    focusedBorder: outline(focusedColor ?? scheme.primary, borderWidth),
    errorBorder: outline(invalidBorderColor, borderWidth),
    focusedErrorBorder: outline(invalidBorderColor, borderWidth),
  );
}

class AuthCard extends StatelessWidget {
  const AuthCard({
    super.key,
    required this.child,
    this.centered = false,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final bool centered;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final sari = context.sari;
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: centered ? padding : null,
      decoration: centered
          ? BoxDecoration(
              color: sari.cardSurface,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: sari.cardBorder),
              boxShadow: [
                BoxShadow(
                  color: sari.shadow,
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            )
          : BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(32),
              ),
            ),
      child: child,
    );
  }
}

// Backward-compatible AuthTextField alias
class AuthTextField extends StatelessWidget {
  const AuthTextField({
    super.key,
    this.controller,
    required this.hintText,
    required this.prefixIcon,
    this.keyboardType = TextInputType.text,
    this.obscureText = false,
    this.enabled = true,
  });

  final TextEditingController? controller;
  final String hintText;
  final IconData prefixIcon;
  final TextInputType keyboardType;
  final bool obscureText;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return AppTextField(
      controller: controller,
      hintText: hintText,
      prefixIcon: prefixIcon,
      keyboardType: keyboardType,
      obscureText: obscureText,
      enabled: enabled,
    );
  }
}

// Backward-compatible AuthButton alias
class AuthButton extends StatelessWidget {
  const AuthButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.outlined = false,
    this.height = 54,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool outlined;
  final double height;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    if (outlined) {
      return OutlinedPillButton(
        label: label,
        onPressed: onPressed,
        height: height,
      );
    }
    return PrimaryButton(
      label: label,
      onPressed: onPressed,
      height: height,
      isLoading: isLoading,
    );
  }
}
