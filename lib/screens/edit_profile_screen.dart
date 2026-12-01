import 'dart:ui';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../models/medical_history.dart';
import '../services/auth_service.dart';
import '../services/clinic_store.dart';
import '../services/medical_history_store.dart';
import '../utils/app_colors.dart';
import '../utils/photo_picker_helper.dart';
import '../widgets/app_ui.dart';

// Dedicated full-screen iOS Edit Profile screen (Patient & Doctor duitar jonnoi kaj kore)
class EditProfileScreen extends StatefulWidget {
  final AppUser user;
  final Doctor? doctor;

  const EditProfileScreen({
    super.key,
    required this.user,
    this.doctor,
  });

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _dobCtrl;
  late final TextEditingController _addrCtrl;

  // Patient vitals & emergency ID
  late final TextEditingController _ecNameCtrl;
  late final TextEditingController _ecRelCtrl;
  late final TextEditingController _ecPhoneCtrl;
  late final TextEditingController _heightCtrl;
  late final TextEditingController _weightCtrl;

  // Doctor clinical fields
  late final TextEditingController _licenseCtrl;
  late final TextEditingController _hospitalCtrl;
  late final TextEditingController _chamberCtrl;
  late final TextEditingController _assistantCtrl;
  late final TextEditingController _expCtrl;
  late final TextEditingController _bioCtrl;

  DateTime? _dob;
  String? _photoPath;
  String _gender = 'Other';
  String _bloodGroup = 'O+';
  String _specialty = 'General Practice';
  bool _saving = false;

  bool get _isDoctor => widget.user.role == UserRole.doctor;
  Color get _accent => _isDoctor ? kIndigoDark : kPrimaryBlue;
  String get _email => widget.user.email.isNotEmpty ? widget.user.email : widget.user.id;

