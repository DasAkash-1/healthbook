////
// [clinical_sync_service.dart] patient er sob clinical data (history, prescription, dose log, checkup report, authorizedDoctors) Firestore `patient_records/{uid}` e sync kore
//
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../models/app_models.dart';
import '../models/checkup_report.dart';
import '../models/medical_history.dart';
import '../models/prescription_models.dart';
import 'auth_service.dart';
import 'checkup_report_store.dart';
import 'clinic_store.dart';
import 'medical_history_store.dart';
import 'prescription_store.dart';
import 'reminder_schedule_store.dart';

// patient er sob clinical data (BMI, history, prescription, dose, report, access)
// Firestore er `patient_records/{patientId}` doc e sync kore rakhe
class ClinicalSyncService {
  static const _col = 'patient_records';
  bool _ready = false;
  final Map<String, String> _names = {};
  final Map<String, String> _photos = {}; // patientId -> profile photo URI/path

  bool get _canSync => !kUseDemoMode && Firebase.apps.isNotEmpty;
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  String? patientNameFor(String patientId) => _names[patientId];

  // patient er saved photo khuje dey, na thakle appointment er fallback photo use kore
  String? patientPhotoFor(String patientId, {String? fallback}) {
    final cached = _photos[patientId]?.trim();
    if (cached != null && cached.isNotEmpty) return cached;
    final fb = fallback?.trim();
    return (fb != null && fb.isNotEmpty) ? fb : null;
  }

  // memory cache e patient er name/photo rakhe (demo mode + instant UI update er jonno)
  void cachePatientMeta(String pid, {String? name, String? photoPath}) {
    if (pid.isEmpty) return;
    if (name?.trim().isNotEmpty == true) _names[pid] = name!.trim();
    if (photoPath?.trim().isNotEmpty == true) _photos[pid] = photoPath!.trim();
  }

  // patient profile photo ba name update korle patient_records e sync kore
  Future<void> syncPatientMeta(String pid, {String? name, String? photoPath}) async {
    cachePatientMeta(pid, name: name, photoPath: photoPath);
    if (!_canSync || pid.isEmpty) return;
    await _merge(pid, {
      if (name?.trim().isNotEmpty == true) 'patientName': name!.trim(),
      if (photoPath?.trim().isNotEmpty == true) 'patientPhotoPath': photoPath!.trim(),
    });
  }

  // store gula te change holei auto Firestore e save korar hook set kore
  void initHooks() {
    if (_ready) return;
    _ready = true;
    prescriptionStore.onChanged = syncPrescriptionData;
    medicalHistoryStore.onChanged = syncMedicalHistory;
    checkupReportStore.onChanged = syncCheckupReports;
    reminderScheduleStore.onChanged = () {
      final u = authService.currentUser;
      if (u != null && u.role == UserRole.patient) syncReminderTimes(u.id);
    };
  }

  // ---------- Date & Model Map Converters ----------

  static DateTime _dt(dynamic v) =>
      v is Timestamp ? v.toDate() : (v is String ? DateTime.tryParse(v) : null) ?? DateTime.now();
  static DateTime? _dtNull(dynamic v) =>
      v is Timestamp ? v.toDate() : (v is String ? DateTime.tryParse(v) : null);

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

  // allergies blank thakleo BMI, bloodGroup ba emergency contact thakle record load korbe
  static MedicalHistory? medicalHistoryFromMap(Map<String, dynamic>? m) {
    if (m == null) return null;
    final allergies = (m['allergies'] as String? ?? '').trim();
    final conditions = (m['conditions'] as String? ?? '').trim();
    final surgeries = (m['surgeries'] as String? ?? '').trim();
    final meds = (m['currentMedicines'] as String? ?? '').trim();
    final blood = (m['bloodGroup'] as String? ?? '').trim();
    final ecName = (m['emergencyContactName'] as String? ?? '').trim();
    final height = (m['heightCm'] as num?)?.toDouble();
    final weight = (m['weightKg'] as num?)?.toDouble();
    final empty = allergies.isEmpty &&
        conditions.isEmpty &&
        surgeries.isEmpty &&
        meds.isEmpty &&
        blood.isEmpty &&
        ecName.isEmpty &&
        height == null &&
        weight == null;
    if (empty) return null;
    return MedicalHistory(
      allergies: allergies.isEmpty ? 'None' : allergies,
      conditions: conditions,
      surgeries: surgeries,
      currentMedicines: meds,
      bloodGroup: blood,
      emergencyContactName: ecName,
      emergencyContactRelationship: (m['emergencyContactRelationship'] as String? ?? '').trim(),
      emergencyContactPhone: (m['emergencyContactPhone'] as String? ?? '').trim(),
      heightCm: height,
      weightKg: weight,
      updatedAt: _dt(m['updatedAt']),
    );
  }

