////
// [prescription_models.dart] prescription er model gula — Medication, RecommendedTest, PrescriptionRecord, PrescriptionVersion (audit log) ar DoseLog
//
// Data models for prescriptions, medications, recommended tests, audit history, and dose logs.

// A single prescribed medicine belonging to a PrescriptionRecord.
// ekta prescribed medicine er details (name, dose, koybar/day, remaining doses)
class Medication {
  final String id;
  final String name;
  final String dose;
  final int timesPerDay;
  final String instructions;
  final int remainingDoses;

  const Medication({
    required this.id,
    required this.name,
    required this.dose,
    required this.timesPerDay,
    this.instructions = '',
    required this.remainingDoses,
  });

  // Returns a copy with updated fields while preserving [id].
  Medication copyWith({
    String? name,
    String? dose,
    int? timesPerDay,
    String? instructions,
    int? remainingDoses,
  }) {
    return Medication(
      id: id,
      name: name ?? this.name,
      dose: dose ?? this.dose,
      timesPerDay: timesPerDay ?? this.timesPerDay,
      instructions: instructions ?? this.instructions,
      remainingDoses: remainingDoses ?? this.remainingDoses,
    );
  }
}

// A lab/diagnostic test recommended by a doctor, along with any uploaded result file.
// doctor er recommend kora lab test + patient er uploaded result file metadata
class RecommendedTest {
  final String id;
  final String name;
  final String instructions;
  final String status; // 'Pending' or 'Result Uploaded'
  final String? uploadedFilePath;
  final String? uploadedFileName;
  final DateTime? uploadedAt;
  final String recommendingDoctorId;
  final String recommendingDoctorName;
  final DateTime recommendedAt;

  const RecommendedTest({
    required this.id,
    required this.name,
    this.instructions = '',
    this.status = 'Pending',
    this.uploadedFilePath,
    this.uploadedFileName,
    this.uploadedAt,
    required this.recommendingDoctorId,
    required this.recommendingDoctorName,
    required this.recommendedAt,
  });

  // Returns a copy with updated result file metadata while keeping test details intact.
  RecommendedTest copyWith({
    String? status,
    String? uploadedFilePath,
    String? uploadedFileName,
    DateTime? uploadedAt,
  }) {
    return RecommendedTest(
      id: id,
      name: name,
      instructions: instructions,
      status: status ?? this.status,
      uploadedFilePath: uploadedFilePath ?? this.uploadedFilePath,
      uploadedFileName: uploadedFileName ?? this.uploadedFileName,
      uploadedAt: uploadedAt ?? this.uploadedAt,
      recommendingDoctorId: recommendingDoctorId,
      recommendingDoctorName: recommendingDoctorName,
      recommendedAt: recommendedAt,
    );
  }
}

// Represents either a doctor-issued prescription (with medications & tests)
// or a patient-uploaded external prescription PDF ([isExternal] == true).
// ekta full prescription (doctor likha meds/tests othoba patient er uploaded external PDF)
class PrescriptionRecord {
  final String id;
  final String patientId;
  final String? doctorId;
  final String? doctorName;
  final DateTime date;
  final List<Medication> medications;
  final List<RecommendedTest> recommendedTests;
  final bool isExternal;
  final String? externalFileName;
  final String? externalFilePath;

  const PrescriptionRecord({
    required this.id,
    required this.patientId,
    this.doctorId,
    this.doctorName,
    required this.date,
    this.medications = const [],
    this.recommendedTests = const [],
    this.isExternal = false,
    this.externalFileName,
    this.externalFilePath,
  });
}

// Audit entry recorded whenever a verified doctor creates, updates, or removes
// prescription items. Patient dose logs are intentionally excluded from this list.
// audit history entry — kon doctor kokhon kon medicine add/edit/remove korse
class PrescriptionVersion {
  final int number;
  final DateTime at;
  final String byName;
  final String summary;

  const PrescriptionVersion({
    required this.number,
    required this.at,
    required this.byName,
    required this.summary,
  });
}

// Records a single dose event logged by the patient as taken or missed.
// [scheduledFor] is the dose time it was recorded for (for example 14:00 today), so the
// same dose cannot be recorded twice. It is null for older logs without a dose time.
// patient ekta scheduled dose nise naki skip korse tar timestamp log
class DoseLog {
  final String medicationId;
  final DateTime at;
  final bool taken;
  final DateTime? scheduledFor;

  const DoseLog({
    required this.medicationId,
    required this.at,
    required this.taken,
    this.scheduledFor,
  });
}
