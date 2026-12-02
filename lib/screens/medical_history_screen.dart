////
// [medical_history_screen.dart] patient nijere medical history edit kore; doctor er jonno clean Patient Clinical Info overview (BMI, blood group, allergies, emergency contact) dekhay
//
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/medical_history.dart';
import '../services/auth_service.dart';
import '../services/clinical_sync_service.dart';
import '../services/medical_history_store.dart';
import '../services/prescription_store.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import '../utils/bmi.dart';
import '../widgets/app_ui.dart';
import '../widgets/medical_history_form.dart';
import 'checkup_reports_screen.dart';
import 'prescriptions_screen.dart';

// Patient medical history screen — patient edit kore, doctor clean clinical summary dekhe
class MedicalHistoryScreen extends StatefulWidget {
  final String patientId;
  const MedicalHistoryScreen({super.key, required this.patientId});

  @override
  State<MedicalHistoryScreen> createState() => _MedicalHistoryScreenState();
}

class _MedicalHistoryScreenState extends State<MedicalHistoryScreen> {
  final _ctrls = MedicalHistoryControllers();
  MedicalHistory? _history;
  String? _error;
  bool _saving = false;

  String get _viewerId => authService.currentUser?.id ?? '';
  bool get _isPatient => _viewerId == widget.patientId;

  @override
  void initState() {
    super.initState();
    _loadLocal();
    _syncFromCloud();
  }

  void _loadLocal() {
    try {
      final h = medicalHistoryStore.historyFor(widget.patientId, _viewerId);
      _history = h;
      if (h != null) _ctrls.fill(h);
      _error = null;
    } on MedicalHistoryException catch (e) {
      _error = e.message;
    }
  }

  Future<void> _syncFromCloud() async {
    await clinicalSyncService.refreshPatient(widget.patientId);
    if (!mounted) return;
    setState(_loadLocal);
  }

  @override
  void dispose() {
    _ctrls.dispose();
    super.dispose();
  }

