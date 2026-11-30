import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import '../utils/photo_picker_helper.dart';
import '../utils/validators.dart';
import '../widgets/app_ui.dart';
import '../widgets/medical_history_form.dart';
import '../widgets/password_strength_meter.dart';
import 'email_otp_screen.dart';
import 'login_screen.dart';

// Dark Indigo - White multi-step registration + profile photo + Email OTP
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
      if (_accountKey.currentState!.validate()) setState(() => _step = 1);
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

  void _submitMedical() {
    if (_medical.allergies.text.trim().isEmpty) {
      return _toast('Please enter your allergies, or write "None".');
    }
    _verifyOtpAndRegister();
  }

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
    IconData? icon,
    Widget? suffix,
    TextInputType? type,
    bool obscure = false,
    bool readOnly = false,
    VoidCallback? onTap,
    String? hint,
    double gap = 14,
    String? Function(String?)? validator,
  }) =>
      Padding(
        padding: EdgeInsets.only(bottom: gap),
        child: TextFormField(
          controller: ctrl,
          keyboardType: type,
          obscureText: obscure,
          readOnly: readOnly,
          onTap: onTap,
          validator: validator,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            prefixIcon: icon != null ? Icon(icon, size: 19) : null,
            suffixIcon: suffix,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final title = ['Create Account', 'Your Profile', 'Medical History'][_step];
    final sub = [
      'Choose your role and create secure credentials.',
      'Upload a photo and fill in your personal details.',
      'Helps doctors verify allergies safely before prescribing.',
    ][_step];

    return Scaffold(
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 12, 20, 22),
            decoration: const BoxDecoration(
              gradient: AppTheme.indigoHeader,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (_step > 0)
                      IosCircleButton(
                        icon: CupertinoIcons.chevron_back,
                        bgColor: Colors.white.withValues(alpha: 0.14),
                        borderColor: Colors.white.withValues(alpha: 0.2),
                        iconColor: Colors.white,
                        size: 38,
                        onTap: _back,
                      )
                    else
                      const SizedBox(width: 38, height: 38),
                    const Spacer(),
                    StatusPill(
                      label: 'Step ${_step + 1} of $_totalSteps',
                      bg: Colors.white.withValues(alpha: 0.16),
                      fg: Colors.white,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(title, style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text(sub, style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: 13.5)),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: (_step + 1) / _totalSteps,
                    minHeight: 5,
                    color: Colors.white,
                    backgroundColor: Colors.white.withValues(alpha: 0.2),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_step == 0) _accountStep(),
                        if (_step == 1) _profileStep(),
                        if (_step == 2) _medicalStep(),
                      ],
                    ),
                  ),
                ),
                if (_step == 0) ...[
                  const SizedBox(height: 12),
                  Center(
                    child: TextButton(
                      onPressed: () => Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(builder: (_) => const LoginScreen()),
                      ),
                      child: const Text('Already have an account? Log in'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _accountStep() => Form(
        key: _accountKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<UserRole>(
              segments: const [
                ButtonSegment(value: UserRole.patient, label: Text('Patient'), icon: Icon(CupertinoIcons.person_fill, size: 16)),
                ButtonSegment(value: UserRole.doctor, label: Text('Doctor'), icon: Icon(CupertinoIcons.heart_fill, size: 16)),
              ],
              selected: {_role},
              onSelectionChanged: (s) => setState(() => _role = s.first),
            ),
            const SizedBox(height: 16),
            _field(ctrl: _emailCtrl, label: 'Email', icon: CupertinoIcons.mail, type: TextInputType.emailAddress, validator: Validators.email),
            _field(
              ctrl: _passCtrl,
              label: 'Password',
              icon: CupertinoIcons.lock,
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
              icon: CupertinoIcons.lock,
              obscure: _obscure,
              validator: (v) => Validators.confirmPassword(v, _passCtrl.text),
            ),
            ElevatedButton(
              onPressed: _next,
              style: ElevatedButton.styleFrom(backgroundColor: kIndigoDark),
              child: const Text('Continue'),
            ),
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
            _field(ctrl: _nameCtrl, label: 'Full Name', icon: CupertinoIcons.person, validator: Validators.name),
            _field(ctrl: _phoneCtrl, label: 'Phone Number', icon: CupertinoIcons.phone, type: TextInputType.phone, validator: Validators.phone),
            _field(
              ctrl: _dobCtrl,
              label: 'Date of Birth',
              hint: 'DD/MM/YYYY',
              icon: CupertinoIcons.calendar,
              readOnly: true,
              onTap: _pickDate,
              validator: (_) => Validators.dateOfBirth(_dob),
            ),
            if (_role == UserRole.doctor) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: DropdownButtonFormField<String>(
                  initialValue: _specialty,
                  decoration: const InputDecoration(
                    labelText: 'Specialty',
                    prefixIcon: Icon(CupertinoIcons.star_circle, size: 19),
                  ),
                  items: [for (final s in _specialties) DropdownMenuItem(value: s, child: Text(s))],
                  onChanged: (v) => setState(() => _specialty = v),
                ),
              ),
              _field(
                ctrl: _licenseCtrl,
                label: 'Medical License Number',
                icon: CupertinoIcons.rosette,
                validator: (v) => (v == null || v.trim().isEmpty) ? 'License number is required' : null,
              ),
            ],
            ElevatedButton(
              onPressed: _loading ? null : _next,
              style: ElevatedButton.styleFrom(backgroundColor: kIndigoDark),
              child: Text(_isPatient ? 'Continue' : 'Verify Email & Create Account'),
            ),
          ],
        ),
      );

  Widget _medicalStep() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MedicalHistoryFields(controllers: _medical),
          ElevatedButton(
            onPressed: _loading ? null : _submitMedical,
            style: ElevatedButton.styleFrom(backgroundColor: kIndigoDark),
            child: _loading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                  )
                : const Text('Verify Email & Create Account'),
          ),
        ],
      );
}