  static Map<String, dynamic> _medToMap(Medication m) => {
        'id': m.id, 'name': m.name, 'dose': m.dose,
        'timesPerDay': m.timesPerDay, 'instructions': m.instructions, 'remainingDoses': m.remainingDoses,
      };

  static Medication _medFromMap(Map<String, dynamic> m) => Medication(
        id: m['id'] as String? ?? '',
        name: m['name'] as String? ?? '',
        dose: m['dose'] as String? ?? '',
        timesPerDay: (m['timesPerDay'] as num?)?.toInt() ?? 1,
        instructions: m['instructions'] as String? ?? '',
        remainingDoses: (m['remainingDoses'] as num?)?.toInt() ?? 0,
      );

  static Map<String, dynamic> _testToMap(RecommendedTest t) => {
        'id': t.id, 'name': t.name, 'instructions': t.instructions, 'status': t.status,
        'uploadedFilePath': t.uploadedFilePath, 'uploadedFileName': t.uploadedFileName,
        'uploadedAt': t.uploadedAt != null ? Timestamp.fromDate(t.uploadedAt!) : null,
        'recommendingDoctorId': t.recommendingDoctorId, 'recommendingDoctorName': t.recommendingDoctorName,
        'recommendedAt': Timestamp.fromDate(t.recommendedAt),
      };

  static RecommendedTest _testFromMap(Map<String, dynamic> m) => RecommendedTest(
        id: m['id'] as String? ?? '',
        name: m['name'] as String? ?? '',
        instructions: m['instructions'] as String? ?? '',
        status: m['status'] as String? ?? 'Pending',
        uploadedFilePath: m['uploadedFilePath'] as String?,
        uploadedFileName: m['uploadedFileName'] as String?,
        uploadedAt: _dtNull(m['uploadedAt']),
        recommendingDoctorId: m['recommendingDoctorId'] as String? ?? '',
        recommendingDoctorName: m['recommendingDoctorName'] as String? ?? 'Doctor',
        recommendedAt: _dt(m['recommendedAt']),
      );

  static Map<String, dynamic> _recToMap(PrescriptionRecord r) => {
        'id': r.id, 'patientId': r.patientId, 'doctorId': r.doctorId, 'doctorName': r.doctorName,
        'date': Timestamp.fromDate(r.date),
        'medications': r.medications.map(_medToMap).toList(),
        'recommendedTests': r.recommendedTests.map(_testToMap).toList(),
        'isExternal': r.isExternal, 'externalFileName': r.externalFileName, 'externalFilePath': r.externalFilePath,
      };

  static PrescriptionRecord _recFromMap(Map<String, dynamic> m, String pid) => PrescriptionRecord(
        id: m['id'] as String? ?? '',
        patientId: m['patientId'] as String? ?? pid,
        doctorId: m['doctorId'] as String?,
        doctorName: m['doctorName'] as String?,
        date: _dt(m['date']),
        medications: (m['medications'] as List? ?? const []).whereType<Map<String, dynamic>>().map(_medFromMap).toList(),
        recommendedTests: (m['recommendedTests'] as List? ?? const []).whereType<Map<String, dynamic>>().map(_testFromMap).toList(),
        isExternal: m['isExternal'] as bool? ?? false,
        externalFileName: m['externalFileName'] as String?,
        externalFilePath: m['externalFilePath'] as String?,
      );

