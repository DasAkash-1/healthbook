////
// [create_prescription_screen.dart] doctor er multi-medicine & recommended lab test prescription composer — save er age automatic allergy check + Firestore sync wait kore
//
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/prescription_models.dart';
import '../services/clinical_sync_service.dart';
import '../services/medical_history_store.dart';
import '../services/prescription_store.dart';
import '../utils/allergy_check.dart';
import '../utils/app_colors.dart';
import '../widgets/allergy_warning_dialog.dart';
import '../widgets/app_ui.dart';

// Orange - White prescription composer with automatic allergy check
class CreatePrescriptionScreen extends StatefulWidget {
  final String patientId;
  final String doctorId;

  const CreatePrescriptionScreen({
    super.key,
    required this.patientId,
    required this.doctorId,
  });

  @override
  State<CreatePrescriptionScreen> createState() => _CreatePrescriptionScreenState();
}

class _CreatePrescriptionScreenState extends State<CreatePrescriptionScreen> {
  final List<_MedDraft> _meds = [];
  final List<_TestDraft> _tests = [];
  final List<_MedDraft> _removedMeds = [];
  final List<_TestDraft> _removedTests = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _meds.add(_MedDraft());
  }

  @override
  void dispose() {
    for (final m in [..._meds, ..._removedMeds]) {
      m.dispose();
    }
    for (final t in [..._tests, ..._removedTests]) {
      t.dispose();
    }
    super.dispose();
  }

  void _toast(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  List<AllergyWarning> _checkAllergies(List<Medication> meds) {
    try {
      final h = medicalHistoryStore.historyFor(widget.patientId, widget.doctorId);
      if (h == null) return [];
      return allergyWarningsFor(meds.map((m) => m.name), h.allergies);
    } on MedicalHistoryException {
      return [];
    }
  }

  ////
  // medicine & test validate -> patient allergy check -> prescriptionStore save -> Firestore sync wait kore
  //
  Future<void> _submit() async {
    final medsList = <Medication>[];
    for (int i = 0; i < _meds.length; i++) {
      final m = _meds[i];
      final name = m.name.text.trim();
      final dose = m.dose.text.trim();
      final remRaw = m.rem.text.trim();
      final note = m.note.text.trim();
      if (name.isEmpty && dose.isEmpty && remRaw.isEmpty && note.isEmpty) continue;
      if (name.isEmpty) return _toast('Medicine #${i + 1}: Enter medicine name.');
      if (dose.isEmpty) return _toast('Medicine #${i + 1}: Enter dose.');
      final rem = int.tryParse(remRaw);
      if (rem == null || rem < 0) return _toast('Medicine #${i + 1}: Enter valid doses left.');
      medsList.add(Medication(
        id: '',
        name: name,
        dose: dose,
        timesPerDay: m.times,
        instructions: note,
        remainingDoses: rem,
      ));
    }

    final testsList = <RecommendedTest>[];
    for (int i = 0; i < _tests.length; i++) {
      final t = _tests[i];
      final name = t.name.text.trim();
      final note = t.note.text.trim();
      if (name.isEmpty && note.isNotEmpty) return _toast('Test #${i + 1}: Enter test name.');
      if (name.isNotEmpty) {
        testsList.add(RecommendedTest(
          id: '',
          name: name,
          instructions: note,
          recommendingDoctorId: widget.doctorId,
          recommendingDoctorName: '',
          recommendedAt: DateTime.now(),
        ));
      }
    }

    if (medsList.isEmpty && testsList.isEmpty) return _toast('Add at least one medicine or test.');

    final warnings = _checkAllergies(medsList);
    if (warnings.isNotEmpty) {
      final ok = await confirmDespiteAllergies(context, warnings);
      if (!ok || !mounted) return;
    }

    setState(() => _saving = true);
    try {
      prescriptionStore.createPrescription(
        patientId: widget.patientId,
        doctorId: widget.doctorId,
        medications: medsList,
        recommendedTests: testsList,
      );
      // Firestore e save complete howa porjonto wait kore jate patient sathe sathe dekhte pay
      final syncErr = await clinicalSyncService.syncPrescriptionData(widget.patientId);
      if (!mounted) return;
      if (syncErr != null) {
        _toast(syncErr);
      } else {
        _toast('Prescription saved.');
        Navigator.pop(context);
      }
    } on PrescriptionException catch (e) {
      if (mounted) _toast(e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kWarmCanvas,
      appBar: AppBar(title: const Text('New Prescription')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            SectionHeader(
              title: 'Medications',
              actionLabel: '+ Add',
              actionColor: kPrimaryBlue,
              onAction: () => setState(() => _meds.add(_MedDraft())),
            ),
            const SizedBox(height: 8),
            for (int i = 0; i < _meds.length; i++) _medCard(i),
            const SizedBox(height: 16),
            SectionHeader(
              title: 'Recommended Tests',
              actionLabel: '+ Add',
              actionColor: kPrimaryBlue,
              onAction: () => setState(() => _tests.add(_TestDraft())),
            ),
            const SizedBox(height: 8),
            for (int i = 0; i < _tests.length; i++) _testCard(i),
            const SizedBox(height: 22),
            ElevatedButton(
              onPressed: _saving ? null : _submit,
              style: ElevatedButton.styleFrom(backgroundColor: kPrimaryBlue),
              child: Text(_saving ? 'Saving...' : 'Submit Prescription'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _medCard(int i) {
    final m = _meds[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Text('Medicine #${i + 1}', style: const TextStyle(fontWeight: FontWeight.w800, color: kLavenderText)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(CupertinoIcons.trash, color: kTextDanger, size: 19),
                    onPressed: () => setState(() => _removedMeds.add(_meds.removeAt(i))),
                  ),
                ],
              ),
              TextField(controller: m.name, decoration: const InputDecoration(labelText: 'Medicine Name')),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: TextField(controller: m.dose, decoration: const InputDecoration(labelText: 'Dose (500 mg)'))),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: m.rem, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Doses Left'))),
                ],
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                initialValue: m.times,
                decoration: const InputDecoration(labelText: 'Times Per Day'),
                items: [for (int f = 1; f <= 4; f++) DropdownMenuItem(value: f, child: Text('$f time(s) a day'))],
                onChanged: (v) => setState(() => m.times = v ?? 1),
              ),
              const SizedBox(height: 10),
              TextField(controller: m.note, decoration: const InputDecoration(labelText: 'Instructions (optional)')),
            ],
          ),
        ),
      ),
    );
  }

  Widget _testCard(int i) {
    final t = _tests[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Text('Test #${i + 1}', style: const TextStyle(fontWeight: FontWeight.w800, color: kLavenderText)),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(CupertinoIcons.trash, color: kTextDanger, size: 19),
                    onPressed: () => setState(() => _removedTests.add(_tests.removeAt(i))),
                  ),
                ],
              ),
              TextField(controller: t.name, decoration: const InputDecoration(labelText: 'Test Name (e.g. CBC)')),
              const SizedBox(height: 10),
              TextField(controller: t.note, decoration: const InputDecoration(labelText: 'Instructions (optional)')),
            ],
          ),
        ),
      ),
    );
  }
}

class _MedDraft {
  final name = TextEditingController();
  final dose = TextEditingController();
  final rem = TextEditingController();
  final note = TextEditingController();
  int times = 1;
  void dispose() {
    name.dispose();
    dose.dispose();
    rem.dispose();
    note.dispose();
  }
}

class _TestDraft {
  final name = TextEditingController();
  final note = TextEditingController();
  void dispose() {
    name.dispose();
    note.dispose();
  }
}
