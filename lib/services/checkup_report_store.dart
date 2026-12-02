////
// [checkup_report_store.dart] doctor er checkup report store — vital sign range validation (pulse/temp/weight) ar access control check kore
//
import '../models/checkup_report.dart';
import 'clinic_store.dart';
import 'prescription_store.dart';

// Domain error thrown when checkup report permissions, verification, or inputs fail.
class CheckupReportException implements Exception {
  final String message;
  CheckupReportException(this.message);

  @override
  String toString() => message;
}

const int kMinHeartRateBpm = 20;
const int kMaxHeartRateBpm = 250;
const double kMinTemperatureC = 30.0;
const double kMaxTemperatureC = 45.0;
const double kMinWeightKg = 1.0;
const double kMaxWeightKg = 350.0;

// Store for doctor-authored checkup reports.
// Syncs automatically to Firestore when [onChanged] is wired by ClinicalSyncService.
class CheckupReportStore {
  final ClinicStore _clinic;
  final PrescriptionStore _prescriptions;
  final DateTime Function() _clock;

  final Map<String, List<CheckupReport>> _reportsByPatient = {};
  int _nextId = 1;

  void Function(String patientId)? onChanged;

  CheckupReportStore(
    this._clinic,
    this._prescriptions, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  DateTime _now() => _clock();

  List<CheckupReport> rawReportsFor(String patientId) =>
      List.unmodifiable(_reportsByPatient[patientId] ?? const <CheckupReport>[]);

  void hydratePatient(String patientId, List<CheckupReport> reports) {
    _reportsByPatient[patientId] = List<CheckupReport>.from(reports);
  }

  void clearAll() => _reportsByPatient.clear();

  bool canView(String patientId, String viewerId) {
    if (viewerId.isEmpty) return false;
    return viewerId == patientId || _prescriptions.hasAccess(patientId, viewerId);
  }

  List<CheckupReport> reportsFor(String patientId, String viewerId) {
    if (!canView(patientId, viewerId)) {
      throw CheckupReportException(
        'You do not have permission to view these checkup reports.',
      );
    }
    final list = List<CheckupReport>.from(
      _reportsByPatient[patientId] ?? const <CheckupReport>[],
    )..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return List.unmodifiable(list);
  }

  ////
  // verified + authorized doctor check kore ar vital sign bounds (pulse/temp/weight) validate kore report save kore
  //
  CheckupReport createReport({
    required String patientId,
    required String doctorId,
    required String chiefComplaintOrDiagnosis,
    String bloodPressure = '',
    int? heartRateBpm,
    double? temperatureC,
    double? weightKg,
    String clinicalNotes = '',
    String followUpAdvice = '',
  }) {
    if (!_clinic.isVerified(doctorId)) {
      throw CheckupReportException(
        'Only verified doctors can create checkup reports.',
      );
    }
    if (!_prescriptions.hasAccess(patientId, doctorId)) {
      throw CheckupReportException(
        'This patient has not granted you access.',
      );
    }

    final diagnosis = chiefComplaintOrDiagnosis.trim();
    if (diagnosis.isEmpty) {
      throw CheckupReportException(
        'Enter the diagnosis or main checkup findings.',
      );
    }

    if (heartRateBpm != null &&
        (heartRateBpm < kMinHeartRateBpm || heartRateBpm > kMaxHeartRateBpm)) {
      throw CheckupReportException(
        'Heart rate must be between $kMinHeartRateBpm and $kMaxHeartRateBpm bpm.',
      );
    }
    if (temperatureC != null &&
        (temperatureC < kMinTemperatureC || temperatureC > kMaxTemperatureC)) {
      throw CheckupReportException(
        'Temperature must be between $kMinTemperatureC and $kMaxTemperatureC C.',
      );
    }
    if (weightKg != null &&
        (weightKg < kMinWeightKg || weightKg > kMaxWeightKg)) {
      throw CheckupReportException(
        'Weight must be between $kMinWeightKg and $kMaxWeightKg kg.',
      );
    }

    final doctor = _clinic.doctorById(doctorId);
    final report = CheckupReport(
      id: 'report_${DateTime.now().microsecondsSinceEpoch}_${_nextId++}',
      patientId: patientId,
      doctorId: doctorId,
      doctorName: doctor?.name ?? 'Doctor',
      specialty: doctor?.specialty ?? 'General Practice',
      createdAt: _now(),
      bloodPressure: bloodPressure.trim(),
      heartRateBpm: heartRateBpm,
      temperatureC: temperatureC,
      weightKg: weightKg,
      chiefComplaintOrDiagnosis: diagnosis,
      clinicalNotes: clinicalNotes.trim(),
      followUpAdvice: followUpAdvice.trim(),
    );

    _reportsByPatient
        .putIfAbsent(patientId, () => <CheckupReport>[])
        .add(report);
    onChanged?.call(patientId);
    return report;
  }
}

final CheckupReportStore checkupReportStore = CheckupReportStore(
  clinicStore,
  prescriptionStore,
);