  static const _bloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];
  static const _specialties = [
    'General Practice', 'Cardiology', 'Dermatology',
    'Neurology', 'Orthopaedics', 'Paediatrics', 'Gynaecology',
  ];

  @override
  void initState() {
    super.initState();
    final u = widget.user;
    final d = widget.doctor ?? (_isDoctor ? clinicStore.doctorById(u.id) : null);
    final h = !_isDoctor ? medicalHistoryStore.historyFor(u.id, u.id) : null;

    _nameCtrl = TextEditingController(text: d?.name ?? u.name);
    _phoneCtrl = TextEditingController(text: d?.phone ?? u.phone);
    _dob = d?.dateOfBirth ?? u.dateOfBirth;
    _dobCtrl = TextEditingController(text: _dob != null ? _fmtDob(_dob!) : '');
    _addrCtrl = TextEditingController(text: u.homeAddress ?? '');
    _photoPath = (d?.profilePhotoPath.isNotEmpty == true)
        ? d!.profilePhotoPath
        : u.profilePhotoPath;

    _gender = ['Male', 'Female', 'Other'].contains(u.gender) ? u.gender! : 'Other';
    final existingBlood = h?.bloodGroup.trim() ?? '';
    _bloodGroup = _bloodGroups.contains(existingBlood) ? existingBlood : 'O+';

    _ecNameCtrl = TextEditingController(text: h?.emergencyContactName ?? '');
    _ecRelCtrl = TextEditingController(text: h?.emergencyContactRelationship ?? '');
    _ecPhoneCtrl = TextEditingController(text: h?.emergencyContactPhone ?? '');
    _heightCtrl = TextEditingController(text: h?.heightCm?.toStringAsFixed(0) ?? '');
    _weightCtrl = TextEditingController(text: h?.weightKg?.toStringAsFixed(0) ?? '');

    final existingSpec = d?.specialty ?? '';
    _specialty = _specialties.contains(existingSpec) ? existingSpec : _specialties.first;
    _licenseCtrl = TextEditingController(text: d?.licenseNumber ?? '');
    _hospitalCtrl = TextEditingController(text: d?.hospitalAffiliation ?? '');
    _chamberCtrl = TextEditingController(text: d?.chamberAddress ?? '');
    _assistantCtrl = TextEditingController(text: d?.assistantPhone ?? '');
    _expCtrl = TextEditingController(text: (d?.yearsOfExperience ?? 0) > 0 ? '${d!.yearsOfExperience}' : '');
    _bioCtrl = TextEditingController(text: d?.biography ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _dobCtrl.dispose();
    _addrCtrl.dispose();
    _ecNameCtrl.dispose();
    _ecRelCtrl.dispose();
    _ecPhoneCtrl.dispose();
    _heightCtrl.dispose();
    _weightCtrl.dispose();
    _licenseCtrl.dispose();
    _hospitalCtrl.dispose();
    _chamberCtrl.dispose();
    _assistantCtrl.dispose();
    _expCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  String _fmtDob(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';

  Future<void> _pickPhoto() async {
    final picked = await pickProfilePhoto(context);
    if (picked != null && mounted) setState(() => _photoPath = picked);
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dob ?? DateTime(now.year - 24),
      firstDate: DateTime(1920),
      lastDate: now,
    );
    if (picked != null && mounted) {
      setState(() {
        _dob = picked;
        _dobCtrl.text = _fmtDob(picked);
      });
    }
  }

  void _openQuickActions() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: kCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: kBorder, borderRadius: BorderRadius.circular(4)),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: Icon(CupertinoIcons.camera, color: _accent, size: 21),
                title: const Text('Change Profile Photo', style: TextStyle(fontWeight: FontWeight.w700)),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickPhoto();
                },
              ),
              ListTile(
                leading: const Icon(CupertinoIcons.xmark_circle, color: kTextDanger, size: 21),
                title: const Text('Discard Changes', style: TextStyle(fontWeight: FontWeight.w700, color: kTextDanger)),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.pop(context, false);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);

    try {
      await authService.updateProfile(
        email: _email,
        profile: UserProfile(
          name: _nameCtrl.text.trim(),
          phone: _phoneCtrl.text.trim(),
          dateOfBirth: _dob ?? DateTime(1995, 1, 1),
          profilePhotoPath: _photoPath,
          gender: _isDoctor ? widget.user.gender : _gender,
          homeAddress: _isDoctor ? widget.user.homeAddress : _addrCtrl.text.trim(),
          specialty: _isDoctor ? _specialty : null,
          licenseNumber: _isDoctor ? _licenseCtrl.text.trim() : null,
          hospitalAffiliation: _isDoctor ? _hospitalCtrl.text.trim() : null,
          chamberAddress: _isDoctor ? _chamberCtrl.text.trim() : null,
          assistantPhone: _isDoctor ? _assistantCtrl.text.trim() : null,
          yearsOfExperience: _isDoctor ? (int.tryParse(_expCtrl.text.trim()) ?? 0) : null,
          biography: _isDoctor ? _bioCtrl.text.trim() : null,
        ),
      );

      if (!_isDoctor) {
        final existing = medicalHistoryStore.historyFor(widget.user.id, widget.user.id);
        final updatedHistory = MedicalHistory(
          allergies: existing?.allergies ?? 'None known',
          conditions: existing?.conditions ?? 'None',
          surgeries: existing?.surgeries ?? 'None',
          currentMedicines: existing?.currentMedicines ?? 'None',
          updatedAt: DateTime.now(),
          bloodGroup: _bloodGroup,
          emergencyContactName: _ecNameCtrl.text.trim(),
          emergencyContactRelationship: _ecRelCtrl.text.trim(),
          emergencyContactPhone: _ecPhoneCtrl.text.trim(),
          heightCm: double.tryParse(_heightCtrl.text.trim()),
          weightKg: double.tryParse(_weightCtrl.text.trim()),
        );
        medicalHistoryStore.save(
          patientId: widget.user.id,
          editorId: widget.user.id,
          history: updatedHistory,
        );
        if (!kUseDemoMode && Firebase.apps.isNotEmpty) {
          await FirebaseFirestore.instance.collection('users').doc(widget.user.id).set({
            'medicalHistory': {
              'allergies': updatedHistory.allergies,
              'conditions': updatedHistory.conditions,
              'surgeries': updatedHistory.surgeries,
              'currentMedicines': updatedHistory.currentMedicines,
              'bloodGroup': updatedHistory.bloodGroup,
              'emergencyContactName': updatedHistory.emergencyContactName,
              'emergencyContactRelationship': updatedHistory.emergencyContactRelationship,
              'emergencyContactPhone': updatedHistory.emergencyContactPhone,
              'heightCm': updatedHistory.heightCm,
              'weightKg': updatedHistory.weightKg,
              'updatedAt': Timestamp.fromDate(updatedHistory.updatedAt),
            },
          }, SetOptions(merge: true));
        }
      }

      if (!mounted) return;
      setState(() => _saving = false);
      await _showSuccessDialog();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  // Frosted-glass blurred "Profile Updated" modal (matching reference screenshot!)
  Future<void> _showSuccessDialog() {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'Profile Updated',
      barrierColor: kInkBlack.withValues(alpha: 0.22),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, _, _) => BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 7, sigmaY: 7),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Material(
              color: kCard,
              borderRadius: BorderRadius.circular(28),
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 30, 24, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: SizedBox(
                        width: 140,
                        height: 92,
                        child: CustomPaint(
                          painter: _SuccessSparklePainter(accent: _accent),
                          child: Center(
                            child: Container(
                              width: 72,
                              height: 72,
                              decoration: BoxDecoration(
                                color: _accent.withValues(alpha: 0.14),
                                shape: BoxShape.circle,
                              ),
                              child: Center(
                                child: Container(
                                  width: 50,
                                  height: 50,
                                  decoration: BoxDecoration(
                                    color: _accent,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    CupertinoIcons.checkmark_alt,
                                    color: Colors.white,
                                    size: 28,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Profile Updated',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: kTextDark,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Your personal details and profile photo have been saved successfully.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13.5, color: kTextSub, height: 1.45),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: ElevatedButton.styleFrom(backgroundColor: _accent),
                      child: const Text('Okay, Thanks'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _pillDec({String? hint, Widget? suffix, bool muted = false}) {
    return InputDecoration(
      hintText: hint,
      suffixIcon: suffix,
      filled: true,
      fillColor: muted ? const Color(0xFFEDF1F7) : kCard,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: const BorderSide(color: kBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: const BorderSide(color: kBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(20),
        borderSide: BorderSide(color: _accent, width: 1.6),
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 7),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: kTextDark,
          ),
        ),
      );

  Widget _field({
    required String label,
    required TextEditingController ctrl,
    String? hint,
    TextInputType? type,
    bool readOnly = false,
    int maxLines = 1,
    VoidCallback? onTap,
    Widget? suffix,
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label(label),
          TextFormField(
            controller: ctrl,
            keyboardType: type,
            readOnly: readOnly,
            maxLines: maxLines,
            onTap: onTap,
            validator: validator,
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: kTextDark),
            decoration: _pillDec(hint: hint, suffix: suffix),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kCanvas,
      body: SafeArea(
        child: Column(
          children: [
            // Clean iOS top bar (<   Edit Profile   •••)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
              child: Row(
                children: [
                  IosCircleButton(
                    icon: CupertinoIcons.chevron_back,
                    onTap: () => Navigator.pop(context, false),
                  ),
                  const Expanded(
                    child: Text(
                      'Edit Profile',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: kTextDark,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  IosCircleButton(
                    icon: CupertinoIcons.ellipsis,
                    onTap: _openQuickActions,
                  ),
                ],
              ),
            ),

            Expanded(
              child: Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                  children: [
                    // Centered avatar with floating crisp camera circle (matching reference!)
                    Center(
                      child: Column(
                        children: [
                          GestureDetector(
                            onTap: _pickPhoto,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(3),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: kCard,
                                    boxShadow: [
                                      BoxShadow(
                                        color: kInkBlack.withValues(alpha: 0.08),
                                        blurRadius: 16,
                                        offset: const Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  child: ProfileAvatar(
                                    name: _nameCtrl.text.isEmpty ? widget.user.name : _nameCtrl.text,
                                    photoPath: _photoPath,
                                    radius: 48,
                                  ),
                                ),
                                Positioned(
                                  right: 0,
                                  bottom: 0,
                                  child: Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      color: kCard,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: kBorder),
                                      boxShadow: [
                                        BoxShadow(
                                          color: kInkBlack.withValues(alpha: 0.1),
                                          blurRadius: 8,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: Icon(CupertinoIcons.camera, size: 17, color: _accent),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          GestureDetector(
                            onTap: _pickPhoto,
                            child: Text(
                              'Change your photo',
                              style: TextStyle(
                                color: _accent,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Personal Info Fields
                    _field(
                      label: 'Full Name',
                      ctrl: _nameCtrl,
                      hint: 'Enter your full name',
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Name is required' : null,
                    ),

                    // Read-only Email display
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _label('Email Address'),
                          TextFormField(
                            initialValue: _email,
                            readOnly: true,
                            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: kTextSub),
                            decoration: _pillDec(muted: true),
                          ),
                        ],
                      ),
                    ),

                    _field(
                      label: 'Phone Number',
                      ctrl: _phoneCtrl,
                      hint: '+880 17XX-XXXXXX',
                      type: TextInputType.phone,
                    ),

                    _field(
                      label: 'Date of Birth',
                      ctrl: _dobCtrl,
                      hint: 'DD/MM/YYYY',
                      readOnly: true,
                      onTap: _pickDob,
                      suffix: const Icon(CupertinoIcons.calendar, size: 19, color: kTextSub),
                    ),

                    if (!_isDoctor) ...[
                      // Gender pills
                      _label('Gender'),
                      Row(
                        children: ['Male', 'Female', 'Other'].map((g) {
                          final sel = _gender == g;
                          return Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(right: g == 'Other' ? 0 : 8),
                              child: GestureDetector(
                                onTap: () => setState(() => _gender = g),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 160),
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  decoration: BoxDecoration(
                                    color: sel ? kInkBlack : kCard,
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(color: sel ? kInkBlack : kBorder),
                                  ),
                                  child: Text(
                                    g,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: sel ? Colors.white : kTextDark,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),

                      _field(
                        label: 'Home Address',
                        ctrl: _addrCtrl,
                        hint: 'Enter your address',
                      ),

                      const SizedBox(height: 6),
                      const Text(
                        'Vitals & Emergency ID',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: kTextDark),
                      ),
                      const SizedBox(height: 12),

                      // Blood Group + Height + Weight
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _label('Blood'),
                                DropdownButtonFormField<String>(
                                  initialValue: _bloodGroup,
                                  decoration: _pillDec(),
                                  items: _bloodGroups
                                      .map((b) => DropdownMenuItem(value: b, child: Text(b)))
                                      .toList(),
                                  onChanged: (v) => setState(() => _bloodGroup = v ?? 'O+'),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _field(
                              label: 'Height (cm)',
                              ctrl: _heightCtrl,
                              hint: '170',
                              type: TextInputType.number,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _field(
                              label: 'Weight (kg)',
                              ctrl: _weightCtrl,
                              hint: '68',
                              type: TextInputType.number,
                            ),
                          ),
                        ],
                      ),

                      _field(
                        label: 'Emergency Contact Name',
                        ctrl: _ecNameCtrl,
                        hint: 'Full name of family member or friend',
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: _field(
                              label: 'Relationship',
                              ctrl: _ecRelCtrl,
                              hint: 'e.g. Father',
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _field(
                              label: 'Emergency Phone',
                              ctrl: _ecPhoneCtrl,
                              hint: '017XXXXXXXX',
                              type: TextInputType.phone,
                            ),
                          ),
                        ],
                      ),
                    ] else ...[
                      // Doctor Clinical Details
                      const SizedBox(height: 6),
                      const Text(
                        'Clinical & Chamber Details',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: kTextDark),
                      ),
                      const SizedBox(height: 12),

                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _label('Specialty'),
                            DropdownButtonFormField<String>(
                              initialValue: _specialty,
                              decoration: _pillDec(),
                              items: _specialties
                                  .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                                  .toList(),
                              onChanged: (v) => setState(() => _specialty = v ?? _specialties.first),
                            ),
                          ],
                        ),
                      ),

                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: _field(
                              label: 'License Number',
                              ctrl: _licenseCtrl,
                              hint: 'BMDC-A-XXXXX',
                              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _field(
                              label: 'Experience',
                              ctrl: _expCtrl,
                              hint: 'Years',
                              type: TextInputType.number,
                            ),
                          ),
                        ],
                      ),

                      _field(
                        label: 'Hospital Affiliation',
                        ctrl: _hospitalCtrl,
                        hint: 'e.g. Square Hospitals Ltd.',
                      ),
                      _field(
                        label: 'Chamber Address',
                        ctrl: _chamberCtrl,
                        hint: 'Chamber room & location',
                      ),
                      _field(
                        label: 'Assistant Desk Phone',
                        ctrl: _assistantCtrl,
                        hint: '+880 17XX-XXXXXX',
                        type: TextInputType.phone,
                      ),
                      _field(
                        label: 'About / Biography',
                        ctrl: _bioCtrl,
                        hint: 'Brief summary of your clinical background',
                        maxLines: 3,
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Sticky Full-Width Save Button (matching reference!)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saving ? null : _save,
                  style: ElevatedButton.styleFrom(backgroundColor: _accent),
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                        )
                      : const Text('Save Changes'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SuccessSparklePainter extends CustomPainter {
  final Color accent;
  _SuccessSparklePainter({required this.accent});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final dots = [
      (Offset(cx - 52, cy - 22), accent.withValues(alpha: 0.45), 4.0),
      (Offset(cx + 50, cy - 24), accent.withValues(alpha: 0.35), 3.2),
      (Offset(cx - 46, cy + 26), accent.withValues(alpha: 0.28), 2.8),
      (Offset(cx + 54, cy + 18), accent.withValues(alpha: 0.45), 3.8),
      (Offset(cx - 18, cy - 40), accent.withValues(alpha: 0.25), 2.5),
      (Offset(cx + 26, cy + 36), accent.withValues(alpha: 0.3), 2.5),
    ];
    for (final (pos, color, r) in dots) {
      canvas.drawCircle(pos, r, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _SuccessSparklePainter old) => old.accent != accent;
}
