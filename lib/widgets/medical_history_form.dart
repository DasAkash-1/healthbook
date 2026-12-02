////
// [medical_history_form.dart] allergies, conditions, surgeries ar current medicines er reusable input form widget
//
import 'package:flutter/material.dart';
import '../models/medical_history.dart';

// medical history form er controller gula ek jaygay rakha hoyeche
class MedicalHistoryControllers {
  final allergies = TextEditingController();
  final conditions = TextEditingController();
  final surgeries = TextEditingController();
  final medicines = TextEditingController();

  void fill(MedicalHistory h) {
    allergies.text = h.allergies;
    conditions.text = h.conditions;
    surgeries.text = h.surgeries;
    medicines.text = h.currentMedicines;
  }

  MedicalHistory toHistory() => MedicalHistory(
        allergies: allergies.text.trim(),
        conditions: conditions.text.trim(),
        surgeries: surgeries.text.trim(),
        currentMedicines: medicines.text.trim(),
        updatedAt: DateTime.now(),
      );

  void dispose() {
    allergies.dispose();
    conditions.dispose();
    surgeries.dispose();
    medicines.dispose();
  }
}

class MedicalHistoryFields extends StatelessWidget {
  final MedicalHistoryControllers controllers;
  final bool readOnly;

  const MedicalHistoryFields({
    super.key,
    required this.controllers,
    this.readOnly = false,
  });

  Widget _field(TextEditingController c, String label, String hint) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextField(
          controller: c,
          readOnly: readOnly,
          maxLines: 2,
          decoration: InputDecoration(labelText: label, hintText: hint),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _field(controllers.allergies, 'Allergies (required)', 'Medicines, foods, or write "None"'),
        _field(controllers.conditions, 'Long-term conditions', 'For example, asthma'),
        _field(controllers.surgeries, 'Past surgeries', 'Type and year, if any'),
        _field(controllers.medicines, 'Current medicines', 'Anything you take regularly'),
      ],
    );
  }
}
