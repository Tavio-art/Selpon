import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/primary_button.dart';
import '../../l10n/app_localizations.dart';
import 'auth_widgets.dart' show AuthCard, authInputDecoration;

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _middleInitialController = TextEditingController();
  final _storeNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _errors = <String, String>{};

  bool _isLoading = false;
  bool _obscure = true;

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _middleInitialController.dispose();
    _storeNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  bool _validate() {
    final firstName = _firstNameController.text.trim();
    final lastName = _lastNameController.text.trim();
    final storeName = _storeNameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final errors = <String, String>{};

    if (firstName.isEmpty) errors['firstName'] = 'Enter your first name.';
    if (lastName.isEmpty) errors['lastName'] = 'Enter your last name.';
    if (storeName.isEmpty) {
      errors['storeName'] = 'Enter your store or owner name.';
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      errors['email'] = 'Enter a valid email address.';
    }
    if (password.length < 8) {
      errors['password'] = 'Password must be at least 8 characters.';
    }

    setState(() {
      _errors
        ..clear()
        ..addAll(errors);
    });
    return errors.isEmpty;
  }

  void _clearError(String key) {
    if (_errors.containsKey(key)) setState(() => _errors.remove(key));
  }

  Future<void> _signUp() async {
    if (!_validate()) return;

    final l10n = context.l10n;
    final firstName = _firstNameController.text.trim();
    final lastName = _lastNameController.text.trim();
    final storeName = _storeNameController.text.trim();
    final email = _emailController.text.trim().toLowerCase();
    final password = _passwordController.text;

    setState(() => _isLoading = true);
    try {
      final credential = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(email: email, password: password);
      final uid = credential.user?.uid;
      if (uid == null || uid.isEmpty) {
        throw StateError('Firebase did not return a user ID.');
      }

      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'uid': uid,
        'firstName': firstName,
        'lastName': lastName,
        'storeName': storeName,
        'email': email,
        'createdAt': FieldValue.serverTimestamp(),
      });

      await FirebaseAuth.instance.signOut();
      if (!mounted) return;

      AppSnackbar.showSuccess(context, l10n.text('signupSuccess'));
      Navigator.of(context).pop();
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      AppSnackbar.showError(context, error.message ?? l10n.text('signupError'));
    } catch (error) {
      if (!mounted) return;
      AppSnackbar.showError(
        context,
        l10n.text('signupFailed', values: {'error': '$error'}),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _label(String text, {required bool required}) {
    final theme = Theme.of(context);
    final sari = context.sari;
    final labelColor = theme.brightness == Brightness.light
        ? AppColors.lightLabel
        : sari.mutedText;
    return Text.rich(
      TextSpan(
        style: GoogleFonts.outfit(
          color: labelColor,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.65,
        ),
        children: [
          TextSpan(text: text.toUpperCase()),
          if (required)
            TextSpan(
              text: ' *',
              style: TextStyle(color: sari.danger),
            ),
        ],
      ),
    );
  }

  Widget _field({
    required String keyName,
    required String label,
    required String hint,
    required TextEditingController controller,
    IconData? icon,
    bool required = true,
    bool obscure = false,
    bool middleInitial = false,
    TextInputType keyboardType = TextInputType.text,
    TextInputAction? textInputAction,
    Widget? suffix,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sari = context.sari;
    final error = _errors[keyName];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(label, required: required),
        const SizedBox(height: 7),
        SizedBox(
          height: 54,
          child: TextField(
            controller: controller,
            keyboardType: keyboardType,
            textInputAction: textInputAction,
            obscureText: obscure && _obscure,
            autocorrect: !obscure,
            enableSuggestions: !obscure,
            maxLength: middleInitial ? 1 : null,
            onChanged: (_) => _clearError(keyName),
            onSubmitted: keyName == 'password' ? (_) => _signUp() : null,
            style: GoogleFonts.outfit(
              color: scheme.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
            decoration:
                authInputDecoration(
                  context,
                  hint: hint,
                  prefix: icon == null
                      ? null
                      : Icon(icon, color: sari.faintText, size: 19),
                  suffix: suffix,
                  borderRadius: 16,
                  borderWidth: 1,
                  fillColor: sari.fieldFill,
                  borderColor: error == null
                      ? (theme.brightness == Brightness.light
                            ? AppColors.lightInputBorder
                            : sari.cardBorder)
                      : sari.danger,
                  focusedColor: scheme.primary,
                  errorColor: sari.danger,
                ).copyWith(
                  counterText: middleInitial ? '' : null,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: error == null ? sari.cardBorder : sari.danger,
                    ),
                  ),
                ),
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 4),
          Text(
            error,
            style: GoogleFonts.outfit(color: sari.danger, fontSize: 11),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sari = context.sari;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final minHeight = constraints.maxHeight > 40
                ? constraints.maxHeight - 40
                : constraints.maxHeight;
            return SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: minHeight),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: AuthCard(
                      centered: true,
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Create Account',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.outfit(
                              color: scheme.onSurface,
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Sign up to start managing your store. Fields marked with * are required.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.outfit(
                              color: sari.mutedText,
                              fontSize: 14,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 24),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 5,
                                child: _field(
                                  keyName: 'firstName',
                                  label: 'First Name',
                                  hint: 'Juan',
                                  controller: _firstNameController,
                                  icon: Icons.person_outline_rounded,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 5,
                                child: _field(
                                  keyName: 'lastName',
                                  label: 'Last Name',
                                  hint: 'Dela Cruz',
                                  controller: _lastNameController,
                                  icon: Icons.person_outline_rounded,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 2,
                                child: _field(
                                  keyName: 'middleInitial',
                                  label: 'M.I.',
                                  hint: 'A',
                                  controller: _middleInitialController,
                                  required: false,
                                  middleInitial: true,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          _field(
                            keyName: 'storeName',
                            label: 'Store / Owner Name',
                            hint: "Juan's Sari-Sari Store",
                            controller: _storeNameController,
                            icon: Icons.storefront_outlined,
                          ),
                          const SizedBox(height: 16),
                          _field(
                            keyName: 'email',
                            label: 'Email Address',
                            hint: 'owner@example.com',
                            controller: _emailController,
                            icon: Icons.mail_outline_rounded,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                          ),
                          const SizedBox(height: 16),
                          _field(
                            keyName: 'password',
                            label: 'Password',
                            hint: 'Create a password',
                            controller: _passwordController,
                            icon: Icons.lock_outline_rounded,
                            obscure: true,
                            textInputAction: TextInputAction.done,
                            suffix: IconButton(
                              onPressed: () =>
                                  setState(() => _obscure = !_obscure),
                              icon: Icon(
                                _obscure
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                color: sari.faintText,
                              ),
                            ),
                          ),
                          const SizedBox(height: 22),
                          PrimaryButton(
                            label: 'Sign Up',
                            icon: Icons.person_add_alt_1_rounded,
                            height: 54,
                            isLoading: _isLoading,
                            onPressed: _isLoading ? null : _signUp,
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Already have an account? ',
                                style: GoogleFonts.outfit(
                                  color: sari.mutedText,
                                  fontSize: 13,
                                ),
                              ),
                              TextButton(
                                onPressed: _isLoading
                                    ? null
                                    : () => Navigator.of(context).pop(),
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  minimumSize: const Size(0, 36),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: Text(
                                  'Log in',
                                  style: GoogleFonts.outfit(
                                    color: scheme.primary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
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
