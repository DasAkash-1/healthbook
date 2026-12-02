////
// [auth_layout.dart] Login ar Register screen er shared header shell, input field, role selector tab ar CTA button widget
//
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/app_models.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import 'app_ui.dart';

// Login, Register ar Email OTP er shared layout — consistent logo, greetings, inputs, role tabs & social icons
const Color kAuthBackground = kIndigoSoft;
const Color kAuthFieldFill = kCanvas;
const Color kAuthBrand = kIndigoAccent;

// Login ar Register screen er unified cobalt/obsidian top header + rounded white card shell
class AuthShell extends StatelessWidget {
  final Widget child; // white rounded card er bhitore jabe
  final VoidCallback? onBack; // set korle top-left circular back button dekhabe
  final Widget? trailing; // optional top-right badge (e.g. Demo Mode pill)
  final Widget? footer; // card er niche jabe

  const AuthShell({
    super.key,
    required this.child,
    this.onBack,
    this.trailing,
    this.footer,
  });

  ThemeData _cardTheme(BuildContext context) {
    final base = Theme.of(context);
    OutlineInputBorder pill([Color color = kBorder, double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: BorderSide(color: color, width: width),
        );
    return base.copyWith(
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        filled: true,
        fillColor: kAuthFieldFill,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        hintStyle: const TextStyle(color: kTextMuted, fontSize: 14),
        labelStyle: const TextStyle(color: kTextSub, fontSize: 14),
        border: pill(Colors.transparent),
        enabledBorder: pill(kBorder.withValues(alpha: 0.7)),
        focusedBorder: pill(kAuthBrand, 1.6),
        errorBorder: pill(kTextDanger),
        focusedErrorBorder: pill(kTextDanger, 1.6),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
      backgroundColor: kAuthBackground,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            // Consistent Healthbook text logo header across Login, Register & OTP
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
                  Image.asset(
                    'assets/logo.png',
                    height: 28,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Text(
                      'Healthbook',
                      style: TextStyle(
                        color: kIndigoDark,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                  if (trailing != null)
                    Align(
                      alignment: Alignment.centerRight,
                      child: trailing!,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Main crisp white card
            Container(
              padding: const EdgeInsets.fromLTRB(22, 26, 22, 24),
              decoration: BoxDecoration(
                color: kCard,
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: kBorder.withValues(alpha: 0.85)),
                boxShadow: [
                  BoxShadow(
                    color: kIndigoDark.withValues(alpha: 0.05),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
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
      ),
    );
  }
}

// Consistent left-aligned title + subtitle greeting block for Login, Register & OTP
class AuthGreeting extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool centered;

  const AuthGreeting({
    super.key,
    required this.title,
    required this.subtitle,
    this.centered = false,
  });

  @override
  Widget build(BuildContext context) {
    final align = centered ? TextAlign.center : TextAlign.left;
    return Column(
      crossAxisAlignment:
          centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Text(
          title,
          textAlign: align,
          style: AppTheme.display(
            color: kTextDark,
            fontSize: 25,
            height: 1.18,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          textAlign: align,
          style: const TextStyle(
            color: kTextSub,
            fontSize: 13.5,
            height: 1.45,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

// Backwards-compatible heading alias (if referenced elsewhere)
class AuthHeading extends StatelessWidget {
  final String text;
  const AuthHeading(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: AppTheme.display(
        color: kTextDark,
        fontSize: 25,
        height: 1.2,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class AuthLabel extends StatelessWidget {
  final String text;
  const AuthLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 7),
      child: Text(
        text,
        style: const TextStyle(
          color: kTextDark,
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

// Label above + soft pill input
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
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: kTextDark,
            ),
            decoration: InputDecoration(hintText: hint, suffixIcon: suffix),
          ),
        ],
      ),
    );
  }
}

// Sleek custom iOS rounded checkbox (no awkward Material tap-padding drift!)
class AuthCheckBox extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const AuthCheckBox({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged(!value),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: value ? kAuthBrand : kCard,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: value ? kAuthBrand : const Color(0xFFC5CDDC),
            width: 1.5,
          ),
        ),
        child: value
            ? const Icon(CupertinoIcons.checkmark_alt, size: 14, color: Colors.white)
            : null,
      ),
    );
  }
}

// Sleek iOS pill segmented tabs for Patient / Doctor (replaces mismatched Material SegmentedButton)
class AuthRoleTabs extends StatelessWidget {
  final UserRole selected;
  final ValueChanged<UserRole> onChanged;

  const AuthRoleTabs({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: kAuthFieldFill,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: kBorder),
      ),
      child: Row(
        children: [
          _tab(UserRole.patient, 'Patient', CupertinoIcons.person_fill),
          _tab(UserRole.doctor, 'Doctor', CupertinoIcons.heart_fill),
        ],
      ),
    );
  }

  Widget _tab(UserRole role, String label, IconData icon) {
    final active = selected == role;
    return Expanded(
      child: GestureDetector(
        onTap: () => onChanged(role),
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: active ? kInkBlack : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: active ? Colors.white : kTextSub,
              ),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: active ? Colors.white : kTextSub,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Main full-width CTA button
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

// "Or continue with" + real Google / Apple / Facebook PNG icons
class AuthSocialRow extends StatelessWidget {
  final String dividerLabel;
  const AuthSocialRow({super.key, this.dividerLabel = 'Or continue with'});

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
        Row(
          children: [
            const Expanded(child: Divider(color: kBorder, thickness: 1)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                dividerLabel,
                style: const TextStyle(
                  color: kTextMuted,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const Expanded(child: Divider(color: kBorder, thickness: 1)),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _SocialButton(
              label: 'Google',
              assetPath: 'assets/social/google.png',
              onTap: () => _showSocialNotice(context, 'Google'),
            ),
            const SizedBox(width: 14),
            _SocialButton(
              label: 'Apple',
              assetPath: 'assets/social/apple.png',
              onTap: () => _showSocialNotice(context, 'Apple'),
            ),
            const SizedBox(width: 14),
            _SocialButton(
              label: 'Facebook',
              assetPath: 'assets/social/facebook.png',
              onTap: () => _showSocialNotice(context, 'Facebook'),
            ),
          ],
        ),
      ],
    );
  }
}

class _SocialButton extends StatelessWidget {
  final String label;
  final String assetPath;
  final VoidCallback onTap;

  const _SocialButton({
    required this.label,
    required this.assetPath,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Continue with $label',
      child: Material(
        color: kCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: kBorder, width: 1.1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: SizedBox(
            width: 60,
            height: 54,
            child: Center(
              child: Image.asset(
                assetPath,
                width: 26,
                height: 26,
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