  static Map<String, dynamic> _repToMap(CheckupReport r) => {
        'id': r.id, 'patientId': r.patientId, 'doctorId': r.doctorId, 'doctorName': r.doctorName,
        'specialty': r.specialty, 'createdAt': Timestamp.fromDate(r.createdAt),
        'bloodPressure': r.bloodPressure, 'heartRateBpm': r.heartRateBpm,
        'temperatureC': r.temperatureC, 'weightKg': r.weightKg,
        'chiefComplaintOrDiagnosis': r.chiefComplaintOrDiagnosis,
        'clinicalNotes': r.clinicalNotes, 'followUpAdvice': r.followUpAdvice,
      };

  static CheckupReport _repFromMap(Map<String, dynamic> m, String pid) => CheckupReport(
        id: m['id'] as String? ?? '',
        patientId: m['patientId'] as String? ?? pid,
        doctorId: m['doctorId'] as String? ?? '',
        doctorName: m['doctorName'] as String? ?? 'Doctor',
        specialty: m['specialty'] as String? ?? 'General Practice',
        createdAt: _dt(m['createdAt']),
        bloodPressure: m['bloodPressure'] as String? ?? '',
        heartRateBpm: (m['heartRateBpm'] as num?)?.toInt(),
        temperatureC: (m['temperatureC'] as num?)?.toDouble(),
        weightKg: (m['weightKg'] as num?)?.toDouble(),
        chiefComplaintOrDiagnosis: m['chiefComplaintOrDiagnosis'] as String? ?? '',
        clinicalNotes: m['clinicalNotes'] as String? ?? '',
        followUpAdvice: m['followUpAdvice'] as String? ?? '',
      );

  // ---------- Firestore Writes (returns null on success, error msg on failure) ----------

  ////
  // patient_records/{pid} doc e safe merge write kore; permission/network error hole UI te dekhanor jonno error text return kore
  //
  Future<String?> _merge(String pid, Map<String, dynamic> fields) async {
    if (!_canSync || pid.isEmpty) return null;
    final u = authService.currentUser;
    final isSelf = u != null && u.id == pid;
    final name = (isSelf && u.name.trim().isNotEmpty) ? u.name.trim() : _names[pid];
    final photo = (isSelf && (u.profilePhotoPath?.trim().isNotEmpty ?? false))
        ? u.profilePhotoPath!.trim()
        : _photos[pid];
    try {
      await _db.collection(_col).doc(pid).set({
        'patientId': pid,
        if (name != null && name.isNotEmpty) 'patientName': name,
        if (photo != null && photo.isNotEmpty) 'patientPhotoPath': photo,
        'updatedAt': FieldValue.serverTimestamp(),
        ...fields,
      }, SetOptions(merge: true));
      return null;
    } on FirebaseException catch (e) {
      debugPrint('clinical sync error ($pid): ${e.code} ${e.message}');
      return e.code == 'permission-denied'
          ? 'Cloud sync blocked by Firestore permissions.'
          : 'Could not sync to cloud (${e.code}).';
    } catch (e) {
      debugPrint('clinical sync error ($pid): $e');
      return 'Could not sync to cloud. Check internet connection.';
    }
  }

  // medical history patient_records e save kore ar patient nije edit korle users/{uid} e o mirror kore
  Future<String?> syncMedicalHistory(String pid) async {
    final h = medicalHistoryStore.rawHistoryFor(pid);
    if (!_canSync || h == null) return null;
    final map = medicalHistoryToMap(h);
    final err = await _merge(pid, {'medicalHistory': map});
    if (authService.currentUser?.id == pid) {
      try {
        await _db.collection('users').doc(pid).set({'medicalHistory': map}, SetOptions(merge: true));
      } catch (_) {}
    }
    return err;
  }

  // atomic arrayUnion/arrayRemove diye doctor access update kore (prescription ba history overwrite hoy na)
  Future<String?> setDoctorAccessInCloud(String pid, String doctorId, {required bool grant}) async {
    if (pid.isEmpty || doctorId.isEmpty) return null;
    if (grant) {
      prescriptionStore.preAuthorizeDoctor(pid, doctorId);
    } else {
      prescriptionStore.clearDoctorAccessLocal(pid, doctorId);
    }
    if (!_canSync) return null;
    return _merge(pid, {
      'authorizedDoctors': grant
          ? FieldValue.arrayUnion([doctorId])
          : FieldValue.arrayRemove([doctorId]),
    });
  }

