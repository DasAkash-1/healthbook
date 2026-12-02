////
// [medication_form_screen.dart] single medication add ba edit korar form (name, dose, times/day, doses left, instructions) + allergy check + cloud sync
//
import 'package:flutter/material.dart';

import '../models/prescription_models.dart';
import '../services/clinical_sync_service.dart';
import '../services/medical_history_store.dart';
import '../services/prescription_store.dart';
import '../utils/allergy_check.dart';
import '../utils/app_colors.dart';
import '../widgets/allergy_warning_dialog.dart';

// Orange - White medication add/edit form
class MedicationFormScreen extends StatefulWidget {
  final String patientId;
  final String doctorId;
  final Medication? existing;

  const MedicationFormScreen({
    super.key,
    required this.patientId,
    required this.doctorId,
    this.existing,
  });

  @override
  State<MedicationFormScreen> createState() => _MedicationFormScreenState();
}

class _MedicationFormScreenState extends State<MedicationFormScreen> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _dose = TextEditingController(text: widget.existing?.dose ?? '');
  late final _note = TextEditingController(text: widget.existing?.instructions ?? '');
  late final _rem = TextEditingController(
    text: widget.existing != null ? '${widget.existing!.remainingDoses}' : '',
  );
  late int _times = widget.existing?.timesPerDay ?? 1;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _dose.dispose();
    _note.dispose();
    _rem.dispose();
    super.dispose();
  }

  ////
  // single medicine add/edit -> allergy conflict check -> Firestore sync complete hole pop kore
  //
  Future<void> _save() async {
    final rem = int.tryParse(_rem.text.trim());
    if (rem == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter the number of doses left.')),
      );
      return;
    }

    final existing = widget.existing;
    if (existing == null || existing.name != _name.text.trim()) {
      try {
        final h = medicalHistoryStore.historyFor(widget.patientId, widget.doctorId);
        final warnings = h == null ? <AllergyWarning>[] : allergyWarningsFor([_name.text.trim()], h.allergies);
        if (warnings.isNotEmpty) {
          final ok = await confirmDespiteAllergies(context, warnings);
          if (!ok || !mounted) return;
        }
      } on MedicalHistoryException {
        // ignore
      }
    }

    setState(() => _saving = true);
    try {
      if (existing == null) {
        prescriptionStore.addMedication(
          patientId: widget.patientId,
          doctorId: widget.doctorId,
          name: _name.text,
          dose: _dose.text,
          timesPerDay: _times,
          instructions: _note.text,
          remainingDoses: rem,
        );
      } else {
        prescriptionStore.updateMedication(
          patientId: widget.patientId,
          doctorId: widget.doctorId,
          updated: Medication(
            id: existing.id,
            name: _name.text.trim(),
            dose: _dose.text.trim(),
            timesPerDay: _times,
            instructions: _note.text.trim(),
            remainingDoses: rem,
          ),
        );
      }
      final syncErr = await clinicalSyncService.syncPrescriptionData(widget.patientId);
      if (!mounted) return;
      if (syncErr != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(syncErr)));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(existing == null ? 'Medication added.' : 'Medication updated.')),
        );
        Navigator.pop(context);
      }
    } on PrescriptionException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return Scaffold(
      backgroundColor: kWarmCanvas,
      appBar: AppBar(title: Text(isEdit ? 'Edit Medication' : 'Add Medication')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(controller: _name, decoration: const InputDecoration(labelText: 'Medicine Name')),
                    const SizedBox(height: 12),
                    TextField(controller: _dose, decoration: const InputDecoration(labelText: 'Dose (e.g. 500 mg)')),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      initialValue: _times,
                      decoration: const InputDecoration(labelText: 'Times Per Day'),
                      items: [for (int f = 1; f <= 4; f++) DropdownMenuItem(value: f, child: Text('$f time(s) a day'))],
                      onChanged: (v) => setState(() => _times = v ?? 1),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _rem,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Doses Left', hintText: 'e.g. 30'),
                    ),
                    const SizedBox(height: 12),
                    TextField(controller: _note, maxLines: 2, decoration: const InputDecoration(labelText: 'Instructions (optional)')),
                    const SizedBox(height: 18),
                    ElevatedButton(
                      onPressed: _saving ? null : _save,
                      style: ElevatedButton.styleFrom(backgroundColor: kPrimaryBlue),
                      child: Text(_saving ? 'Saving...' : (isEdit ? 'Save Changes' : 'Add Medication')),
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
