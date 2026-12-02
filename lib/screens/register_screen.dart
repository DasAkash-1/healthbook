////
// [register_screen.dart] multi-step Patient & Doctor registration (photo, DOB, specialty/BMDC or medical history, password strength meter, Email OTP verify)
//
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../services/auth_service.dart';
import '../utils/app_colors.dart';
import '../utils/photo_picker_helper.dart';
import '../utils/validators.dart';
import '../widgets/app_ui.dart';
import '../widgets/auth_layout.dart';
import '../widgets/medical_history_form.dart';
import '../widgets/password_strength_meter.dart';
import 'email_otp_screen.dart';
import 'login_screen.dart';

// Multi-step registration — consistent Healthbook logo, AuthRoleTabs, greetings & Email OTP
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _accountKey = GlobalKey<FormState>();
  final _profileKey = GlobalKey<FormState>();

  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _dobCtrl = TextEditingController();
  final _licenseCtrl = TextEditingController();
  final _medical = MedicalHistoryControllers();

  DateTime? _dob;
  UserRole _role = UserRole.patient;
  String? _specialty;
  String? _photoPath;

  int _step = 0;
  bool _obscure = true;
  bool _loading = false;
  bool _agreed = true; // checkbox off korle next step block hobe

  static const _specialties = [
    'General Practice', 'Cardiology', 'Dermatology',
    'Neurology', 'Orthopaedics', 'Paediatrics', 'Gynaecology',
  ];

  bool get _isPatient => _role == UserRole.patient;
  int get _totalSteps => _isPatient ? 3 : 2;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _dobCtrl.dispose();
    _licenseCtrl.dispose();
    _medical.dispose();
    super.dispose();
  }

  void _toast(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _pickPhoto() async {
    final picked = await pickProfilePhoto(context);
    if (picked != null && mounted) setState(() => _photoPath = picked);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dob ?? DateTime(now.year - 20),
      firstDate: DateTime(1900),
      lastDate: now,
    );
    if (picked != null) {
      setState(() {
        _dob = picked;
        _dobCtrl.text =
            '${picked.day.toString().padLeft(2, '0')}/${picked.month.toString().padLeft(2, '0')}/${picked.year}';
      });
    }
  }

  void _next() {
    if (_step == 0) {
      if (!_accountKey.currentState!.validate()) return;
      if (!_agreed) {
        _toast('Please agree to the Terms of Service to continue.');
        return;
      }
      setState(() => _step = 1);
      return;
    }
    if (!_profileKey.currentState!.validate()) return;
    if (_role == UserRole.doctor && _specialty == null) return _toast('Please choose your specialty.');
    if (_isPatient) {
      setState(() => _step = 2);
    } else {
      _verifyOtpAndRegister();
    }
  }

  void _back() => setState(() => _step = _step > 0 ? _step - 1 : 0);

  void _goToLogin() =>
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));

  void _submitMedical() {
    if (_medical.allergies.text.trim().isEmpty) {
      return _toast('Please enter your allergies, or write "None".');
    }
    _verifyOtpAndRegister();
  }

  ////
  // registration form sesh hole EmailJS OTP verify koray, tarpor AuthService.register() diye account create kore
  //
  Future<void> _verifyOtpAndRegister() async {
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EmailOtpScreen(
          email: _emailCtrl.text.trim(),
          recipientName: _nameCtrl.text.trim(),
          purpose: 'registration',
        ),
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _loading = true);
    try {
      await authService.register(
        email: _emailCtrl.text.trim(),
        password: _passCtrl.text,
        role: _role,
        profile: UserProfile(
          name: _nameCtrl.text.trim(),
          phone: _phoneCtrl.text.trim(),
          dateOfBirth: _dob!,
          profilePhotoPath: _photoPath,
          specialty: _role == UserRole.doctor ? _specialty : null,
          licenseNumber: _role == UserRole.doctor ? _licenseCtrl.text.trim() : null,
          medicalHistory: _isPatient ? _medical.toHistory() : null,
        ),
      );
      if (!mounted) return;
      _toast('Email verified & account created! Please log in.');
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
    } on AuthException catch (e) {
      if (!mounted) return;
      if (e.message.contains('already exists')) setState(() => _step = 0);
      _toast(e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _field({
    required TextEditingController ctrl,
    required String label,
    Widget? suffix,
    TextInputType? type,
    bool obscure = false,
    bool readOnly = false,
    VoidCallback? onTap,
    String? hint,
    double gap = 14,
    String? Function(String?)? validator,
  }) =>
      AuthField(
        label: label,
        controller: ctrl,
        hint: hint ?? 'Enter your ${label.toLowerCase()}',
        keyboardType: type,
        obscure: obscure,
        readOnly: readOnly,
        onTap: onTap,
        suffix: suffix,
        gap: gap,
        validator: validator,
      );

  Widget _progress() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Step ${_step + 1} of $_totalSteps',
                style: const TextStyle(
                  color: kAuthBrand,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                '${(((_step + 1) / _totalSteps) * 100).round()}%',
                style: const TextStyle(
                  color: kTextMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: (_step + 1) / _totalSteps,
              minHeight: 5,
              color: kAuthBrand,
              backgroundColor: kIndigoSoft,
            ),
          ),
        ],
      );

  void _openTermsSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: kCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: kBorder, borderRadius: BorderRadius.circular(4)),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Healthbook Terms of Service',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kIndigoDark),
            ),
            const SizedBox(height: 12),
            const Text(
              '1. Clinical Privacy: Your medical history, prescriptions, and lab reports are private. Doctors only view them after an approved appointment and your explicit access grant.\n\n'
              '2. Appointments & Refunds: Payments made through bKash, Nagad, Rocket, Visa, or Mastercard are automatically refunded if a doctor declines or you cancel before the visit starts.\n\n'
              '3. Account Security: Email ownership is verified using a 6-digit OTP stored as a salted SHA-256 hash. Healthbook tools support care but do not replace a doctor\'s diagnosis.',
              style: TextStyle(fontSize: 13.5, color: kTextSub, height: 1.5),
            ),
            const SizedBox(height: 18),
            AuthButton(
              label: 'Accept & Close',
              onPressed: () {
                setState(() => _agreed = true);
                Navigator.pop(ctx);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _termsRow() => Padding(
        padding: const EdgeInsets.fromLTRB(4, 2, 4, 20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            AuthCheckBox(
              value: _agreed,
              onChanged: (v) => setState(() => _agreed = v),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  GestureDetector(
                    onTap: () => setState(() => _agreed = !_agreed),
                    child: const Text(
                      'I agree to the ',
                      style: TextStyle(color: kTextSub, fontSize: 13.5, fontWeight: FontWeight.w500),
                    ),
                  ),
                  GestureDetector(
                    onTap: _openTermsSheet,
                    child: const Text(
                      'Terms of Service',
                      style: TextStyle(
                        color: kAuthBrand,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final title = [
      'Create your account',
      _isPatient ? 'Personal details' : 'Doctor profile',
      'Medical history',
    ][_step];
    final sub = [
      'Choose your role and set up your Healthbook credentials.',
      _isPatient
          ? 'Upload a photo and enter your basic contact details.'
          : 'Add your photo, specialty, and BMDC license information.',
      'Shared privately with authorized doctors for safer prescriptions.',
    ][_step];

    // phone er back button e o step back korbe (form data harabe na)
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          if (_step > 0) {
            _back();
          } else {
            _goToLogin();
          }
        }
      },
      child: AuthShell(
        onBack: _step > 0 ? _back : _goToLogin,
        footer: _step == 0
            ? Center(
                child: TextButton(
                  onPressed: _goToLogin,
                  child: const Text('Already have an account? Log in'),
                ),
              )
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _progress(),
            const SizedBox(height: 18),
            AuthGreeting(title: title, subtitle: sub),
            const SizedBox(height: 20),
            if (_step == 0) _accountStep(),
            if (_step == 1) _profileStep(),
            if (_step == 2) _medicalStep(),
            if (_step == 0) ...[
              const SizedBox(height: 22),
              const AuthSocialRow(dividerLabel: 'Or sign up with'),
            ],
          ],
        ),
      ),
    );
  }

  Widget _accountStep() => Form(
        key: _accountKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AuthRoleTabs(
              selected: _role,
              onChanged: (r) => setState(() => _role = r),
            ),
            const SizedBox(height: 18),
            _field(ctrl: _emailCtrl, label: 'Email', type: TextInputType.emailAddress, validator: Validators.email),
            _field(
              ctrl: _passCtrl,
              label: 'Password',
              obscure: _obscure,
              gap: 8,
              suffix: IconButton(
                icon: Icon(_obscure ? CupertinoIcons.eye : CupertinoIcons.eye_slash, size: 19),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
              validator: Validators.password,
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _passCtrl,
              builder: (_, val, _) => PasswordStrengthMeter(password: val.text, email: _emailCtrl.text),
            ),
            _field(
              ctrl: _confirmCtrl,
              label: 'Confirm Password',
              hint: 'Re-enter your password',
              obscure: _obscure,
              gap: 10,
              validator: (v) => Validators.confirmPassword(v, _passCtrl.text),
            ),
            _termsRow(),
            AuthButton(label: 'Continue', onPressed: _next),
          ],
        ),
      );

  Widget _profileStep() => Form(
        key: _profileKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Column(
                children: [
                  ProfileAvatar(
                    name: _nameCtrl.text.isEmpty ? 'User' : _nameCtrl.text,
                    photoPath: _photoPath,
                    radius: 42,
                    onEditTap: _pickPhoto,
                  ),
                  TextButton(
                    onPressed: _pickPhoto,
                    child: Text(_photoPath == null ? 'Upload Profile Photo (Optional)' : 'Change Photo'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            _field(ctrl: _nameCtrl, label: 'Full Name', validator: Validators.name),
            _field(ctrl: _phoneCtrl, label: 'Phone Number', type: TextInputType.phone, validator: Validators.phone),
            _field(
              ctrl: _dobCtrl,
              label: 'Date of Birth',
              hint: 'DD/MM/YYYY',
              suffix: const Icon(CupertinoIcons.calendar, size: 19),
              readOnly: true,
              onTap: _pickDate,
              validator: (_) => Validators.dateOfBirth(_dob),
            ),
            if (_role == UserRole.doctor) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AuthLabel('Specialty'),
                    DropdownButtonFormField<String>(
                      initialValue: _specialty,
                      hint: const Text('Choose your specialty'),
                      decoration: const InputDecoration(),
                      items: [for (final s in _specialties) DropdownMenuItem(value: s, child: Text(s))],
                      onChanged: (v) => setState(() => _specialty = v),
                    ),
                  ],
                ),
              ),
              _field(
                ctrl: _licenseCtrl,
                label: 'Medical License Number',
                validator: (v) => (v == null || v.trim().isEmpty) ? 'License number is required' : null,
              ),
            ],
            AuthButton(
              label: _isPatient ? 'Continue' : 'Verify Email & Create Account',
              onPressed: _next,
              loading: _loading,
            ),
          ],
        ),
      );

  Widget _medicalStep() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MedicalHistoryFields(controllers: _medical),
          AuthButton(
            label: 'Verify Email & Create Account',
            onPressed: _submitMedical,
            loading: _loading,
          ),
        ],
      );
}
