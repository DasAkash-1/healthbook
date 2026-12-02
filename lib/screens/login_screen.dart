////
// [login_screen.dart] email/password login, forgot password Email OTP reset flow ar demo quick-login button
//
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../services/auth_service.dart';
import '../utils/app_colors.dart';
import '../utils/validators.dart';
import '../widgets/app_ui.dart';
import '../widgets/auth_layout.dart';
import 'doctor_home_page.dart';
import 'email_otp_screen.dart';
import 'home_page.dart';
import 'register_screen.dart';

// Remember me on thakle session er moddhe last email ta mone rakhbe
String? _rememberedEmail;

// Login screen — cohesive Healthbook logo, aligned Remember me, matching Patient/Doctor pill tabs
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  UserRole _selectedRole = UserRole.patient;
  bool _obscure = true;
  bool _loading = false;
  bool _remember = false;

  @override
  void initState() {
    super.initState();
    if (_rememberedEmail != null && _rememberedEmail!.isNotEmpty) {
      _emailCtrl.text = _rememberedEmail!;
      _remember = true;
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  void _toast(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  ////
  // email/password validate kore login kore; email unverified hole OTP screen e pathay, success hole Home/DoctorHome k root banay
  //
  Future<void> _login() async {
    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text;
    if (email.isEmpty || pass.isEmpty) {
      _toast('Enter your email and password.');
      return;
    }

    setState(() => _loading = true);
    try {
      final user = await authService.login(email: email, password: pass);
      _rememberedEmail = _remember ? email : null;
      if (!mounted) return;
      final next = user.role == UserRole.doctor ? const DoctorHomePage() : const HomePage();
      // login hole purano sob auth/intro screen clear kore HomePage k root banay
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => next),
        (_) => false,
      );
    } on EmailNotVerifiedException catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      final ok = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => EmailOtpScreen(
            email: e.email,
            recipientName: e.name,
            uid: e.uid,
            purpose: 'login_verification',
          ),
        ),
      );
      if (ok == true && mounted) _login();
      return;
    } on AuthException catch (e) {
      if (mounted) _toast(e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // Forgot password: live Firebase e reset link pathabe, demo mode e OTP verify kore new password set korbe
  // forgot password flow — email input -> EmailJS OTP verify -> notun password reset
  Future<void> _openForgotPassword() async {
    final resetEmailCtrl = TextEditingController(text: _emailCtrl.text.trim());
    final pickedEmail = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              kUseDemoMode
                  ? 'Enter your account email. We will verify it with a 6-digit OTP.'
                  : 'Enter your email and we will send a Firebase password reset link.',
              style: const TextStyle(fontSize: 13.5, color: kTextSub),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: resetEmailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email Address',
                hintText: 'Enter your registered email',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: kAuthBrand),
            onPressed: () {
              final email = resetEmailCtrl.text.trim();
              final err = Validators.email(email);
              if (err != null) {
                ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(err)));
                return;
              }
              Navigator.pop(ctx, email);
            },
            child: Text(kUseDemoMode ? 'Send OTP' : 'Send Reset Link'),
          ),
        ],
      ),
    );
    resetEmailCtrl.dispose();
    if (pickedEmail == null || !mounted) return;

    if (!kUseDemoMode) {
      try {
        await authService.resetPassword(email: pickedEmail);
        if (mounted) _toast('Password reset link sent to $pickedEmail.');
      } on AuthException catch (e) {
        if (mounted) _toast(e.message);
      }
      return;
    }

    final verified = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EmailOtpScreen(
          email: pickedEmail,
          purpose: 'password_reset',
        ),
      ),
    );
    if (verified != true || !mounted) return;

    final newPassCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final newPass = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Set New Password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: newPassCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'New Password'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: confirmCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Confirm Password'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: kAuthBrand),
            onPressed: () {
              final err = Validators.password(newPassCtrl.text) ??
                  Validators.confirmPassword(confirmCtrl.text, newPassCtrl.text);
              if (err != null) {
                ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(err)));
                return;
              }
              Navigator.pop(ctx, newPassCtrl.text);
            },
            child: const Text('Save Password'),
          ),
        ],
      ),
    );
    newPassCtrl.dispose();
    confirmCtrl.dispose();
    if (newPass == null || !mounted) return;

    try {
      await authService.resetPassword(email: pickedEmail, newPassword: newPass);
      if (!mounted) return;
      _emailCtrl.text = pickedEmail;
      _passCtrl.clear();
      _toast('Password updated! Log in with your new password.');
    } on AuthException catch (e) {
      if (mounted) _toast(e.message);
    }
  }

  void _demoLogin(UserRole role) {
    setState(() => _selectedRole = role);
    _emailCtrl.text = role == UserRole.doctor ? kDemoDoctorEmail : kDemoPatientEmail;
    _passCtrl.text = kDemoPassword;
    _login();
  }

  @override
  Widget build(BuildContext context) {
    return AuthShell(
      trailing: kUseDemoMode
          ? const StatusPill(label: 'Demo', bg: kIndigoDark, fg: Colors.white)
          : null,
      footer: Center(
        child: TextButton(
          onPressed: () => Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const RegisterScreen()),
          ),
          child: const Text('New to Healthbook? Create an account'),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AuthGreeting(
            title: 'Welcome back',
            subtitle: _selectedRole == UserRole.doctor
                ? 'Sign in to manage your schedule, patient queue, and clinical notes.'
                : 'Sign in to book specialists, view prescriptions, and track your health.',
          ),
          const SizedBox(height: 20),

          // Unified Patient / Doctor pill tab switcher (matches RegisterScreen 100%)
          AuthRoleTabs(
            selected: _selectedRole,
            onChanged: (r) => setState(() => _selectedRole = r),
          ),
          const SizedBox(height: 20),

          AuthField(
            label: 'Email',
            controller: _emailCtrl,
            hint: _selectedRole == UserRole.doctor
                ? 'doctor@clinic.com'
                : 'Enter your email',
            keyboardType: TextInputType.emailAddress,
          ),
          AuthField(
            label: 'Password',
            controller: _passCtrl,
            hint: 'Enter your password',
            obscure: _obscure,
            gap: 10,
            suffix: IconButton(
              icon: Icon(_obscure ? CupertinoIcons.eye : CupertinoIcons.eye_slash, size: 19),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),

          // Crisp pixel-aligned Remember me (left) & Forgot password? (right)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _remember = !_remember),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AuthCheckBox(
                          value: _remember,
                          onChanged: (v) => setState(() => _remember = v),
                        ),
                        const SizedBox(width: 9),
                        const Text(
                          'Remember me',
                          style: TextStyle(
                            color: kTextSub,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _loading ? null : _openForgotPassword,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      'Forgot password?',
                      style: TextStyle(
                        color: kAuthBrand,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          AuthButton(label: 'Log In', loading: _loading, onPressed: _login),
          const SizedBox(height: 22),

          const AuthSocialRow(),

          // Clean 1-tap Demo Login button synced with the selected Patient/Doctor tab above
          if (kDebugMode && kUseDemoMode) ...[
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: _loading ? null : () => _demoLogin(_selectedRole),
              style: OutlinedButton.styleFrom(
                backgroundColor: kAuthFieldFill,
                foregroundColor: kIndigoDark,
                side: const BorderSide(color: kBorder),
                minimumSize: const Size(0, 46),
              ),
              icon: Icon(
                _selectedRole == UserRole.doctor
                    ? CupertinoIcons.heart_fill
                    : CupertinoIcons.person_fill,
                size: 16,
                color: kIndigoDark,
              ),
              label: Text(
                _selectedRole == UserRole.doctor
                    ? 'Quick Demo: Doctor Account'
                    : 'Quick Demo: Patient Account',
              ),
            ),
          ],
        ],
      ),
    );
  }
}
