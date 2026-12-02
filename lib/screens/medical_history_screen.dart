import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/clinical_sync_service.dart';
import '../services/medical_history_store.dart';
import '../utils/app_colors.dart';
import '../widgets/app_ui.dart';
import '../widgets/medical_history_form.dart';

// Orange - White medical history screen (patient edits, doctor reads)
class MedicalHistoryScreen extends StatefulWidget {
  final String patientId;
  const MedicalHistoryScreen({super.key, required this.patientId});

  @override
  State<MedicalHistoryScreen> createState() => _MedicalHistoryScreenState();
}

class _MedicalHistoryScreenState extends State<MedicalHistoryScreen> {
  final _ctrls = MedicalHistoryControllers();
  String? _error;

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

  void _save() {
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Medical history saved.')),
      );
    } on MedicalHistoryException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kWarmCanvas,
      appBar: AppBar(title: const Text('Medical History')),
      body: _error != null
          ? EmptyStateBox(icon: CupertinoIcons.lock_fill, title: 'Access restricted', subtitle: _error!, accentColor: kPrimaryBlue)
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    _isPatient
                        ? 'Keep allergies & conditions up to date. Authorized doctors read this before prescribing.'
                        : 'Read-only medical history shared by the patient.',
                    style: const TextStyle(color: kTextSub, fontSize: 13.5),
                  ),
                  const SizedBox(height: 14),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          MedicalHistoryFields(controllers: _ctrls, readOnly: !_isPatient),
                          if (_isPatient)
                            ElevatedButton(
                              onPressed: _save,
                              style: ElevatedButton.styleFrom(backgroundColor: kPrimaryBlue),
                              child: const Text('Save Changes'),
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
