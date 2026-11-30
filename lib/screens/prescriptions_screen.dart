import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/prescription_models.dart';
import '../services/auth_service.dart';
import '../services/prescription_store.dart';
import '../services/reminder_schedule_store.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_ui.dart';
import '../widgets/open_file_helper.dart';
import 'checkup_reports_screen.dart';
import 'create_prescription_screen.dart';
import 'doctor_access_screen.dart';
import 'medical_history_screen.dart';
import 'medication_form_screen.dart';
import 'prescription_history_screen.dart';
import 'test_results_screen.dart';

// Orange - White prescriptions, dose tracking & external PDF uploads
class PrescriptionsScreen extends StatefulWidget {
  final String patientId;
  final bool isDoctor;

  const PrescriptionsScreen({
    super.key,
    required this.patientId,
    this.isDoctor = false,
  });

  @override
  State<PrescriptionsScreen> createState() => _PrescriptionsScreenState();
}

class _PrescriptionsScreenState extends State<PrescriptionsScreen> {
  String get _viewerId => authService.currentUser?.id ?? '';

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _toast(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  String _fmtHr(int h) => '${h.toString().padLeft(2, '0')}:00';

  Future<void> _openReminderDialog() async {
    int freq = 2;
    List<int> draft = List<int>.from(reminderScheduleStore.hoursFor(freq));

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Reminder Schedule'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    for (int f = 1; f <= 4; f++)
                      ChoiceChip(
                        selectedColor: kOrange,
                        label: Text('${f}x/day', style: TextStyle(color: freq == f ? Colors.white : kTextDark)),
                        selected: freq == f,
                        onSelected: (_) {
                          freq = f;
                          draft = List<int>.from(reminderScheduleStore.hoursFor(f));
                          setD(() {});
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                for (int i = 0; i < draft.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showTimePicker(
                          context: ctx,
                          initialTime: TimeOfDay(hour: draft[i], minute: 0),
                        );
                        if (picked != null) {
                          draft[i] = picked.hour;
                          setD(() {});
                        }
                      },
                      icon: const Icon(CupertinoIcons.alarm, size: 17),
                      label: Text('Dose ${i + 1}: ${_fmtHr(draft[i])}'),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                reminderScheduleStore.resetToDefault(timesPerDay: freq);
                draft = List<int>.from(reminderScheduleStore.hoursFor(freq));
                setD(() {});
              },
              child: const Text('Reset'),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: kOrange),
              onPressed: () {
                try {
                  reminderScheduleStore.setHoursFor(freq, draft);
                  Navigator.pop(ctx);
                  _refresh();
                  _toast('Updated ${freq}x/day reminder schedule.');
                } on ReminderScheduleException catch (e) {
                  _toast(e.message);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _uploadExternal() async {
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );
      if (!mounted || res == null) return;
      final file = res.files.single;
      if (file.path == null) return _toast('Save this PDF to your phone first.');

      prescriptionStore.uploadExternalPrescription(
        patientId: widget.patientId,
        fileName: file.name,
        filePath: file.path!,
      );
      _refresh();
      _toast('External prescription uploaded.');
    } on PlatformException {
      if (mounted) _toast('Could not open file picker.');
    } on PrescriptionException catch (e) {
      if (mounted) _toast(e.message);
    }
  }

  void _logDose(Medication m, bool taken) {
    try {
      prescriptionStore.logDose(patientId: widget.patientId, medicationId: m.id, taken: taken);
      _refresh();
    } on PrescriptionException catch (e) {
      _toast(e.message);
    }
  }

  Future<void> _removeMed(Medication m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove medication?'),
        content: Text('${m.name} ${m.dose} will be removed and logged in history.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove', style: TextStyle(color: kTextDanger)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      prescriptionStore.removeMedication(
        patientId: widget.patientId,
        doctorId: _viewerId,
        medicationId: m.id,
      );
      _refresh();
    } on PrescriptionException catch (e) {
      _toast(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canView = prescriptionStore.canView(widget.patientId, _viewerId);
    final isPatient = _viewerId == widget.patientId;
    final entries = prescriptionStore.prescribedMedicationsFor(widget.patientId);
    final externals = prescriptionStore.externalPrescriptionsFor(widget.patientId);

    return Scaffold(
      backgroundColor: kWarmCanvas,
      appBar: AppBar(
        title: const Text('Prescriptions'),
        actions: [
          if (isPatient)
            IconButton(icon: const Icon(CupertinoIcons.alarm, size: 21), onPressed: _openReminderDialog),
          if (canView)
            IconButton(
              icon: const Icon(CupertinoIcons.doc_plaintext, size: 21),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CheckupReportsScreen(patientId: widget.patientId, isDoctor: widget.isDoctor),
                ),
              ),
            ),
          if (canView)
            PopupMenuButton<String>(
              icon: const Icon(CupertinoIcons.ellipsis_circle, size: 21),
              onSelected: (v) {
                final Widget screen = switch (v) {
                  'tests' => TestResultsScreen(patientId: widget.patientId, isDoctor: widget.isDoctor),
                  'history' => MedicalHistoryScreen(patientId: widget.patientId),
                  'audit' => PrescriptionHistoryScreen(patientId: widget.patientId),
                  _ => DoctorAccessScreen(patientId: widget.patientId),
                };
                Navigator.push(context, MaterialPageRoute(builder: (_) => screen)).then((_) => _refresh());
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'tests', child: Text('Test Results')),
                const PopupMenuItem(value: 'history', child: Text('Medical History')),
                const PopupMenuItem(value: 'audit', child: Text('Change History')),
                if (isPatient) const PopupMenuItem(value: 'access', child: Text('Doctor Access')),
              ],
            ),
        ],
      ),
      floatingActionButton: (widget.isDoctor && canView)
          ? FloatingActionButton.extended(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CreatePrescriptionScreen(patientId: widget.patientId, doctorId: _viewerId),
                ),
              ).then((_) => _refresh()),
              backgroundColor: kOrange,
              foregroundColor: Colors.white,
              icon: const Icon(CupertinoIcons.add),
              label: const Text('New Prescription'),
            )
          : null,
      body: !canView
          ? const EmptyStateBox(
              icon: CupertinoIcons.lock_fill,
              title: 'Access restricted',
              subtitle: 'This prescription is not shared with you.',
              accentColor: kOrange,
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (isPatient) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          const Icon(CupertinoIcons.doc_fill, color: kOrange, size: 26),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('External Prescription', style: TextStyle(fontWeight: FontWeight.w800)),
                                Text('Upload PDF from outside clinic', style: TextStyle(fontSize: 12.5, color: kTextSub)),
                              ],
                            ),
                          ),
                          ElevatedButton(
                            onPressed: _uploadExternal,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: kOrange,
                              minimumSize: const Size(0, 40),
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                            ),
                            child: const Text('Upload'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (externals.isNotEmpty) ...[
                  const Text('Uploaded PDFs', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 10),
                  for (final r in externals)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        child: ListTile(
                          leading: const Icon(CupertinoIcons.doc_text_fill, color: kOrange, size: 22),
                          title: Text(r.externalFileName ?? 'Prescription PDF',
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text('Uploaded ${formatDateTime(r.date)}',
                              style: const TextStyle(fontSize: 12.5, color: kTextSub)),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(CupertinoIcons.arrow_up_right_square, color: kInkBlack, size: 20),
                                onPressed: () => openUploadedFile(
                                  context,
                                  title: r.externalFileName ?? 'Prescription PDF',
                                  path: r.externalFilePath ?? '',
                                ),
                              ),
                              if (isPatient)
                                IconButton(
                                  icon: const Icon(CupertinoIcons.trash, color: kTextDanger, size: 19),
                                  onPressed: () {
                                    prescriptionStore.removeExternalPrescription(
                                      patientId: widget.patientId,
                                      recordId: r.id,
                                    );
                                    _refresh();
                                  },
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 14),
                ],
                const Text('Active Medications', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 10),
                if (entries.isEmpty)
                  EmptyStateBox(
                    icon: CupertinoIcons.capsule_fill,
                    title: 'No medications yet',
                    subtitle: isPatient
                        ? 'Your doctor can prescribe medicines after you grant them access.'
                        : 'Tap "New Prescription" below to add medicines or tests.',
                    accentColor: kOrange,
                  )
                else
                  for (final e in entries) _medCard(e),
              ],
            ),
    );
  }

  Widget _medCard(PrescribedMedicationEntry e) {
    final m = e.medication;
    final hrs = reminderScheduleStore.hoursFor(m.timesPerDay).map(_fmtHr).join(', ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('${m.name} ${m.dose}',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  ),
                  StatusPill(label: '${m.remainingDoses} left', bg: kOrangeSoft, fg: kOrange),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'By ${e.doctorName ?? 'Doctor'} • ${formatDay(e.prescribedDate)}',
                style: const TextStyle(fontSize: 12.5, color: kTextMuted),
              ),
              const SizedBox(height: 4),
              Text('${m.timesPerDay}x/day ($hrs)', style: const TextStyle(fontSize: 13.5, color: kTextSub)),
              if (m.instructions.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(m.instructions, style: const TextStyle(fontSize: 13, color: kTextMuted)),
              ],
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: widget.isDoctor
                    ? [
                        OutlinedButton(
                          onPressed: () => _removeMed(m),
                          style: OutlinedButton.styleFrom(foregroundColor: kTextDanger, minimumSize: const Size(0, 40)),
                          child: const Text('Remove'),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => MedicationFormScreen(
                                patientId: widget.patientId,
                                doctorId: _viewerId,
                                existing: m,
                              ),
                            ),
                          ).then((_) => _refresh()),
                          style: ElevatedButton.styleFrom(backgroundColor: kOrange, minimumSize: const Size(0, 40)),
                          child: const Text('Edit'),
                        ),
                      ]
                    : [
                        OutlinedButton(
                          onPressed: () => _logDose(m, false),
                          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                          child: const Text('Missed'),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: m.remainingDoses > 0 ? () => _logDose(m, true) : null,
                          style: ElevatedButton.styleFrom(backgroundColor: kOrange, minimumSize: const Size(0, 40)),
                          child: const Text('Taken'),
                        ),
                      ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