  Future<String?> authorizeDoctorInCloud(String pid, String doctorId) =>
      setDoctorAccessInCloud(pid, doctorId, grant: true);

  // doctor edit korle sudhu clinical fields sync korbe, patient er authorizedDoctors touch korbe na
  Future<String?> syncPrescriptionData(String pid) {
    final isSelf = authService.currentUser?.id == pid;
    return _merge(pid, {
      if (isSelf) 'authorizedDoctors': prescriptionStore.authorizedDoctorIdsFor(pid),
      'prescriptions': prescriptionStore.recordsFor(pid).map(_recToMap).toList(),
      'prescriptionHistory': prescriptionStore
          .rawHistoryFor(pid)
          .map((v) => {'number': v.number, 'at': Timestamp.fromDate(v.at), 'byName': v.byName, 'summary': v.summary})
          .toList(),
      'doseLogs': prescriptionStore
          .doseLogsFor(pid)
          .map((d) => {
                'medicationId': d.medicationId,
                'at': Timestamp.fromDate(d.at),
                'taken': d.taken,
                'scheduledFor': d.scheduledFor != null ? Timestamp.fromDate(d.scheduledFor!) : null,
              })
          .toList(),
    });
  }

  Future<String?> syncCheckupReports(String pid) => _merge(pid, {
        'checkupReports': checkupReportStore.rawReportsFor(pid).map(_repToMap).toList(),
      });

  Future<String?> syncReminderTimes(String pid) => _merge(pid, {
        'reminderTimes': {for (final e in reminderScheduleStore.customTimesMap.entries) '${e.key}': e.value},
      });

  // ---------- Firestore Reads & Hydration ----------