  // patient er edited medical history save kore (existing blood group, emergency contact ar BMI preserve rekhe)
  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final existing = medicalHistoryStore.historyFor(widget.patientId, _viewerId);
      final updated = _ctrls.toHistory().copyWith(
            bloodGroup: existing?.bloodGroup ?? '',
            emergencyContactName: existing?.emergencyContactName ?? '',
            emergencyContactRelationship: existing?.emergencyContactRelationship ?? '',
            emergencyContactPhone: existing?.emergencyContactPhone ?? '',
            heightCm: existing?.heightCm,
            weightKg: existing?.weightKg,
          );
      medicalHistoryStore.save(
        patientId: widget.patientId,
        editorId: _viewerId,
        history: updated,
      );
      final syncErr = await clinicalSyncService.syncMedicalHistory(widget.patientId);
      if (!mounted) return;
      _history = updated;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(syncErr ?? 'Medical history saved.')),
      );
    } on MedicalHistoryException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // doctor der jonno clean clinical profile card (vitals, allergies, conditions, emergency contact)
  Widget _doctorOverview() {
    final h = _history;
    final name = clinicalSyncService.patientNameFor(widget.patientId) ?? 'Patient';
    final photo = clinicalSyncService.patientPhotoFor(widget.patientId);
    final medCount = prescriptionStore.medicationsFor(widget.patientId).length;
    final bmi = (h?.heightCm != null && h?.weightKg != null)
        ? calculateBmi(heightCm: h!.heightCm!, weightKg: h.weightKg!)
        : null;
    final blood = (h?.bloodGroup.trim().isNotEmpty ?? false) ? h!.bloodGroup.trim() : 'N/A';
    final allergies = (h?.allergies.trim().isNotEmpty ?? false) ? h!.allergies.trim() : 'None recorded';

    Widget infoTile(String label, String val, {bool highlight = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kTextMuted)),
              const SizedBox(height: 3),
              Text(
                val.isEmpty ? 'None recorded' : val,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
                  color: highlight ? kTextDanger : kTextDark,
                  height: 1.4,
                ),
              ),
            ],
          ),
        );

    return RefreshIndicator(
      color: kPrimaryBlue,
      onRefresh: _syncFromCloud,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          // Patient header + key vitals pills
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ProfileAvatar(name: name, photoPath: photo, radius: 26),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name, style: AppTheme.display(fontSize: 18, fontWeight: FontWeight.w700)),
                            Text('$medCount active medication${medCount == 1 ? '' : 's'}',
                                style: const TextStyle(fontSize: 12.5, color: kTextSub)),
                          ],
                        ),
                      ),
                      StatusPill(label: blood, bg: kBgDanger, fg: kTextDanger),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (bmi != null)
                        StatusPill(
                          label: 'BMI ${bmi.value.toStringAsFixed(1)} (${bmi.categoryLabel})',
                          bg: kPeachSoft,
                          fg: kPeachText,
                        ),
                      if (h?.heightCm != null)
                        StatusPill(label: '${h!.heightCm!.toStringAsFixed(0)} cm', bg: kSkySoft, fg: kSkyText),
                      if (h?.weightKg != null)
                        StatusPill(label: '${h!.weightKg!.toStringAsFixed(1)} kg', bg: kMintSoft, fg: kMintText),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Allergies & Clinical Background
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  infoTile(
                    'Allergies',
                    allergies,
                    highlight: allergies.toLowerCase() != 'none' && allergies.toLowerCase() != 'none recorded',
                  ),
                  const Divider(height: 16, color: kBorder),
                  infoTile('Chronic Conditions', h?.conditions ?? ''),
                  infoTile('Past Surgeries / Hospitalizations', h?.surgeries ?? ''),
                  infoTile('Self-Reported Current Medicines', h?.currentMedicines ?? ''),
                  if ((h?.emergencyContactName.isNotEmpty ?? false) ||
                      (h?.emergencyContactPhone.isNotEmpty ?? false)) ...[
                    const Divider(height: 16, color: kBorder),
                    infoTile(
                      'Emergency Contact',
                      '${h?.emergencyContactName ?? ''}'
                      '${(h?.emergencyContactRelationship.isNotEmpty ?? false) ? ' (${h!.emergencyContactRelationship})' : ''}'
                      '${(h?.emergencyContactPhone.isNotEmpty ?? false) ? ' • ${h!.emergencyContactPhone}' : ''}',
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Quick jump to Prescriptions & Checkup Reports
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PrescriptionsScreen(patientId: widget.patientId, isDoctor: true),
                    ),
                  ).then((_) => _syncFromCloud()),
                  style: ElevatedButton.styleFrom(backgroundColor: kPrimaryBlue),
                  icon: const Icon(CupertinoIcons.capsule_fill, size: 17),
                  label: const Text('Prescriptions'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CheckupReportsScreen(patientId: widget.patientId, isDoctor: true),
                    ),
                  ),
                  icon: const Icon(CupertinoIcons.doc_plaintext, size: 17),
                  label: const Text('Checkups'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kWarmCanvas,
      appBar: AppBar(title: Text(_isPatient ? 'Medical History' : 'Patient Clinical Info')),
      body: _error != null
          ? EmptyStateBox(icon: CupertinoIcons.lock_fill, title: 'Access restricted', subtitle: _error!, accentColor: kPrimaryBlue)
          : SafeArea(
              child: !_isPatient
                  ? _doctorOverview()
                  : ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        const Text(
                          'Keep allergies & conditions up to date. Authorized doctors read this before prescribing.',
                          style: TextStyle(color: kTextSub, fontSize: 13.5),
                        ),
                        const SizedBox(height: 14),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                MedicalHistoryFields(controllers: _ctrls, readOnly: false),
                                ElevatedButton(
                                  onPressed: _saving ? null : _save,
                                  style: ElevatedButton.styleFrom(backgroundColor: kPrimaryBlue),
                                  child: Text(_saving ? 'Saving...' : 'Save Changes'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
    );
  }
}
