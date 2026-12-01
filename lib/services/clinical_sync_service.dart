import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../models/app_models.dart';
import '../models/checkup_report.dart';
import '../models/medical_history.dart';
import '../models/prescription_models.dart';
import 'auth_service.dart';
import 'checkup_report_store.dart';
import 'medical_history_store.dart';
import 'prescription_store.dart';
import 'reminder_schedule_store.dart';

// Unified Firestore persistence service for all patient clinical data:
//   Collection: patient_records/{patientId}
//   Fields:
//     - patientId, patientName
//     - authorizedDoctors (List<String>) -> powers Firestore security rules & doctor shared-patient queries
//     - medicalHistory (Map)             -> also mirrored to users/{patientId}.medicalHistory
//     - prescriptions (List<Map>)        -> doctor prescriptions, medications, recommended tests & external PDFs
//     - prescriptionHistory (List<Map>)  -> version audit log
//     - doseLogs (List<Map>)             -> patient taken/skipped dose logs with scheduledFor
//     - checkupReports (List<Map>)       -> doctor-authored checkup reports
//     - reminderTimes (Map<String, List<int>>) -> patient custom daily reminder schedules
class ClinicalSyncService {
  static const String _collection = 'patient_records';

  bool _hooksInitialized = false;
  final Map<String, String> _patientNames = {};

  bool get _canUseFirestore => !kUseDemoMode && Firebase.apps.isNotEmpty;
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  String? patientNameFor(String patientId) => _patientNames[patientId];

  // Binds automatic Firestore persistence hooks onto the app-wide singletons.
  void initHooks() {
    if (_hooksInitialized) return;
    _hooksInitialized = true;

    prescriptionStore.onChanged = (patientId) {
      syncPrescriptionData(patientId);
    };
    medicalHistoryStore.onChanged = (patientId) {
      syncMedicalHistory(patientId);
    };
    checkupReportStore.onChanged = (patientId) {
      syncCheckupReports(patientId);
    };
    reminderScheduleStore.onChanged = () {
      final user = authService.currentUser;
      if (user != null && user.role == UserRole.patient) {
        syncReminderTimes(user.id);
      }
    };
  }

  // ---------- Serialization Helpers ----------