  ////
  // Firestore doc theke pawa map gula sob local store (prescription, history, checkup, reminder) e load kore
  //
  void _hydrate(String pid, Map<String, dynamic> d, {required bool loadReminders}) {
    final name = (d['patientName'] as String? ?? '').trim();
    if (name.isNotEmpty) _names[pid] = name;
    final photo = (d['patientPhotoPath'] as String? ?? '').trim();
    if (photo.isNotEmpty) _photos[pid] = photo;

    prescriptionStore.hydratePatient(
      patientId: pid,
      authorizedDoctors: (d['authorizedDoctors'] as List? ?? const []).map((e) => '$e').where((e) => e.isNotEmpty).toSet(),
      records: (d['prescriptions'] as List? ?? const []).whereType<Map<String, dynamic>>().map((m) => _recFromMap(m, pid)).toList(),
      history: (d['prescriptionHistory'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((m) => PrescriptionVersion(
                number: (m['number'] as num?)?.toInt() ?? 1,
                at: _dt(m['at']),
                byName: m['byName'] as String? ?? 'Doctor',
                summary: m['summary'] as String? ?? '',
              ))
          .toList(),
      doseLogs: (d['doseLogs'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map((m) => DoseLog(
                medicationId: m['medicationId'] as String? ?? '',
                at: _dt(m['at']),
                taken: m['taken'] as bool? ?? false,
                scheduledFor: _dtNull(m['scheduledFor']),
              ))
          .toList(),
    );

    final mh = medicalHistoryFromMap(d['medicalHistory'] as Map<String, dynamic>?);
    if (mh != null) medicalHistoryStore.hydratePatient(pid, mh);

    checkupReportStore.hydratePatient(
      pid,
      (d['checkupReports'] as List? ?? const []).whereType<Map<String, dynamic>>().map((m) => _repFromMap(m, pid)).toList(),
    );

    if (loadReminders) {
      final raw = d['reminderTimes'] as Map<String, dynamic>? ?? const {};
      final times = <int, List<int>>{};
      for (final e in raw.entries) {
        final f = int.tryParse(e.key);
        final list = (e.value as List? ?? const []).whereType<num>().map((n) => n.toInt()).toList();
        if (f != null && f >= 1 && f <= 4 && list.length == f) times[f] = list;
      }
      reminderScheduleStore.hydrate(times);
    }
  }

  // patient login korle tar puro clinical record load kore; doc na thakle create kore dey
  Future<void> loadForPatient(
    String pid, {
    String? patientName,
    String? patientPhotoPath,
    MedicalHistory? fallbackUserHistory,
  }) async {
    initHooks();
    cachePatientMeta(pid, name: patientName, photoPath: patientPhotoPath);
    if (!_canSync || pid.isEmpty) return;
    try {
      final snap = await _db.collection(_col).doc(pid).get();
      final data = snap.data();
      if (data != null) {
        _hydrate(pid, data, loadReminders: true);
      } else {
        // purano patient account er patient_records doc na thakle blank doc create kore rakhi
        await _merge(pid, {'authorizedDoctors': <String>[]});
      }
      final remotePhoto = (data?['patientPhotoPath'] as String? ?? '').trim();
      final localPhoto = patientPhotoPath?.trim() ?? '';
      if (localPhoto.isNotEmpty && remotePhoto != localPhoto) {
        await syncPatientMeta(pid, name: patientName, photoPath: localPhoto);
      }
      if (medicalHistoryStore.rawHistoryFor(pid) == null && fallbackUserHistory != null) {
        medicalHistoryStore.hydratePatient(pid, fallbackUserHistory);
        await syncMedicalHistory(pid);
      }
    } catch (e) {
      debugPrint('patient load error ($pid): $e');
    }
  }

  // doctor er jonno sob shared patient er record load kore:
  // 1) fast collection query try kore
  // 2) appointment e thaka protita patient er doc single-get fallback kore (Firestore rule jemon e thakuk kaj korbe!)
  Future<void> loadForDoctor(String doctorId, {Iterable<String> extraPatientIds = const []}) async {
    initHooks();
    if (!_canSync || doctorId.isEmpty) return;

    final loaded = <String>{};
    try {
      final snap = await _db.collection(_col).where('authorizedDoctors', arrayContains: doctorId).get();
      for (final doc in snap.docs) {
        loaded.add(doc.id);
        _hydrate(doc.id, doc.data(), loadReminders: false);
      }
    } catch (e) {
      debugPrint('doctor query fallback ($doctorId): $e');
    }

    // appointment theke sob patientId niye single-doc get check kori
    final candidateIds = <String>{
      ...clinicStore.appointmentsForDoctor(doctorId).map((a) => a.patientId),
      ...extraPatientIds,
    }..removeWhere((id) => id.isEmpty || loaded.contains(id));

    if (candidateIds.isNotEmpty) {
      await Future.wait([
        for (final pid in candidateIds) refreshPatient(pid),
      ]);
    }
  }

  // single patient er record cloud theke fresh pull kore; access revoke hole local cache clean kore
  Future<bool> refreshPatient(String pid) async {
    initHooks();
    if (!_canSync || pid.isEmpty) return false;
    try {
      final data = (await _db.collection(_col).doc(pid).get()).data();
      if (data == null) return false;
      _hydrate(pid, data, loadReminders: authService.currentUser?.id == pid);
      return true;
    } on FirebaseException catch (e) {
      // doctor er access revoke hoye thakle local cache thekeo clear kore dey
      final viewer = authService.currentUser;
      if (e.code == 'permission-denied' && viewer != null && viewer.id != pid) {
        prescriptionStore.clearDoctorAccessLocal(pid, viewer.id);
      }
      debugPrint('refresh error ($pid): ${e.code}');
      return false;
    } catch (e) {
      debugPrint('refresh error ($pid): $e');
      return false;
    }
  }

  // logout korle live cache clear kore dey jate onno account e data na thake
  void clearLiveCache() {
    if (kUseDemoMode) return;
    _names.clear();
    _photos.clear();
    prescriptionStore.clearAll();
    medicalHistoryStore.clearAll();
    checkupReportStore.clearAll();
    reminderScheduleStore.clearAll();
  }
}

final ClinicalSyncService clinicalSyncService = ClinicalSyncService();
