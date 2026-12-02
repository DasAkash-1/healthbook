////
// [prescriptions_screen.dart] active medications screen — patient daily dose (Taken/Skipped/Undo) log kore + external PDF upload kore; doctor notun prescription/med add, edit, remove kore
//
import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/prescription_models.dart';
import '../services/auth_service.dart';
import '../services/clinic_store.dart';
import '../services/clinical_sync_service.dart';
import '../services/prescription_store.dart';
import '../services/reminder_schedule_store.dart';
import '../services/reminder_service.dart';
import '../utils/app_colors.dart';
import '../utils/dose_schedule.dart';
import '../utils/formatters.dart';
import '../utils/reminder_planner.dart';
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

  // Refreshes the countdowns and moves doses from "due" to "missed" while the screen is open.
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _syncFromCloud();
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) _refresh();
    });
  }

  Future<void> _syncFromCloud() async {
    await clinicalSyncService.refreshPatient(widget.patientId);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _toast(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  // patient er daily medicine alarm time (1x-4x/day) customize korar dialog
  Future<void> _openReminderDialog() async {
    int freq = 2;
    List<int> draft = List<int>.from(reminderScheduleStore.timesFor(freq));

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
                        selectedColor: kPrimaryBlue,
                        label: Text('${f}x/day', style: TextStyle(color: freq == f ? Colors.white : kTextDark)),
                        selected: freq == f,
                        onSelected: (_) {
                          freq = f;
                          draft = List<int>.from(reminderScheduleStore.timesFor(f));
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
                          initialTime: TimeOfDay(hour: draft[i] ~/ 60, minute: draft[i] % 60),
                        );
                        if (picked != null) {
                          draft[i] = picked.hour * 60 + picked.minute;
                          setD(() {});
                        }
                      },
                      icon: const Icon(CupertinoIcons.alarm, size: 17),
                      label: Text('Dose ${i + 1}: ${formatMinutesOfDay(draft[i])}'),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                reminderScheduleStore.resetToDefault(timesPerDay: freq);
                draft = List<int>.from(reminderScheduleStore.timesFor(freq));
                reminderService.refreshFor(widget.patientId);
                setD(() {});
              },
              child: const Text('Reset'),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: kPrimaryBlue),
              onPressed: () {
                try {
                  reminderScheduleStore.setTimesFor(freq, draft);
                  Navigator.pop(ctx);
                  _refresh();
                  // Plan the reminders again now, not only when the person leaves this screen.
                  reminderService.refreshFor(widget.patientId);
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

  // bairer clinic er prescription PDF/image pick kore external prescription list e save kore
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

  String _clockText(DateTime t) => formatMinutesOfDay(t.hour * 60 + t.minute);

  // Asks first, so one wrong tap cannot record a dose. The store also refuses to record
  // the same dose twice, so even a double tap only counts once.
  Future<void> _confirmDose(Medication m, DoseSlot slot, {required bool taken}) async {
    final when = _clockText(slot.time);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(taken ? 'Mark dose as taken?' : 'Skip this dose?'),
        content: Text(
          taken
              ? '${m.name} ${m.dose}, due at $when.\n\nThis uses up one of your ${m.remainingDoses} remaining doses.'
              : '${m.name} ${m.dose}, due at $when, will be recorded as not taken.',
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(taken ? 'Yes, I took it' : 'Yes, skip it'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    _recordDose(m, slot, taken: taken);
  }

  void _recordDose(Medication m, DoseSlot slot, {required bool taken}) {
    try {
      prescriptionStore.logDoseForSlot(
        patientId: widget.patientId,
        medicationId: m.id,
        slot: slot.time,
        taken: taken,
      );
      // The reminder for this dose is no longer needed.
      reminderService.refreshFor(widget.patientId);
    } on PrescriptionException catch (e) {
      _toast(e.message);
    }
    _refresh();
  }

  void _undoDose(Medication m, DoseSlot slot) {
    try {
      prescriptionStore.undoDoseForSlot(
        patientId: widget.patientId,
        medicationId: m.id,
        slot: slot.time,
      );
      reminderService.refreshFor(widget.patientId);
      _toast('Dose record undone.');
    } on PrescriptionException catch (e) {
      _toast(e.message);
    }
    _refresh();
  }

  // The patient's part of a medicine card: what is due now, what was taken, what was missed.
  ////
  // ajker scheduled dose status dekhay — due hole Taken/Skip button, 5 min er moddhe Undo button dey
  //
  Widget _dosePanel(PrescribedMedicationEntry e) {
    final m = e.medication;
    if (m.remainingDoses <= 0) {
      return const Text('No doses left.', style: TextStyle(fontSize: 14, color: kTextMuted));
    }

    final now = DateTime.now();
    final times = reminderScheduleStore.timesFor(m.timesPerDay);
    final logs = prescriptionStore
        .doseLogsFor(widget.patientId)
        .where((l) => l.medicationId == m.id)
        .toList();
    final slots = todaysDoseSlots(
      now: now,
      timesOfDay: times,
      logs: logs,
      prescribedAt: e.prescribedDate,
    );

    final open = openDoseSlot(slots);
    final missed = missedDoseCount(slots);
    final lastTaken = lastTakenSlot(slots);
    final canUndo = lastTaken != null &&
        lastTaken.loggedAt != null &&
        now.difference(lastTaken.loggedAt!) <= kDoseUndoWindow;

    final Widget status;
    if (open != null) {
      status = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Dose due at ${_clockText(open.time)}',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kPeachText),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _confirmDose(m, open, taken: false),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                  child: const Text('Skip'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  onPressed: () => _confirmDose(m, open, taken: true),
                  style: ElevatedButton.styleFrom(backgroundColor: kPrimaryBlue, minimumSize: const Size(0, 44)),
                  child: const Text('Taken'),
                ),
              ),
            ],
          ),
        ],
      );
    } else {
      final next = nextDoseTime(now: now, timesOfDay: times, slots: slots);
      final tomorrow = next.day != now.day;
      status = Text(
        'Next dose ${tomorrow ? 'tomorrow ' : ''}at ${_clockText(next)} '
        '(in ${formatTimeUntil(next.difference(now))})',
        style: const TextStyle(fontSize: 14, color: kTextSub),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (missed > 0)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: kBgDanger,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.warning_amber_rounded, color: kTextDanger, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'You missed $missed dose${missed == 1 ? '' : 's'} today. '
                    "Don't take extra to make up for it. Ask your doctor if you are unsure.",
                    style: const TextStyle(fontSize: 13.5, color: kTextDanger, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        status,
        if (lastTaken != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                const Icon(Icons.check_circle, size: 18, color: kTextSuccess),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Taken at ${_clockText(lastTaken.loggedAt ?? lastTaken.time)}',
                    style: const TextStyle(fontSize: 13.5, color: kTextSuccess, fontWeight: FontWeight.w600),
                  ),
                ),
                if (canUndo)
                  TextButton(
                    onPressed: () => _undoDose(m, lastTaken),
                    child: const Text('Undo'),
                  ),
              ],
            ),
          ),
      ],
    );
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
      final syncErr = await clinicalSyncService.syncPrescriptionData(widget.patientId);
      if (!mounted) return;
      _refresh();
      _toast(syncErr ?? 'Removed ${m.name}.');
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
          if (widget.isDoctor && canView)
            IconButton(
              tooltip: 'Add Medicine',
              icon: const Icon(CupertinoIcons.capsule_fill, size: 20),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => MedicationFormScreen(patientId: widget.patientId, doctorId: _viewerId),
                ),
              ).then((_) => _refresh()),
            ),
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
              icon: const Icon(CupertinoIcons.ellipsis, size: 22),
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
              backgroundColor: kPrimaryBlue,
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
              accentColor: kPrimaryBlue,
            )
          : RefreshIndicator(
              color: kPrimaryBlue,
              onRefresh: _syncFromCloud,
              child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 96),
              children: [
                if (widget.isDoctor && !clinicStore.isVerified(_viewerId)) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color: kPeachSoft,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: kPeach),
                    ),
                    child: const Row(
                      children: [
                        Icon(CupertinoIcons.exclamationmark_triangle_fill, color: kPeachText, size: 18),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Your doctor profile is pending verification. Set verified: true in Firestore doctors/{uid} to add or edit prescriptions.',
                            style: TextStyle(fontSize: 12.5, color: kPeachInk, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (isPatient) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          const Icon(CupertinoIcons.doc_fill, color: kLavenderText, size: 26),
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
                              backgroundColor: kPrimaryBlue,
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
                          leading: const Icon(CupertinoIcons.doc_text_fill, color: kLavenderText, size: 22),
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
                    accentColor: kPrimaryBlue,
                  )
                else
                  for (final e in entries) _medCard(e),
              ],
              ),
            ),
    );
  }

  Widget _medCard(PrescribedMedicationEntry e) {
    final m = e.medication;
    final hrs = reminderScheduleStore.timesFor(m.timesPerDay).map(formatMinutesOfDay).join(', ');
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
                  StatusPill(label: '${m.remainingDoses} left', bg: kLavenderSoft, fg: kLavenderText),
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
                          style: ElevatedButton.styleFrom(backgroundColor: kPrimaryBlue, minimumSize: const Size(0, 40)),
                          child: const Text('Edit'),
                        ),
                      ]
                    : [
                        Expanded(child: _dosePanel(e)),
                      ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
