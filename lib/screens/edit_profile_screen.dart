////
// [edit_profile_screen.dart] patient ar doctor profile edit screen — photo downscale upload, home/chamber map pin picker, vitals, qualifications ar bio update
//
import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart' hide Path;

import '../models/app_models.dart';
import '../models/medical_history.dart';
import '../services/auth_service.dart';
import '../services/clinic_store.dart';
import '../services/clinical_sync_service.dart';
import '../services/medical_history_store.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import '../utils/photo_picker_helper.dart';
import '../widgets/app_ui.dart';
import '../widgets/chamber_map.dart';

// Patient ar Doctor duitar jonnoi clean Edit Profile screen
class EditProfileScreen extends StatefulWidget {
  final AppUser user;
  final Doctor? doctor;

  const EditProfileScreen({super.key, required this.user, this.doctor});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();

  late final _nameCtrl = TextEditingController();
  late final _phoneCtrl = TextEditingController();
  late final _dobCtrl = TextEditingController();
  late final _addrCtrl = TextEditingController();

  // patient er vitals ar emergency contact
  late final _ecNameCtrl = TextEditingController();
  late final _ecRelCtrl = TextEditingController();
  late final _ecPhoneCtrl = TextEditingController();
  late final _heightCtrl = TextEditingController();
  late final _weightCtrl = TextEditingController();

  // doctor er chamber & clinical info
  late final _licenseCtrl = TextEditingController();
  late final _hospitalCtrl = TextEditingController();
  late final _chamberCtrl = TextEditingController();
  late final _assistantCtrl = TextEditingController();
  late final _expCtrl = TextEditingController();
  late final _bioCtrl = TextEditingController();

  DateTime? _dob;
  String? _photoPath;
  String _gender = 'Other';
  String _bloodGroup = 'O+';
  String _specialty = 'General Practice';
  double? _homeLat;
  double? _homeLng;
  double? _chamberLat;
  double? _chamberLng;
  bool _saving = false;

  bool get _isDoctor => widget.user.role == UserRole.doctor;
  String get _email => widget.user.email.isNotEmpty ? widget.user.email : widget.user.id;
  Doctor? get _doc => widget.doctor ?? (_isDoctor ? clinicStore.doctorById(widget.user.id) : null);

