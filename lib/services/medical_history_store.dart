////
// [medical_history_store.dart] patient er medical history store — sudhu patient edit korte parbe, authorized doctor read korte parbe
//
import '../models/medical_history.dart';
import 'prescription_store.dart';

// Domain error thrown when a medical history read or write violates access or validation rules.
class MedicalHistoryException implements Exception {
  final String message;
  MedicalHistoryException(this.message);

  @override
  String toString() => message;
}

// Patient-owned medical history store.
// Syncs automatically to Firestore when [onChanged] is wired by ClinicalSyncService.
class MedicalHistoryStore {
  final PrescriptionStore _access;
  final Map<String, MedicalHistory> _records = {};

  void Function(String patientId)? onChanged;

  MedicalHistoryStore(this._access);

  MedicalHistory? rawHistoryFor(String patientId) => _records[patientId];

  void hydratePatient(String patientId, MedicalHistory? history) {
    if (history == null) {
      _records.remove(patientId);
    } else {
      _records[patientId] = history;
    }
  }

  void clearAll() => _records.clear();

  MedicalHistory? historyFor(String patientId, String viewerId) {
    if (!_access.canView(patientId, viewerId)) {
      throw MedicalHistoryException('You do not have access to this medical history.');
    }
    return _records[patientId];
  }

  // sudhu patient nijere medical history save korte parbe (allergies field blank rakha jabe na)
  void save({
    required String patientId,
    required String editorId,
    required MedicalHistory history,
  }) {
    if (editorId != patientId) {
      throw MedicalHistoryException('Only the patient can update their medical history.');
    }
    if (history.allergies.trim().isEmpty) {
      throw MedicalHistoryException('Allergies are required. Write "None" if you have none.');
    }
    _records[patientId] = history;
    onChanged?.call(patientId);
  }
}

final MedicalHistoryStore medicalHistoryStore = MedicalHistoryStore(prescriptionStore);
