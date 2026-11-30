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

// Login screen (indigo + white) + forgot password + demo account shortcuts
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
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
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => next));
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

    // Live Firebase mode: Firebase Auth sends password reset email directly
    if (!kUseDemoMode) {
      try {
        await authService.resetPassword(email: pickedEmail);
        if (mounted) _toast('Password reset link sent to $pickedEmail.');
      } on AuthException catch (e) {
        if (mounted) _toast(e.message);
      }
      return;
    }

    // Demo mode: Email OTP verify korar pore notun password set korar dialog dekhabe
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

  void _demoLogin(String email) {
    _emailCtrl.text = email;
    _passCtrl.text = kDemoPassword;
    _login();
  }

  @override
  Widget build(BuildContext context) {
    return AuthShell(
      headerExtra: kUseDemoMode
          ? const StatusPill(label: 'Demo Mode', bg: kIndigoDark, fg: Colors.white)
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
          const AuthHeading('Welcome Back to Healthbook'),
          const SizedBox(height: 26),
          AuthField(
            label: 'Email',
            controller: _emailCtrl,
            hint: 'Enter your email',
            keyboardType: TextInputType.emailAddress,
          ),
          AuthField(
            label: 'Password',
            controller: _passCtrl,
            hint: 'Enter your password',
            obscure: _obscure,
            gap: 8,
            suffix: IconButton(
              icon: Icon(_obscure ? CupertinoIcons.eye : CupertinoIcons.eye_slash, size: 19),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
          Row(
            children: [
              Flexible(
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _remember = !_remember),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 28,
                        height: 28,
                        child: Checkbox(
                          value: _remember,
                          activeColor: kAuthBrand,
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          onChanged: (v) => setState(() => _remember = v ?? false),
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Flexible(
                        child: Text('Remember me', style: TextStyle(color: kTextMuted, fontSize: 13.5)),
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: kAuthBrand,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
                onPressed: _loading ? null : _openForgotPassword,
                child: const Text('Forgot password?'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          AuthButton(label: 'Log In', loading: _loading, onPressed: _login),
          const SizedBox(height: 26),
          const AuthSocialRow(),
          if (kDebugMode) ...[
            const SizedBox(height: 26),
            const Text(
              'Quick Demo Login',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: kTextMuted),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _loading ? null : () => _demoLogin(kDemoPatientEmail),
                    icon: const Icon(CupertinoIcons.person_fill, size: 16),
                    label: const Text('Patient'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _loading ? null : () => _demoLogin(kDemoDoctorEmail),
                    icon: const Icon(CupertinoIcons.heart_fill, size: 16),
                    label: const Text('Doctor'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
