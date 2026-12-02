////
// [prescription_store.dart] in-memory prescription, medication, recommended test, doctor access permission, version history ar dose log store
//
import '../models/app_models.dart';
import '../models/prescription_models.dart';
import '../utils/dose_schedule.dart';
import 'clinic_store.dart';

class PrescriptionException implements Exception {
  final String message;
  PrescriptionException(this.message);

  @override
  String toString() => message;
}

// Limits for one medication.
const int kMinTimesPerDay = 1;
const int kMaxTimesPerDay = 4;

// Pairs a medication with the prescription record that issued it.
class PrescribedMedicationEntry {
  final Medication medication;
  final String? doctorName;
  final DateTime prescribedDate;

  const PrescribedMedicationEntry({
    required this.medication,
    required this.doctorName,
    required this.prescribedDate,
  });
}

// Prescriptions, recommended tests, doctor access grants & dose logs.
// Syncs automatically to Firestore when [onChanged] is wired by ClinicalSyncService.
class PrescriptionStore {
  final ClinicStore _clinic;
  final DateTime Function() _clock;

  final Map<String, List<PrescriptionRecord>> _records = {};
  final Map<String, List<PrescriptionVersion>> _history = {};
  final Map<String, Set<String>> _access = {};
  final Map<String, List<DoseLog>> _doseLogs = {};

  int _nextMedId = 1;
  int _nextTestId = 1;
  int _nextRecordId = 1;

  // Hook invoked after any patient data mutation so ClinicalSyncService persists to Firestore.
  void Function(String patientId)? onChanged;

