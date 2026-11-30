import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../utils/app_colors.dart';
import 'app_ui.dart';

// Shared look for the Login and Register screens: soft indigo page, brand name on
// top, one white rounded card, pill-shaped inputs with labels above them.
// Everything here is local to those two screens, the app-wide theme is untouched.

const Color kAuthBackground = kIndigoSoft;
const Color kAuthFieldFill = kCanvas;
const Color kAuthBrand = kIndigoAccent;

class AuthShell extends StatelessWidget {
  final Widget child; // goes inside the white card
  final VoidCallback? onBack; // shows a round back button when set
  final Widget? headerExtra; // small widget under the brand name
  final Widget? footer; // goes under the card

  const AuthShell({
    super.key,
    required this.child,
    this.onBack,
    this.headerExtra,
    this.footer,
  });

  // Same app theme, only the input fields become light filled pills inside the card.
  ThemeData _cardTheme(BuildContext context) {
    final base = Theme.of(context);
    OutlineInputBorder pill([Color color = Colors.transparent, double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: BorderSide(color: color, width: width),
        );
    return base.copyWith(
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        filled: true,
        fillColor: kAuthFieldFill,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
        hintStyle: const TextStyle(color: kTextMuted, fontSize: 14),
        labelStyle: const TextStyle(color: kTextSub, fontSize: 14),
        border: pill(),
        enabledBorder: pill(),
        focusedBorder: pill(kAuthBrand, 1.5),
        errorBorder: pill(kTextDanger),
        focusedErrorBorder: pill(kTextDanger, 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kAuthBackground,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            SizedBox(
              height: 44,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (onBack != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IosCircleButton(
                        icon: CupertinoIcons.chevron_back,
                        size: 40,
                        onTap: onBack,
                      ),
                    ),
                  const Text(
                    'Healthbook',
                    style: TextStyle(
                      color: kAuthBrand,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),
            ),
            if (headerExtra != null) ...[
              const SizedBox(height: 8),
              Center(child: headerExtra),
            ],
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
              decoration: BoxDecoration(
                color: kCard,
                borderRadius: BorderRadius.circular(32),
              ),
              child: Theme(data: _cardTheme(context), child: child),
            ),
            if (footer != null) ...[
              const SizedBox(height: 14),
              footer!,
            ],
          ],
        ),
      ),
    );
  }
}

class AuthHeading extends StatelessWidget {
  final String text;
  const AuthHeading(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(
        color: kIndigoDark,
        fontSize: 24,
        height: 1.25,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.4,
      ),
    );
  }
}

// Small label that sits above an input.
class AuthLabel extends StatelessWidget {
  final String text;
  const AuthLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 6),
      child: Text(
        text,
        style: const TextStyle(color: kTextDark, fontSize: 13.5, fontWeight: FontWeight.w600),
      ),
    );
  }
}

// Label above + pill input. Works with or without a surrounding Form.
class AuthField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboardType;
  final bool obscure;
  final bool readOnly;
  final VoidCallback? onTap;
  final Widget? suffix;
  final double gap;
  final String? Function(String?)? validator;

  const AuthField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.keyboardType,
    this.obscure = false,
    this.readOnly = false,
    this.onTap,
    this.suffix,
    this.gap = 14,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: gap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AuthLabel(label),
          TextFormField(
            controller: controller,
            keyboardType: keyboardType,
            obscureText: obscure,
            readOnly: readOnly,
            onTap: onTap,
            validator: validator,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            decoration: InputDecoration(hintText: hint, suffixIcon: suffix),
          ),
        ],
      ),
    );
  }
}

// Main full-width button, shows a spinner while loading.
class AuthButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  const AuthButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: loading ? null : onPressed,
      style: ElevatedButton.styleFrom(backgroundColor: kAuthBrand),
      child: loading
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
            )
          : Text(label),
    );
  }
}

// "Or sign in with" + Facebook / Google / Apple.
// PLACEHOLDERS ONLY: the buttons are not connected to anything yet.
class AuthSocialRow extends StatelessWidget {
  const AuthSocialRow({super.key});

  // social OAuth connect na thaka porjonto user ke clear message dekhabe
  void _showSocialNotice(BuildContext context, String provider) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$provider sign-in is coming soon. Please use email & password.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Text('Or sign in with', style: TextStyle(color: kTextMuted, fontSize: 13)),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _SocialButton(
              label: 'Facebook',
              icon: const Icon(Icons.facebook, size: 28, color: Color(0xFF1877F2)),
              onTap: () {
                // TODO(backend): Facebook sign-in (Firebase Auth) goes here.
                _showSocialNotice(context, 'Facebook');
              },
            ),
            const SizedBox(width: 14),
            _SocialButton(
              label: 'Google',
              icon: const Text(
                'G',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Color(0xFF4285F4)),
              ),
              onTap: () {
                // TODO(backend): Google sign-in (Firebase Auth) goes here.
                _showSocialNotice(context, 'Google');
              },
            ),
            const SizedBox(width: 14),
            _SocialButton(
              label: 'Apple',
              icon: const Icon(Icons.apple, size: 28, color: kInkBlack),
              onTap: () {
                // TODO(backend): Apple sign-in (Firebase Auth) goes here.
                _showSocialNotice(context, 'Apple');
              },
            ),
          ],
        ),
      ],
    );
  }
}

class _SocialButton extends StatelessWidget {
  final String label;
  final Widget icon;
  final VoidCallback onTap;

  const _SocialButton({required this.label, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Continue with $label',
      child: Material(
        color: kAuthFieldFill,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: SizedBox(width: 58, height: 58, child: Center(child: icon)),
        ),
      ),
    );
  }
}
