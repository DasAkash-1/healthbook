import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import '../widgets/app_ui.dart';
import 'doctor_home_page.dart';
import 'email_otp_screen.dart';
import 'home_page.dart';
import 'register_screen.dart';

// Dark Indigo - White Login screen + demo account shortcuts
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

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text;
    if (email.isEmpty || pass.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter your email and password.')),
      );
      return;
    }

    setState(() => _loading = true);
    try {
      final user = await authService.login(email: email, password: pass);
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
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _demoLogin(String email) {
    _emailCtrl.text = email;
    _passCtrl.text = kDemoPassword;
    _login();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          // Dark Indigo hero banner
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(24, MediaQuery.of(context).padding.top + 24, 24, 28),
            decoration: const BoxDecoration(
              gradient: AppTheme.indigoHeader,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      'Healthbook',
                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                    const Spacer(),
                    if (kUseDemoMode)
                      const StatusPill(label: 'Demo Mode', bg: Colors.white, fg: kIndigoDark),
                  ],
                ),
                const SizedBox(height: 22),
                const Text(
                  'Welcome Back',
                  style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: -0.6),
                ),
                const SizedBox(height: 4),
                Text(
                  'Sign in to access your doctors, health records, and receipts.',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 14),
                ),
              ],
            ),
          ),

          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(22),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'Email Address',
                            prefixIcon: Icon(CupertinoIcons.mail, size: 19),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _passCtrl,
                          obscureText: _obscure,
                          decoration: InputDecoration(
                            labelText: 'Password',
                            prefixIcon: const Icon(CupertinoIcons.lock, size: 19),
                            suffixIcon: IconButton(
                              icon: Icon(_obscure ? CupertinoIcons.eye : CupertinoIcons.eye_slash, size: 19),
                              onPressed: () => setState(() => _obscure = !_obscure),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton(
                          onPressed: _loading ? null : _login,
                          style: ElevatedButton.styleFrom(backgroundColor: kIndigoDark),
                          child: _loading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                                )
                              : const Text('Log In'),
                        ),
                        if (kDebugMode) ...[
                          const SizedBox(height: 20),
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
                  ),
                ),
                const SizedBox(height: 14),
                Center(
                  child: TextButton(
                    onPressed: () => Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(builder: (_) => const RegisterScreen()),
                    ),
                    child: const Text('New to Healthbook? Create an account'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