  PrescriptionStore(this._clinic, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  DateTime _now() => _clock();

  String _uniqueId(String prefix, int seq) =>
      '${prefix}_${DateTime.now().microsecondsSinceEpoch}_$seq';

  void _notifyChanged(String patientId) => onChanged?.call(patientId);

  // ---------- Hydration & Cache Helpers (for Firestore sync) ----------

  List<String> authorizedDoctorIdsFor(String patientId) =>
      List.unmodifiable(_access[patientId] ?? const <String>{});

  List<PrescriptionVersion> rawHistoryFor(String patientId) =>
      List.unmodifiable(_history[patientId] ?? const <PrescriptionVersion>[]);

  void hydratePatient({
    required String patientId,
    Set<String>? authorizedDoctors,
    List<PrescriptionRecord>? records,
    List<PrescriptionVersion>? history,
    List<DoseLog>? doseLogs,
  }) {
    if (authorizedDoctors != null) {
      _access[patientId] = Set<String>.from(authorizedDoctors);
    }
    if (records != null) {
      _records[patientId] = records
          .map((r) => PrescriptionRecord(
                id: r.id,
                patientId: r.patientId,
                doctorId: r.doctorId,
                doctorName: r.doctorName,
                date: r.date,
                medications: List<Medication>.from(r.medications),
                recommendedTests: List<RecommendedTest>.from(r.recommendedTests),
                isExternal: r.isExternal,
                externalFileName: r.externalFileName,
                externalFilePath: r.externalFilePath,
              ))
          .toList();
    }
    if (history != null) {
      _history[patientId] = List<PrescriptionVersion>.from(history);
    }
    if (doseLogs != null) {
      _doseLogs[patientId] = List<DoseLog>.from(doseLogs);
    }
  }

  void clearAll() {
    _records.clear();
    _history.clear();
    _access.clear();
    _doseLogs.clear();
  }

  // ---------- Access (patient) ----------

  // je doctor der sathe patient er approved appointment ache sudhu taderi access list e dekhay
  List<String> eligibleDoctorIds(String patientId) {
    return _clinic
        .appointmentsForPatient(patientId)
        .where((a) => a.status == AppointmentStatus.approved)
        .map((a) => a.doctorId)
        .toSet()
        .toList();
  }

  bool hasAccess(String patientId, String doctorId) {
    return _access[patientId]?.contains(doctorId) ?? false;
  }

  // patient approved doctor k medical records & prescription access dey
  void grantAccess(String patientId, String doctorId) {
    if (!eligibleDoctorIds(patientId).contains(doctorId)) {
      throw PrescriptionException(
        'You can only grant access to a doctor you have an approved appointment with.',
      );
    }
    _access.putIfAbsent(patientId, () => <String>{}).add(doctorId);
    _notifyChanged(patientId);
  }

  // patient booking korar somoy "Share medical records" ON rakhle doctor k age thekei access dey
  void preAuthorizeDoctor(String patientId, String doctorId) {
    if (patientId.isEmpty || doctorId.isEmpty) return;
    _access.putIfAbsent(patientId, () => <String>{}).add(doctorId);
  }

  // cloud theke access revoked pele local cache theke doctorId bad dey (Firestore write charai)
  void clearDoctorAccessLocal(String patientId, String doctorId) {
    _access[patientId]?.remove(doctorId);
  }

  // patient je kono somoy doctor er access cancel korte pare
  void revokeAccess(String patientId, String doctorId) {
    _access[patientId]?.remove(doctorId);
    _notifyChanged(patientId);
  }

  List<String> patientsGrantingAccess(String doctorId) {
    return _access.entries
        .where((e) => e.value.contains(doctorId))
        .map((e) => e.key)
        .toList();
  }

  bool canView(String patientId, String viewerId) {
    return viewerId == patientId || hasAccess(patientId, viewerId);
  }

  // ---------- Reading ----------

  List<PrescriptionRecord> recordsFor(String patientId) {
    return List.unmodifiable(_records[patientId] ?? const <PrescriptionRecord>[]);
  }

  List<Medication> medicationsFor(String patientId) {
    final recs = _records[patientId] ?? const <PrescriptionRecord>[];
    final meds = <Medication>[];
    for (final r in recs) {
      if (!r.isExternal) {
        meds.addAll(r.medications);
      }
    }
    return List.unmodifiable(meds);
  }

  List<PrescribedMedicationEntry> prescribedMedicationsFor(String patientId) {
    final recs = _records[patientId] ?? const <PrescriptionRecord>[];
    final entries = <PrescribedMedicationEntry>[];
    for (final r in recs) {
      if (!r.isExternal) {
        for (final m in r.medications) {
          entries.add(PrescribedMedicationEntry(
            medication: m,
            doctorName: r.doctorName,
            prescribedDate: r.date,
          ));
        }
      }
    }
    return List.unmodifiable(entries);
  }

  List<RecommendedTest> recommendedTestsFor(String patientId) {
    final recs = _records[patientId] ?? const <PrescriptionRecord>[];
    final tests = <RecommendedTest>[];
    for (final r in recs) {
      if (!r.isExternal) {
        tests.addAll(r.recommendedTests);
      }
    }
    return List.unmodifiable(tests);
  }

  List<PrescriptionRecord> externalPrescriptionsFor(String patientId) {
    final recs = _records[patientId] ?? const <PrescriptionRecord>[];
    return recs.where((r) => r.isExternal).toList();
  }

  List<PrescriptionRecord> doctorPrescriptionsFor(String patientId) {
    final recs = _records[patientId] ?? const <PrescriptionRecord>[];
    return recs.where((r) => !r.isExternal).toList();
  }

  List<PrescriptionVersion> historyFor(String patientId, String viewerId) {
    if (!canView(patientId, viewerId)) {
      throw PrescriptionException('You do not have access to this prescription.');
    }
    final list = _history[patientId] ?? const <PrescriptionVersion>[];
    return List.unmodifiable(list.reversed.toList());
  }

  List<DoseLog> doseLogsFor(String patientId) {
    return List.unmodifiable(_doseLogs[patientId] ?? const <DoseLog>[]);
  }

  // ---------- Doctor changes (verified, with access) ----------

  ////
  // doctor prescription edit korar age verify kore: (1) doctor verified kina, (2) patient access dise kina
  //
  void _requireDoctorEditAccess(String patientId, String doctorId) {
    if (!_clinic.isVerified(doctorId)) {
      throw PrescriptionException('Only verified doctors can change prescriptions.');
    }
    if (!hasAccess(patientId, doctorId)) {
      throw PrescriptionException('This patient has not granted you access.');
    }
  }

  void _recordVersion(String patientId, String doctorId, String summary) {
    final versions = _history.putIfAbsent(patientId, () => <PrescriptionVersion>[]);
    versions.add(
      PrescriptionVersion(
        number: versions.length + 1,
        at: _now(),
        byName: _clinic.doctorById(doctorId)?.name ?? 'Doctor',
        summary: summary,
      ),
    );
  }

  void _validateMedication(Medication m) {
    if (m.name.trim().isEmpty) {
      throw PrescriptionException('Enter the medicine name.');
    }
    if (m.dose.trim().isEmpty) {
      throw PrescriptionException('Enter the dose.');
    }
    if (m.timesPerDay < kMinTimesPerDay || m.timesPerDay > kMaxTimesPerDay) {
      throw PrescriptionException(
        'Times per day must be between $kMinTimesPerDay and $kMaxTimesPerDay.',
      );
    }
    if (m.remainingDoses < 0) {
      throw PrescriptionException('Doses left cannot be negative.');
    }
  }

  void _validateRecommendedTest(RecommendedTest t) {
    if (t.name.trim().isEmpty) {
      throw PrescriptionException('Enter the test name.');
    }
  }

  ////
  // doctor ek sathe multiple medicine + recommended lab test diye notun prescription banay ar version log kore
  //
  PrescriptionRecord createPrescription({
    required String patientId,
    required String doctorId,
    required List<Medication> medications,
    required List<RecommendedTest> recommendedTests,
  }) {
    _requireDoctorEditAccess(patientId, doctorId);
    if (medications.isEmpty && recommendedTests.isEmpty) {
      throw PrescriptionException(
        'A prescription must contain at least one medication or recommended test.',
      );
    }
    for (final m in medications) {
      _validateMedication(m);
    }
    for (final t in recommendedTests) {
      _validateRecommendedTest(t);
    }

    final doctorName = _clinic.doctorById(doctorId)?.name ?? 'Doctor';
    final now = _now();

    final processedMeds = medications
        .map((m) => Medication(
              id: m.id.isEmpty ? _uniqueId('med', _nextMedId++) : m.id,
              name: m.name.trim(),
              dose: m.dose.trim(),
              timesPerDay: m.timesPerDay,
              instructions: m.instructions.trim(),
              remainingDoses: m.remainingDoses,
            ))
        .toList();

    final processedTests = recommendedTests
        .map((t) => RecommendedTest(
              id: t.id.isEmpty ? _uniqueId('test', _nextTestId++) : t.id,
              name: t.name.trim(),
              instructions: t.instructions.trim(),
              status: 'Pending',
              recommendingDoctorId: doctorId,
              recommendingDoctorName: doctorName,
              recommendedAt: now,
            ))
        .toList();

    final record = PrescriptionRecord(
      id: _uniqueId('rec', _nextRecordId++),
      patientId: patientId,
      doctorId: doctorId,
      doctorName: doctorName,
      date: now,
      medications: processedMeds,
      recommendedTests: processedTests,
      isExternal: false,
    );

    _records.putIfAbsent(patientId, () => <PrescriptionRecord>[]).add(record);

    final summaryParts = <String>[];
    if (processedMeds.isNotEmpty) {
      summaryParts.add('${processedMeds.length} medicine(s)');
    }
    if (processedTests.isNotEmpty) {
      summaryParts.add('${processedTests.length} recommended test(s)');
    }
    _recordVersion(patientId, doctorId, 'Prescribed: ${summaryParts.join(', ')}');
    _notifyChanged(patientId);

    return record;
  }

  Medication addMedication({
    required String patientId,
    required String doctorId,
    required String name,
    required String dose,
    required int timesPerDay,
    String instructions = '',
    required int remainingDoses,
  }) {
    final med = Medication(
      id: _uniqueId('med', _nextMedId++),
      name: name.trim(),
      dose: dose.trim(),
      timesPerDay: timesPerDay,
      instructions: instructions.trim(),
      remainingDoses: remainingDoses,
    );
    createPrescription(
      patientId: patientId,
      doctorId: doctorId,
      medications: [med],
      recommendedTests: [],
    );
    return med;
  }

  // existing medicine er name/dose/frequency/remainingDoses update kore ar change history te log kore
  void updateMedication({
    required String patientId,
    required String doctorId,
    required Medication updated,
  }) {
    _requireDoctorEditAccess(patientId, doctorId);
    _validateMedication(updated);
    final recs = _records[patientId];
    if (recs == null) {
      throw PrescriptionException('Medication not found.');
    }

    final cleaned = Medication(
      id: updated.id,
      name: updated.name.trim(),
      dose: updated.dose.trim(),
      timesPerDay: updated.timesPerDay,
      instructions: updated.instructions.trim(),
      remainingDoses: updated.remainingDoses,
    );

    bool found = false;
    for (final r in recs) {
      final index = r.medications.indexWhere((m) => m.id == cleaned.id);
      if (index != -1) {
        r.medications[index] = cleaned;
        found = true;
        break;
      }
    }
    if (!found) {
      throw PrescriptionException('Medication not found.');
    }
    _recordVersion(patientId, doctorId, 'Updated medication ${cleaned.name}');
    _notifyChanged(patientId);
  }

  // medicine delete kore ar audit history te "Removed ..." entry add kore
  void removeMedication({
    required String patientId,
    required String doctorId,
    required String medicationId,
  }) {
    _requireDoctorEditAccess(patientId, doctorId);
    final recs = _records[patientId];
    if (recs == null) {
      throw PrescriptionException('Medication not found.');
    }

    for (final r in recs) {
      final index = r.medications.indexWhere((m) => m.id == medicationId);
      if (index != -1) {
        final removed = r.medications.removeAt(index);
        _recordVersion(patientId, doctorId, 'Removed ${removed.name}');
        _notifyChanged(patientId);
        return;
      }
    }
    throw PrescriptionException('Medication not found.');
  }

  // ---------- Patient Uploads (External Prescriptions & Test Results) ----------

  PrescriptionRecord uploadExternalPrescription({
    required String patientId,
    required String fileName,
    required String filePath,
  }) {
    if (fileName.trim().isEmpty) {
      throw PrescriptionException('Invalid file name.');
    }
    final record = PrescriptionRecord(
      id: _uniqueId('ext', _nextRecordId++),
      patientId: patientId,
      date: _now(),
      isExternal: true,
      externalFileName: fileName.trim(),
      externalFilePath: filePath.trim(),
    );
    _records.putIfAbsent(patientId, () => <PrescriptionRecord>[]).add(record);
    _notifyChanged(patientId);
    return record;
  }

  void removeExternalPrescription({
    required String patientId,
    required String recordId,
  }) {
    final list = _records[patientId];
    if (list == null) return;
    list.removeWhere((r) => r.id == recordId && r.isExternal);
    _notifyChanged(patientId);
  }

  void uploadTestResult({
    required String patientId,
    required String testId,
    required String fileName,
    required String filePath,
  }) {
    final recs = _records[patientId];
    if (recs == null) {
      throw PrescriptionException('Prescription record not found.');
    }

    bool updated = false;
    for (final r in recs) {
      final tIndex = r.recommendedTests.indexWhere((t) => t.id == testId);
      if (tIndex != -1) {
        final test = r.recommendedTests[tIndex];
        r.recommendedTests[tIndex] = test.copyWith(
          status: 'Result Uploaded',
          uploadedFileName: fileName.trim(),
          uploadedFilePath: filePath.trim(),
          uploadedAt: _now(),
        );
        updated = true;
        break;
      }
    }
    if (!updated) {
      throw PrescriptionException('Recommended test not found.');
    }
    _notifyChanged(patientId);
  }

  // ---------- Dose logging (patient) ----------

  void logDose({
    required String patientId,
    required String medicationId,
    required bool taken,
    DateTime? scheduledFor,
  }) {
    final recs = _records[patientId] ?? [];
    bool found = false;
    for (final r in recs) {
      final mIndex = r.medications.indexWhere((m) => m.id == medicationId);
      if (mIndex != -1) {
        final current = r.medications[mIndex];
        if (taken) {
          if (current.remainingDoses <= 0) {
            throw PrescriptionException('No doses left to take.');
          }
          r.medications[mIndex] = current.copyWith(
            remainingDoses: current.remainingDoses - 1,
          );
        }
        found = true;
        break;
      }
    }

    if (!found) {
      throw PrescriptionException('Medication not found.');
    }

    _doseLogs.putIfAbsent(patientId, () => <DoseLog>[]).add(
          DoseLog(
            medicationId: medicationId,
            at: _now(),
            taken: taken,
            scheduledFor: scheduledFor,
          ),
        );
    _notifyChanged(patientId);
  }

  bool _isSlotLogged(String patientId, String medicationId, DateTime slot) {
    final logs = _doseLogs[patientId] ?? const <DoseLog>[];
    return logs.any((l) => l.medicationId == medicationId && l.scheduledFor == slot);
  }

  ////
  // due time window er moddhe patient dose Taken/Skipped mark korle log save kore ar remainingDoses komay
  //
  void logDoseForSlot({
    required String patientId,
    required String medicationId,
    required DateTime slot,
    required bool taken,
  }) {
    if (_isSlotLogged(patientId, medicationId, slot)) {
      throw PrescriptionException('This dose was already recorded.');
    }
    final now = _now();
    if (now.isBefore(slot.subtract(kDoseEarlyWindow)) ||
        now.isAfter(slot.add(kDoseGracePeriod))) {
      throw PrescriptionException('This dose is not due right now.');
    }
    logDose(
      patientId: patientId,
      medicationId: medicationId,
      taken: taken,
      scheduledFor: slot,
    );
  }

  // bhul kore Taken/Skipped chaple 5 minute undo window er moddhe undo kore dose ferot dey
  void undoDoseForSlot({
    required String patientId,
    required String medicationId,
    required DateTime slot,
  }) {
    final logs = _doseLogs[patientId];
    final index = logs == null
        ? -1
        : logs.indexWhere((l) => l.medicationId == medicationId && l.scheduledFor == slot);
    if (logs == null || index == -1) {
      throw PrescriptionException('That dose was not recorded.');
    }

    final log = logs[index];
    if (_now().difference(log.at) > kDoseUndoWindow) {
      throw PrescriptionException('It is too late to undo this dose.');
    }

    if (log.taken) {
      final recs = _records[patientId] ?? [];
      for (final r in recs) {
        final mIndex = r.medications.indexWhere((m) => m.id == medicationId);
        if (mIndex != -1) {
          final current = r.medications[mIndex];
          r.medications[mIndex] = current.copyWith(
            remainingDoses: current.remainingDoses + 1,
          );
          break;
        }
      }
    }
    logs.removeAt(index);
    _notifyChanged(patientId);
  }

  Map<String, Set<DateTime>> loggedSlotsFor(String patientId) {
    final result = <String, Set<DateTime>>{};
    for (final log in _doseLogs[patientId] ?? const <DoseLog>[]) {
      final slot = log.scheduledFor;
      if (slot == null) continue;
      result.putIfAbsent(log.medicationId, () => <DateTime>{}).add(slot);
    }
    return result;
  }
}

final PrescriptionStore prescriptionStore = PrescriptionStore(clinicStore);
