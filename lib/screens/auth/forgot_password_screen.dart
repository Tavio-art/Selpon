import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/primary_button.dart';
import 'auth_widgets.dart'
    show
        AuthCard,
        authBodyStyle,
        authHeadingStyle,
        authInputDecoration,
        authLabelStyle;

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail = ''});

  final String initialEmail;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final TextEditingController _emailController;
  Timer? _resendTimer;
  bool _isSending = false;
  bool _isSuccess = false;
  int _resendCountdown = 0;
  String? _fieldError;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _emailController.dispose();
    super.dispose();
  }

  bool _isValidEmail(String email) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);

  String _friendlyError(FirebaseAuthException error) {
    switch (error.code) {
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'user-not-found':
        return 'We couldn\'t find an account with that email address.';
      case 'network-request-failed':
        return 'Network error. Check your connection and try again.';
      case 'too-many-requests':
        return 'Too many requests. Please wait a moment before trying again.';
      default:
        return 'We couldn\'t send the reset link. Please try again.';
    }
  }

  Future<void> _sendResetLink() async {
    final email = _emailController.text.trim().toLowerCase();
    if (!_isValidEmail(email)) {
      setState(() {
        _fieldError = 'Please enter a valid email address.';
        _errorMessage = _fieldError;
      });
      return;
    }

    setState(() {
      _isSending = true;
      _fieldError = null;
      _errorMessage = null;
    });

    try {
      // Default Firebase reset flow (no ActionCodeSettings / continueUrl).
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (!mounted) return;
      setState(() => _isSuccess = true);
      _startResendCooldown();
    } on FirebaseAuthException catch (error, stackTrace) {
      debugPrint(
        '[ForgotPasswordScreen] FirebaseAuthException '
        'code=${error.code} message=${error.message}\n$stackTrace',
      );
      if (!mounted) return;
      final message = _friendlyError(error);
      setState(() {
        _fieldError = error.code == 'invalid-email' ? message : null;
        _errorMessage = message;
      });
    } catch (error, stackTrace) {
      debugPrint(
        '[ForgotPasswordScreen] Reset email failed: $error\n$stackTrace',
      );
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Something went wrong. Please try again.';
      });
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  void _startResendCooldown() {
    _resendTimer?.cancel();
    setState(() => _resendCountdown = 30);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCountdown <= 1) {
        timer.cancel();
        setState(() => _resendCountdown = 0);
      } else {
        setState(() => _resendCountdown--);
      }
    });
  }

  void _onEmailChanged(String _) {
    setState(() {
      _fieldError = null;
      _errorMessage = null;
    });
  }

  void _backToLogin() => Navigator.of(context).maybePop();

  Widget _errorBox(BuildContext context) {
    if (_errorMessage == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final sari = context.sari;
    final isDark = theme.brightness == Brightness.dark;
    final errorColor = isDark ? sari.danger : sari.logoutForeground;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: sari.logoutBackground,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, color: errorColor, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _errorMessage!,
              style: GoogleFonts.outfit(
                color: errorColor,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _backButton(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Align(
      alignment: Alignment.centerLeft,
      child: IconButton(
        onPressed: _backToLogin,
        tooltip: 'Back to log in',
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
        icon: Icon(
          Icons.arrow_back_rounded,
          color: isDark
              ? theme.colorScheme.onSurface
              : theme.colorScheme.primary,
        ),
      ),
    );
  }

  Widget _iconBadge(BuildContext context, IconData icon) {
    final theme = Theme.of(context);
    final sari = context.sari;
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isDark ? sari.fieldFill : sari.success.withValues(alpha: 0.1),
      ),
      child: Icon(icon, color: theme.colorScheme.primary, size: 27),
    );
  }

  Widget _actionButton(
    BuildContext context, {
    required String label,
    required VoidCallback? onPressed,
    required bool isLoading,
    IconData? icon,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final buttonColor = scheme.primary;
    final buttonForeground = scheme.onPrimary;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        boxShadow: [
          BoxShadow(
            color: buttonColor.withValues(alpha: 0.18),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Theme(
        data: theme.copyWith(
          colorScheme: scheme.copyWith(
            primary: buttonColor,
            onPrimary: buttonForeground,
          ),
        ),
        child: PrimaryButton(
          label: label,
          icon: icon,
          height: 54,
          borderRadius: 32,
          isLoading: isLoading,
          fitLabel: true,
          onPressed: onPressed,
        ),
      ),
    );
  }

  Widget _buildForm(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sari = context.sari;
    final isDark = theme.brightness == Brightness.dark;
    final enabled = _emailController.text.trim().isNotEmpty && !_isSending;

    return Column(
      key: const ValueKey('forgot-password-form'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _backButton(context),
        const SizedBox(height: 8),
        Center(child: _iconBadge(context, Icons.lock_reset_rounded)),
        const SizedBox(height: 18),
        Text(
          'Forgot Password?',
          textAlign: TextAlign.center,
          style: authHeadingStyle(
            context,
            size: 30,
            color: isDark ? scheme.onSurface : scheme.primary,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Enter the email linked to your account and we\'ll send you a link to reset your password.',
          textAlign: TextAlign.center,
          style: authBodyStyle(
            context,
            size: 14,
            color: isDark ? sari.mutedText : AppColors.lightMuted,
          ),
        ),
        const SizedBox(height: 24),
        RichText(
          text: TextSpan(
            style: authLabelStyle(
              context,
              color: isDark ? sari.mutedText : AppColors.lightLabel,
              size: 12,
              weight: FontWeight.w700,
            ),
            children: [
              const TextSpan(text: 'EMAIL ADDRESS'),
              TextSpan(
                text: ' *',
                style: TextStyle(
                  color: sari.danger,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: _fieldError == null ? 54 : 78,
          child: TextField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autocorrect: false,
            onChanged: _onEmailChanged,
            onSubmitted: (_) => _sendResetLink(),
            style: GoogleFonts.outfit(
              color: scheme.onSurface,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
            decoration: authInputDecoration(
              context,
              hint: 'owner@example.com',
              prefix: Padding(
                padding: const EdgeInsets.only(left: 14, right: 8),
                child: Icon(
                  Icons.mail_outline_rounded,
                  color: isDark ? sari.mutedText : AppColors.lightFaint,
                  size: 20,
                ),
              ),
              errorText: _fieldError,
              borderRadius: 16,
              borderWidth: 1,
              fillColor: sari.authFieldFill,
              hintColor: sari.faintText,
              borderColor: isDark
                  ? sari.cardBorder
                  : AppColors.lightInputBorder,
              focusedColor: scheme.primary,
              errorColor: sari.danger,
            ),
          ),
        ),
        _errorBox(context),
        const SizedBox(height: 20),
        _actionButton(
          context,
          label: 'Send Reset Link',
          icon: Icons.send_rounded,
          isLoading: _isSending,
          onPressed: enabled ? _sendResetLink : null,
        ),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Remember your password? ',
              style: authBodyStyle(
                context,
                size: 13,
                color: isDark ? sari.mutedText : AppColors.lightMuted,
              ),
            ),
            TextButton(
              onPressed: _backToLogin,
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 36),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                foregroundColor: isDark ? scheme.onSurface : scheme.primary,
              ),
              child: Text(
                'Log in',
                style: GoogleFonts.outfit(
                  color: isDark ? scheme.onSurface : scheme.primary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSuccess(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sari = context.sari;
    final isDark = theme.brightness == Brightness.dark;
    final successColor = sari.success;

    return Column(
      key: const ValueKey('forgot-password-success'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _backButton(context),
        const SizedBox(height: 34),
        Icon(Icons.check_circle_rounded, color: successColor, size: 76),
        const SizedBox(height: 20),
        Text(
          'Check your email',
          textAlign: TextAlign.center,
          style: authHeadingStyle(
            context,
            size: 28,
            color: isDark ? scheme.onSurface : scheme.primary,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'If an account exists for this email, a reset link has been sent. Check your spam folder too.',
          textAlign: TextAlign.center,
          style: authBodyStyle(context, size: 14, color: sari.mutedText),
        ),
        _errorBox(context),
        const SizedBox(height: 24),
        _actionButton(
          context,
          label: 'Back to Log in',
          icon: Icons.arrow_back_rounded,
          isLoading: false,
          onPressed: _backToLogin,
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _resendCountdown == 0 && !_isSending
              ? _sendResetLink
              : null,
          child: Text(
            _resendCountdown > 0
                ? 'Didn\'t get it? Resend in ${_resendCountdown}s'
                : 'Didn\'t get it? Resend',
            style: GoogleFonts.outfit(
              color: scheme.primary,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final minHeight = constraints.maxHeight > 40
                ? constraints.maxHeight - 40
                : 0.0;
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: minHeight),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: AuthCard(
                      centered: true,
                      padding: const EdgeInsets.all(28),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: _isSuccess
                            ? _buildSuccess(context)
                            : _buildForm(context),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