  static const _bloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];
  static const _specialties = ['General Practice', 'Cardiology', 'Dermatology', 'Neurology', 'Orthopaedics', 'Paediatrics', 'Gynaecology'];

  @override
  void initState() {
    super.initState();
    final u = widget.user;
    final d = _doc;
    final h = !_isDoctor ? medicalHistoryStore.historyFor(u.id, u.id) : null;

    _nameCtrl.text = d?.name ?? u.name;
    _phoneCtrl.text = d?.phone ?? u.phone;
    _dob = d?.dateOfBirth ?? u.dateOfBirth;
    _dobCtrl.text = _dob != null ? _fmtDob(_dob!) : '';
    _addrCtrl.text = u.homeAddress ?? '';
    _photoPath = d?.profilePhotoPath.isNotEmpty == true ? d!.profilePhotoPath : u.profilePhotoPath;
    _gender = ['Male', 'Female', 'Other'].contains(u.gender) ? u.gender! : 'Other';
    _bloodGroup = _bloodGroups.contains(h?.bloodGroup.trim()) ? h!.bloodGroup.trim() : 'O+';

    _ecNameCtrl.text = h?.emergencyContactName ?? '';
    _ecRelCtrl.text = h?.emergencyContactRelationship ?? '';
    _ecPhoneCtrl.text = h?.emergencyContactPhone ?? '';
    _heightCtrl.text = h?.heightCm?.toStringAsFixed(0) ?? '';
    _weightCtrl.text = h?.weightKg?.toStringAsFixed(0) ?? '';

    _specialty = _specialties.contains(d?.specialty) ? d!.specialty : _specialties.first;
    _licenseCtrl.text = d?.licenseNumber ?? '';
    _hospitalCtrl.text = d?.hospitalAffiliation ?? '';
    _chamberCtrl.text = d?.chamberAddress ?? '';
    _assistantCtrl.text = d?.assistantPhone ?? '';
    _expCtrl.text = (d?.yearsOfExperience ?? 0) > 0 ? '${d!.yearsOfExperience}' : '';
    _bioCtrl.text = d?.biography ?? '';
    _homeLat = u.homeLat;
    _homeLng = u.homeLng;
    _chamberLat = d?.chamberLat;
    _chamberLng = d?.chamberLng;
  }

  @override
  void dispose() {
    for (final c in [_nameCtrl, _phoneCtrl, _dobCtrl, _addrCtrl, _ecNameCtrl, _ecRelCtrl, _ecPhoneCtrl, _heightCtrl, _weightCtrl, _licenseCtrl, _hospitalCtrl, _chamberCtrl, _assistantCtrl, _expCtrl, _bioCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  String _fmtDob(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  Future<void> _pickPhoto() async {
    final p = await pickProfilePhoto(context);
    if (p != null && mounted) setState(() => _photoPath = p);
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(context: context, initialDate: _dob ?? DateTime(now.year - 24), firstDate: DateTime(1920), lastDate: now);
    if (picked != null && mounted) setState(() { _dob = picked; _dobCtrl.text = _fmtDob(picked); });
  }

  // map theke location pin + real address pick kore auto-fill kore (patient & doctor duitar jonnoi)
  Future<void> _pickLocationPin({required bool isChamber}) async {
    final lat = isChamber ? _chamberLat : _homeLat;
    final lng = isChamber ? _chamberLng : _homeLng;
    final ctrl = isChamber ? _chamberCtrl : _addrCtrl;
    final fallback = isChamber
        ? (_doc != null ? chamberLatLngFor(_doc!) : kDefaultChamberCenter)
        : latLngForAddress(_addrCtrl.text);
    final initial = (lat != null && lng != null) ? LatLng(lat, lng) : fallback;

    final res = await Navigator.push<ChamberPickResult>(
      context,
      MaterialPageRoute(builder: (_) => ChamberLocationPickerScreen(initialPoint: initial, initialAddress: ctrl.text.trim())),
    );
    if (res == null || !mounted) return;
    setState(() {
      if (isChamber) {
        _chamberLat = res.point.latitude;
        _chamberLng = res.point.longitude;
      } else {
        _homeLat = res.point.latitude;
        _homeLng = res.point.longitude;
      }
      if (res.address != null && res.address!.trim().isNotEmpty) {
        ctrl.text = res.address!.trim();
      }
    });
  }

  // patient ar doctor duitar jonnoi same reusable map pin card
  Widget _locationPinCard({required bool isChamber}) {
    final lat = isChamber ? _chamberLat : _homeLat;
    final lng = isChamber ? _chamberLng : _homeLng;
    final isPinned = lat != null && lng != null;
    final point = isPinned
        ? LatLng(lat, lng)
        : (isChamber ? (_doc != null ? chamberLatLngFor(_doc!) : kDefaultChamberCenter) : latLngForAddress(_addrCtrl.text));

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          _label(isChamber ? 'Chamber Map Pin' : 'My Location Pin'),
          const Spacer(),
          StatusPill(label: isPinned ? 'Pinned' : 'Default Area', bg: isPinned ? kBgSuccess : kPrimaryBlueSoft, fg: isPinned ? kTextSuccess : kPrimaryBlue),
        ]),
        ChamberMapPreview(
          point: point,
          title: _nameCtrl.text.trim().isNotEmpty ? _nameCtrl.text.trim() : (isChamber ? 'Chamber' : 'Home'),
          doctorPhotoPath: isChamber ? _photoPath : null,
          height: 156,
          interactive: false,
          actionLabel: isPinned ? 'Change Pin' : 'Search & Pin',
          onExpandTap: () => _pickLocationPin(isChamber: isChamber),
        ),
        const SizedBox(height: 6),
        Text(
          isPinned
              ? 'Pinned at ${formatCoordinates(point)}'
              : (isChamber ? 'Tap map to search a real hospital or drop your chamber pin.' : 'Tap map to pin your home area for finding nearest doctors.'),
          style: const TextStyle(fontSize: 12, color: kTextMuted),
        ),
      ]),
    );
  }

  void _openQuickActions() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: kCard,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 40, height: 4, decoration: BoxDecoration(color: kBorder, borderRadius: BorderRadius.circular(4))),
            const SizedBox(height: 12),
            ListTile(
              leading: const Icon(CupertinoIcons.camera, color: kPrimaryBlue, size: 21),
              title: const Text('Change Profile Photo', style: TextStyle(fontWeight: FontWeight.w700)),
              onTap: () { Navigator.pop(ctx); _pickPhoto(); },
            ),
            ListTile(
              leading: const Icon(CupertinoIcons.xmark_circle, color: kTextDanger, size: 21),
              title: const Text('Discard Changes', style: TextStyle(fontWeight: FontWeight.w700, color: kTextDanger)),
              onTap: () { Navigator.pop(ctx); Navigator.pop(context, false); },
            ),
          ]),
        ),
      ),
    );
  }

  // sob update AuthService + Firestore (ar patient er medical history) e save kore
  ////
  // edited profile, photo, home/chamber map pin ar patient vitals/medical history Firestore e save kore
  //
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
          homeLat: _isDoctor ? null : _homeLat,
          homeLng: _isDoctor ? null : _homeLng,
          specialty: _isDoctor ? _specialty : null,
          licenseNumber: _isDoctor ? _licenseCtrl.text.trim() : null,
          hospitalAffiliation: _isDoctor ? _hospitalCtrl.text.trim() : null,
          chamberAddress: _isDoctor ? _chamberCtrl.text.trim() : null,
          chamberLat: _isDoctor ? _chamberLat : null,
          chamberLng: _isDoctor ? _chamberLng : null,
          assistantPhone: _isDoctor ? _assistantCtrl.text.trim() : null,
          yearsOfExperience: _isDoctor ? (int.tryParse(_expCtrl.text.trim()) ?? 0) : null,
          biography: _isDoctor ? _bioCtrl.text.trim() : null,
        ),
      );

      if (!_isDoctor) {
        if (_homeLat != null && _homeLng != null) {
          locationStore.setProfileLocation(LatLng(_homeLat!, _homeLng!), _addrCtrl.text);
        } else {
          locationStore.useProfileLocation();
        }
        final ex = medicalHistoryStore.historyFor(widget.user.id, widget.user.id);
        medicalHistoryStore.save(
          patientId: widget.user.id,
          editorId: widget.user.id,
          history: MedicalHistory(
            allergies: ex?.allergies ?? 'None known',
            conditions: ex?.conditions ?? 'None',
            surgeries: ex?.surgeries ?? 'None',
            currentMedicines: ex?.currentMedicines ?? 'None',
            updatedAt: DateTime.now(),
            bloodGroup: _bloodGroup,
            emergencyContactName: _ecNameCtrl.text.trim(),
            emergencyContactRelationship: _ecRelCtrl.text.trim(),
            emergencyContactPhone: _ecPhoneCtrl.text.trim(),
            heightCm: double.tryParse(_heightCtrl.text.trim()),
            weightKg: double.tryParse(_weightCtrl.text.trim()),
          ),
        );
        await clinicalSyncService.syncMedicalHistory(widget.user.id);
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

  Future<void> _showSuccessDialog() => showGeneralDialog<void>(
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
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 22),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Center(
                      child: CircleAvatar(
                        radius: 34,
                        backgroundColor: kPrimaryBlue.withValues(alpha: 0.14),
                        child: const CircleAvatar(radius: 24, backgroundColor: kPrimaryBlue, child: Icon(CupertinoIcons.checkmark_alt, color: Colors.white, size: 26)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text('Profile Updated', textAlign: TextAlign.center, style: AppTheme.display(fontSize: 22, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    const Text('Your profile details have been saved successfully.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, color: kTextSub, height: 1.45)),
                    const SizedBox(height: 22),
                    ElevatedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Okay, Thanks')),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );

  InputDecoration _dec({String? hint, Widget? suffix, bool muted = false}) => InputDecoration(
        hintText: hint,
        suffixIcon: suffix,
        filled: true,
        fillColor: muted ? const Color(0xFFEDF1F7) : kCard,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: const BorderSide(color: kBorder)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: const BorderSide(color: kBorder)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: const BorderSide(color: kPrimaryBlue, width: 1.6)),
      );

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 7),
        child: Text(t, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: kTextDark)),
      );

  Widget _field(String label, TextEditingController ctrl, {String? hint, TextInputType? type, bool readOnly = false, int maxLines = 1, VoidCallback? onTap, Widget? suffix, String? Function(String?)? validator}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _label(label),
          TextFormField(
            controller: ctrl,
            keyboardType: type,
            readOnly: readOnly,
            maxLines: maxLines,
            onTap: onTap,
            validator: validator,
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: kTextDark),
            decoration: _dec(hint: hint, suffix: suffix),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: kCanvas,
        body: SafeArea(
          child: Column(children: [
            // top bar
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
              child: Row(children: [
                IosCircleButton(icon: CupertinoIcons.chevron_back, onTap: () => Navigator.pop(context, false)),
                Expanded(child: Text('Edit Profile', textAlign: TextAlign.center, style: AppTheme.display(fontSize: 19, fontWeight: FontWeight.w700))),
                IosCircleButton(icon: CupertinoIcons.ellipsis, onTap: _openQuickActions),
              ]),
            ),

            Expanded(
              child: Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                  children: [
                    // avatar picker
                    Center(
                      child: Column(children: [
                        GestureDetector(
                          onTap: _pickPhoto,
                          child: Stack(clipBehavior: Clip.none, children: [
                            Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(shape: BoxShape.circle, color: kCard, boxShadow: [BoxShadow(color: kInkBlack.withValues(alpha: 0.08), blurRadius: 16, offset: const Offset(0, 6))]),
                              child: ProfileAvatar(name: _nameCtrl.text.isEmpty ? widget.user.name : _nameCtrl.text, photoPath: _photoPath, radius: 48),
                            ),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(color: kCard, shape: BoxShape.circle, border: Border.all(color: kBorder)),
                                child: const Icon(CupertinoIcons.camera, size: 17, color: kPrimaryBlue),
                              ),
                            ),
                          ]),
                        ),
                        const SizedBox(height: 10),
                        GestureDetector(onTap: _pickPhoto, child: const Text('Change your photo', style: TextStyle(color: kPrimaryBlue, fontSize: 13.5, fontWeight: FontWeight.w700))),
                      ]),
                    ),
                    const SizedBox(height: 22),

                    _field('Full Name', _nameCtrl, hint: 'Enter your full name', validator: (v) => (v == null || v.trim().isEmpty) ? 'Name is required' : null),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        _label('Email Address'),
                        TextFormField(initialValue: _email, readOnly: true, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: kTextSub), decoration: _dec(muted: true)),
                      ]),
                    ),
                    _field('Phone Number', _phoneCtrl, hint: '+880 17XX-XXXXXX', type: TextInputType.phone),
                    _field('Date of Birth', _dobCtrl, hint: 'DD/MM/YYYY', readOnly: true, onTap: _pickDob, suffix: const Icon(CupertinoIcons.calendar, size: 19, color: kTextSub)),

                    if (!_isDoctor) ..._patientFields() else ..._doctorFields(),
                  ],
                ),
              ),
            ),

            // sticky save button
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saving ? null : _save,
                  child: _saving ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white)) : const Text('Save Changes'),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  // patient er gender, address, vitals & emergency info
  List<Widget> _patientFields() => [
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
                    decoration: BoxDecoration(color: sel ? kInkBlack : kCard, borderRadius: BorderRadius.circular(18), border: Border.all(color: sel ? kInkBlack : kBorder)),
                    child: Text(g, textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: sel ? Colors.white : kTextDark)),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
        _field('Home Address', _addrCtrl, hint: 'Search on map or enter address'),
        _locationPinCard(isChamber: false),
        const SizedBox(height: 6),
        Text('Vitals & Emergency ID', style: AppTheme.sectionTitle()),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _label('Blood'),
              DropdownButtonFormField<String>(
                initialValue: _bloodGroup,
                decoration: _dec(),
                items: _bloodGroups.map((b) => DropdownMenuItem(value: b, child: Text(b))).toList(),
                onChanged: (v) => setState(() => _bloodGroup = v ?? 'O+'),
              ),
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(child: _field('Height (cm)', _heightCtrl, hint: '170', type: TextInputType.number)),
          const SizedBox(width: 10),
          Expanded(child: _field('Weight (kg)', _weightCtrl, hint: '68', type: TextInputType.number)),
        ]),
        _field('Emergency Contact Name', _ecNameCtrl, hint: 'Family member or friend'),
        Row(children: [
          Expanded(child: _field('Relationship', _ecRelCtrl, hint: 'e.g. Father')),
          const SizedBox(width: 10),
          Expanded(child: _field('Emergency Phone', _ecPhoneCtrl, hint: '017XXXXXXXX', type: TextInputType.phone)),
        ]),
      ];

  // doctor er specialty, license, chamber address ar interactive map pin card
  List<Widget> _doctorFields() => [
      const SizedBox(height: 6),
      Text('Clinical & Chamber Details', style: AppTheme.sectionTitle()),
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _label('Specialty'),
          DropdownButtonFormField<String>(
            initialValue: _specialty,
            decoration: _dec(),
            items: _specialties.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
            onChanged: (v) => setState(() => _specialty = v ?? _specialties.first),
          ),
        ]),
      ),
      Row(children: [
        Expanded(flex: 2, child: _field('License Number', _licenseCtrl, hint: 'BMDC-A-XXXXX', validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null)),
        const SizedBox(width: 10),
        Expanded(child: _field('Experience', _expCtrl, hint: 'Years', type: TextInputType.number)),
      ]),
      _field('Hospital Affiliation', _hospitalCtrl, hint: 'e.g. Mount Adora Hospital'),
      _field('Chamber Address', _chamberCtrl, hint: 'Search on map or type address'),

      _locationPinCard(isChamber: true),

      _field('Assistant Desk Phone', _assistantCtrl, hint: '+880 17XX-XXXXXX', type: TextInputType.phone),
      _field('About / Biography', _bioCtrl, hint: 'Brief summary of your clinical background', maxLines: 3),
    ];
}