  static DateTime _parseDate(dynamic value, {DateTime? fallback}) {
    if (value is Timestamp) return value.toDate();
    if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed;
    }
    return fallback ?? DateTime.now();
  }

  static DateTime? _parseNullableDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  static Map<String, dynamic> medicalHistoryToMap(MedicalHistory h) => {
        'allergies': h.allergies,
        'conditions': h.conditions,
        'surgeries': h.surgeries,
        'currentMedicines': h.currentMedicines,
        'bloodGroup': h.bloodGroup,
        'emergencyContactName': h.emergencyContactName,
        'emergencyContactRelationship': h.emergencyContactRelationship,
        'emergencyContactPhone': h.emergencyContactPhone,
        'heightCm': h.heightCm,
        'weightKg': h.weightKg,
        'updatedAt': Timestamp.fromDate(h.updatedAt),
      };

  static MedicalHistory? medicalHistoryFromMap(Map<String, dynamic>? m) {
    if (m == null) return null;
    final allergies = (m['allergies'] as String? ?? '').trim();
    if (allergies.isEmpty) return null;
    return MedicalHistory(
      allergies: allergies,
      conditions: m['conditions'] as String? ?? '',
      surgeries: m['surgeries'] as String? ?? '',
      currentMedicines: m['currentMedicines'] as String? ?? '',
      bloodGroup: m['bloodGroup'] as String? ?? '',
      emergencyContactName: m['emergencyContactName'] as String? ?? '',
      emergencyContactRelationship: m['emergencyContactRelationship'] as String? ?? '',
      emergencyContactPhone: m['emergencyContactPhone'] as String? ?? '',
      heightCm: (m['heightCm'] as num?)?.toDouble(),
      weightKg: (m['weightKg'] as num?)?.toDouble(),
      updatedAt: _parseDate(m['updatedAt']),
    );
  }

  static Map<String, dynamic> _medicationToMap(Medication m) => {
        'id': m.id,
        'name': m.name,
        'dose': m.dose,
        'timesPerDay': m.timesPerDay,
        'instructions': m.instructions,
        'remainingDoses': m.remainingDoses,
      };

  static Medication _medicationFromMap(Map<String, dynamic> m) => Medication(
        id: m['id'] as String? ?? '',
        name: m['name'] as String? ?? '',
        dose: m['dose'] as String? ?? '',
        timesPerDay: (m['timesPerDay'] as num?)?.toInt() ?? 1,
        instructions: m['instructions'] as String? ?? '',
        remainingDoses: (m['remainingDoses'] as num?)?.toInt() ?? 0,
      );

  static Map<String, dynamic> _testToMap(RecommendedTest t) => {
        'id': t.id,
        'name': t.name,
        'instructions': t.instructions,
        'status': t.status,
        'uploadedFilePath': t.uploadedFilePath,
        'uploadedFileName': t.uploadedFileName,
        'uploadedAt': t.uploadedAt != null ? Timestamp.fromDate(t.uploadedAt!) : null,
        'recommendingDoctorId': t.recommendingDoctorId,
        'recommendingDoctorName': t.recommendingDoctorName,
        'recommendedAt': Timestamp.fromDate(t.recommendedAt),
      };

  static RecommendedTest _testFromMap(Map<String, dynamic> m) => RecommendedTest(
        id: m['id'] as String? ?? '',
        name: m['name'] as String? ?? '',
        instructions: m['instructions'] as String? ?? '',
        status: m['status'] as String? ?? 'Pending',
        uploadedFilePath: m['uploadedFilePath'] as String?,
        uploadedFileName: m['uploadedFileName'] as String?,
        uploadedAt: _parseNullableDate(m['uploadedAt']),
        recommendingDoctorId: m['recommendingDoctorId'] as String? ?? '',
        recommendingDoctorName: m['recommendingDoctorName'] as String? ?? 'Doctor',
        recommendedAt: _parseDate(m['recommendedAt']),
      );

  static Map<String, dynamic> _recordToMap(PrescriptionRecord r) => {
        'id': r.id,
        'patientId': r.patientId,
        'doctorId': r.doctorId,
        'doctorName': r.doctorName,
        'date': Timestamp.fromDate(r.date),
        'medications': r.medications.map(_medicationToMap).toList(),
        'recommendedTests': r.recommendedTests.map(_testToMap).toList(),
        'isExternal': r.isExternal,
        'externalFileName': r.externalFileName,
        'externalFilePath': r.externalFilePath,
      };

  static PrescriptionRecord _recordFromMap(
    Map<String, dynamic> m,
    String fallbackPatientId,
  ) =>
      PrescriptionRecord(
        id: m['id'] as String? ?? '',
        patientId: m['patientId'] as String? ?? fallbackPatientId,
        doctorId: m['doctorId'] as String?,
        doctorName: m['doctorName'] as String?,
        date: _parseDate(m['date']),
        medications: (m['medications'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(_medicationFromMap)
            .toList(),
        recommendedTests: (m['recommendedTests'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(_testFromMap)
            .toList(),
        isExternal: m['isExternal'] as bool? ?? false,
        externalFileName: m['externalFileName'] as String?,
        externalFilePath: m['externalFilePath'] as String?,
      );

  static Map<String, dynamic> _versionToMap(PrescriptionVersion v) => {
        'number': v.number,
        'at': Timestamp.fromDate(v.at),
        'byName': v.byName,
        'summary': v.summary,
      };

  static PrescriptionVersion _versionFromMap(Map<String, dynamic> m) =>
      PrescriptionVersion(
        number: (m['number'] as num?)?.toInt() ?? 1,
        at: _parseDate(m['at']),
        byName: m['byName'] as String? ?? 'Doctor',
        summary: m['summary'] as String? ?? '',
      );

  static Map<String, dynamic> _doseLogToMap(DoseLog d) => {
        'medicationId': d.medicationId,
        'at': Timestamp.fromDate(d.at),
        'taken': d.taken,
        'scheduledFor': d.scheduledFor != null ? Timestamp.fromDate(d.scheduledFor!) : null,
      };

  static DoseLog _doseLogFromMap(Map<String, dynamic> m) => DoseLog(
        medicationId: m['medicationId'] as String? ?? '',
        at: _parseDate(m['at']),
        taken: m['taken'] as bool? ?? false,
        scheduledFor: _parseNullableDate(m['scheduledFor']),
      );

  static Map<String, dynamic> _reportToMap(CheckupReport r) => {
        'id': r.id,
        'patientId': r.patientId,
        'doctorId': r.doctorId,
        'doctorName': r.doctorName,
        'specialty': r.specialty,
        'createdAt': Timestamp.fromDate(r.createdAt),
        'bloodPressure': r.bloodPressure,
        'heartRateBpm': r.heartRateBpm,
        'temperatureC': r.temperatureC,
        'weightKg': r.weightKg,
        'chiefComplaintOrDiagnosis': r.chiefComplaintOrDiagnosis,
        'clinicalNotes': r.clinicalNotes,
        'followUpAdvice': r.followUpAdvice,
      };

  static CheckupReport _reportFromMap(
    Map<String, dynamic> m,
    String fallbackPatientId,
  ) =>
      CheckupReport(
        id: m['id'] as String? ?? '',
        patientId: m['patientId'] as String? ?? fallbackPatientId,
        doctorId: m['doctorId'] as String? ?? '',
        doctorName: m['doctorName'] as String? ?? 'Doctor',
        specialty: m['specialty'] as String? ?? 'General Practice',
        createdAt: _parseDate(m['createdAt']),
        bloodPressure: m['bloodPressure'] as String? ?? '',
        heartRateBpm: (m['heartRateBpm'] as num?)?.toInt(),
        temperatureC: (m['temperatureC'] as num?)?.toDouble(),
        weightKg: (m['weightKg'] as num?)?.toDouble(),
        chiefComplaintOrDiagnosis: m['chiefComplaintOrDiagnosis'] as String? ?? '',
        clinicalNotes: m['clinicalNotes'] as String? ?? '',
        followUpAdvice: m['followUpAdvice'] as String? ?? '',
      );

  static Map<String, List<int>> _reminderTimesToMap(Map<int, List<int>> raw) => {
        for (final entry in raw.entries) '${entry.key}': List<int>.from(entry.value),
      };

  static Map<int, List<int>> _reminderTimesFromMap(Map<String, dynamic>? raw) {
    if (raw == null) return const {};
    final out = <int, List<int>>{};
    for (final entry in raw.entries) {
      final freq = int.tryParse(entry.key);
      if (freq == null || freq < 1 || freq > 4) continue;
      final list = (entry.value as List<dynamic>? ?? const [])
          .whereType<num>()
          .map((n) => n.toInt())
          .toList();
      if (list.length == freq) out[freq] = list;
    }
    return out;
  }

  // ---------- Firestore Writes ----------

  Map<String, dynamic> _identityFields(String patientId) {
    final current = authService.currentUser;
    final name = (current != null && current.id == patientId && current.name.trim().isNotEmpty)
        ? current.name.trim()
        : _patientNames[patientId];
    return {
      'patientId': patientId,
      if (name != null && name.isNotEmpty) 'patientName': name,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  Future<void> syncMedicalHistory(String patientId) async {
    if (!_canUseFirestore || patientId.isEmpty) return;
    final history = medicalHistoryStore.rawHistoryFor(patientId);
    if (history == null) return;

    final map = medicalHistoryToMap(history);
    try {
      await _db.collection(_collection).doc(patientId).set({
        ..._identityFields(patientId),
        'medicalHistory': map,
      }, SetOptions(merge: true));

      // Mirror onto users/{patientId} when the patient edits their own profile/BMI
      final current = authService.currentUser;
      if (current != null && current.id == patientId) {
        await _db.collection('users').doc(patientId).set({
          'medicalHistory': map,
        }, SetOptions(merge: true));
      }
    } catch (e) {
      debugPrint('medical history sync hoyni ($patientId): $e');
    }
  }

  Future<void> syncPrescriptionData(String patientId) async {
    if (!_canUseFirestore || patientId.isEmpty) return;
    try {
      await _db.collection(_collection).doc(patientId).set({
        ..._identityFields(patientId),
        'authorizedDoctors': prescriptionStore.authorizedDoctorIdsFor(patientId),
        'prescriptions':
            prescriptionStore.recordsFor(patientId).map(_recordToMap).toList(),
        'prescriptionHistory':
            prescriptionStore.rawHistoryFor(patientId).map(_versionToMap).toList(),
        'doseLogs':
            prescriptionStore.doseLogsFor(patientId).map(_doseLogToMap).toList(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('prescription sync hoyni ($patientId): $e');
    }
  }

  Future<void> syncCheckupReports(String patientId) async {
    if (!_canUseFirestore || patientId.isEmpty) return;
    try {
      await _db.collection(_collection).doc(patientId).set({
        ..._identityFields(patientId),
        'checkupReports':
            checkupReportStore.rawReportsFor(patientId).map(_reportToMap).toList(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('checkup reports sync hoyni ($patientId): $e');
    }
  }

  Future<void> syncReminderTimes(String patientId) async {
    if (!_canUseFirestore || patientId.isEmpty) return;
    try {
      await _db.collection(_collection).doc(patientId).set({
        ..._identityFields(patientId),
        'reminderTimes': _reminderTimesToMap(reminderScheduleStore.customTimesMap),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('reminder times sync hoyni ($patientId): $e');
    }
  }

  // ---------- Firestore Reads & Hydration ----------

  void _hydrateFromDoc(
    String patientId,
    Map<String, dynamic> data, {
    required bool loadReminders,
  }) {
    final pName = (data['patientName'] as String? ?? '').trim();
    if (pName.isNotEmpty) {
      _patientNames[patientId] = pName;
    }

    final authorized = (data['authorizedDoctors'] as List<dynamic>? ?? const [])
        .map((e) => '$e')
        .where((e) => e.isNotEmpty)
        .toSet();

    final records = (data['prescriptions'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map((m) => _recordFromMap(m, patientId))
        .toList();

    final history = (data['prescriptionHistory'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(_versionFromMap)
        .toList();

    final doseLogs = (data['doseLogs'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(_doseLogFromMap)
        .toList();

    prescriptionStore.hydratePatient(
      patientId: patientId,
      authorizedDoctors: authorized,
      records: records,
      history: history,
      doseLogs: doseLogs,
    );

    final medHistory =
        medicalHistoryFromMap(data['medicalHistory'] as Map<String, dynamic>?);
    if (medHistory != null) {
      medicalHistoryStore.hydratePatient(patientId, medHistory);
    }

    final reports = (data['checkupReports'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map((m) => _reportFromMap(m, patientId))
        .toList();
    checkupReportStore.hydratePatient(patientId, reports);

    if (loadReminders) {
      final times =
          _reminderTimesFromMap(data['reminderTimes'] as Map<String, dynamic>?);
      reminderScheduleStore.hydrate(times);
    }
  }

  // Loads all clinical data for the logged-in patient.
  // Backfills patient_records/{patientId} cleanly if an older account only stored medicalHistory in users/{uid}.
  Future<void> loadForPatient(
    String patientId, {
    String? patientName,
    MedicalHistory? fallbackUserHistory,
  }) async {
    initHooks();
    if (patientName != null && patientName.trim().isNotEmpty) {
      _patientNames[patientId] = patientName.trim();
    }
    if (!_canUseFirestore || patientId.isEmpty) return;

    try {
      final snap = await _db.collection(_collection).doc(patientId).get();
      final data = snap.data();
      if (data != null) {
        _hydrateFromDoc(patientId, data, loadReminders: true);
      }

      // If patient_records had no medicalHistory yet, seed from users/{uid} and backfill once.
      if (medicalHistoryStore.rawHistoryFor(patientId) == null &&
          fallbackUserHistory != null) {
        medicalHistoryStore.hydratePatient(patientId, fallbackUserHistory);
        await syncMedicalHistory(patientId);
      }
    } catch (e) {
      debugPrint('patient clinical record load hoyni ($patientId): $e');
    }
  }

  // Loads clinical records for every patient who has granted [doctorId] access.
  Future<void> loadForDoctor(String doctorId) async {
    initHooks();
    if (!_canUseFirestore || doctorId.isEmpty) return;
    try {
      final snap = await _db
          .collection(_collection)
          .where('authorizedDoctors', arrayContains: doctorId)
          .get();

      for (final doc in snap.docs) {
        _hydrateFromDoc(doc.id, doc.data(), loadReminders: false);
      }
    } catch (e) {
      debugPrint('doctor shared records load hoyni ($doctorId): $e');
    }
  }

  // Refreshes a single patient's clinical record (safe for both the patient and an authorized doctor).
  Future<void> refreshPatient(String patientId) async {
    initHooks();
    if (!_canUseFirestore || patientId.isEmpty) return;
    final current = authService.currentUser;
    final isSelf = current != null && current.id == patientId;
    try {
      final snap = await _db.collection(_collection).doc(patientId).get();
      final data = snap.data();
      if (data != null) {
        _hydrateFromDoc(patientId, data, loadReminders: isSelf);
      }
    } catch (e) {
      debugPrint('patient record refresh hoyni ($patientId): $e');
    }
  }

  void clearLiveCache() {
    if (kUseDemoMode) return;
    _patientNames.clear();
    prescriptionStore.clearAll();
    medicalHistoryStore.clearAll();
    checkupReportStore.clearAll();
    reminderScheduleStore.clearAll();
  }
}

final ClinicalSyncService clinicalSyncService = ClinicalSyncService();
