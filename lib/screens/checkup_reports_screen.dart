////
// [checkup_reports_screen.dart] doctor er checkup diagnosis + vitals (BP, pulse, temp, weight) report list ar notun report create korar bottom sheet
//
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/checkup_report.dart';
import '../services/auth_service.dart';
import '../services/checkup_report_store.dart';
import '../services/clinical_sync_service.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_ui.dart';

// Orange - White doctor checkup reports & vitals screen
class CheckupReportsScreen extends StatefulWidget {
  final String patientId;
  final bool isDoctor;

  const CheckupReportsScreen({
    super.key,
    required this.patientId,
    this.isDoctor = false,
  });

  @override
  State<CheckupReportsScreen> createState() => _CheckupReportsScreenState();
}

class _CheckupReportsScreenState extends State<CheckupReportsScreen> {
  String get _viewerId => authService.currentUser?.id ?? '';

  @override
  void initState() {
    super.initState();
    _syncFromCloud();
  }

  Future<void> _syncFromCloud() async {
    await clinicalSyncService.refreshPatient(widget.patientId);
    if (mounted) setState(() {});
  }

  Future<void> _openCreateSheet() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: kCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _CreateReportSheet(patientId: widget.patientId, doctorId: _viewerId),
    );
    if (created == true && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final canView = checkupReportStore.canView(widget.patientId, _viewerId);
    final canCreate = widget.isDoctor && canView;
    final reports = canView
        ? checkupReportStore.reportsFor(widget.patientId, _viewerId)
        : const <CheckupReport>[];

    return Scaffold(
      backgroundColor: kWarmCanvas,
      appBar: AppBar(title: const Text('Checkup Reports')),
      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              onPressed: _openCreateSheet,
              backgroundColor: kPrimaryBlue,
              foregroundColor: Colors.white,
              icon: const Icon(CupertinoIcons.add),
              label: const Text('New Report'),
            )
          : null,
      body: !canView
          ? const EmptyStateBox(
              icon: CupertinoIcons.lock_fill,
              title: 'Reports not shared',
              subtitle: 'Checkup reports are not shared with you.',
              accentColor: kPrimaryBlue,
            )
          : reports.isEmpty
              ? EmptyStateBox(
                  icon: CupertinoIcons.doc_plaintext,
                  title: 'No checkup reports yet',
                  subtitle: canCreate
                      ? 'Tap "New Report" to record diagnosis and vitals.'
                      : 'Doctor checkup summaries will appear here after your visit.',
                  accentColor: kPrimaryBlue,
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(20),
                  itemCount: reports.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (_, i) => _reportCard(reports[i]),
                ),
    );
  }

  Widget _reportCard(CheckupReport r) {
    final vitals = <String>[
      if (r.bloodPressure.isNotEmpty) 'BP ${r.bloodPressure}',
      if (r.heartRateBpm != null) 'Pulse ${r.heartRateBpm} bpm',
      if (r.temperatureC != null) '${r.temperatureC}°C',
      if (r.weightKg != null) '${r.weightKg} kg',
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(r.chiefComplaintOrDiagnosis,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('${r.doctorName} (${r.specialty}) • ${formatDateTime(r.createdAt)}',
                style: const TextStyle(fontSize: 12.5, color: kTextMuted)),
            if (vitals.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final v in vitals) StatusPill(label: v, bg: kMintSoft, fg: kMintText),
                ],
              ),
            ],
            if (r.clinicalNotes.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('Notes: ${r.clinicalNotes}', style: const TextStyle(fontSize: 13.5, color: kTextSub)),
            ],
            if (r.followUpAdvice.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Follow-up: ${r.followUpAdvice}',
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: kTextDark)),
            ],
          ],
        ),
      ),
    );
  }
}

class _CreateReportSheet extends StatefulWidget {
  final String patientId;
  final String doctorId;
  const _CreateReportSheet({required this.patientId, required this.doctorId});

  @override
  State<_CreateReportSheet> createState() => _CreateReportSheetState();
}

class _CreateReportSheetState extends State<_CreateReportSheet> {
  final _diagCtrl = TextEditingController();
  final _bpCtrl = TextEditingController();
  final _pulseCtrl = TextEditingController();
  final _tempCtrl = TextEditingController();
  final _weightCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _followCtrl = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _diagCtrl.dispose();
    _bpCtrl.dispose();
    _pulseCtrl.dispose();
    _tempCtrl.dispose();
    _weightCtrl.dispose();
    _notesCtrl.dispose();
    _followCtrl.dispose();
    super.dispose();
  }

  // doctor er checkup diagnosis + vitals validate kore save kore ar Firestore sync wait kore
  Future<void> _save() async {
    final pulse = _pulseCtrl.text.trim().isEmpty ? null : int.tryParse(_pulseCtrl.text.trim());
    final temp = _tempCtrl.text.trim().isEmpty ? null : double.tryParse(_tempCtrl.text.trim());
    final weight = _weightCtrl.text.trim().isEmpty ? null : double.tryParse(_weightCtrl.text.trim());

    setState(() => _saving = true);
    try {
      checkupReportStore.createReport(
        patientId: widget.patientId,
        doctorId: widget.doctorId,
        chiefComplaintOrDiagnosis: _diagCtrl.text,
        bloodPressure: _bpCtrl.text,
        heartRateBpm: pulse,
        temperatureC: temp,
        weightKg: weight,
        clinicalNotes: _notesCtrl.text,
        followUpAdvice: _followCtrl.text,
      );
      final syncErr = await clinicalSyncService.syncCheckupReports(widget.patientId);
      if (!mounted) return;
      if (syncErr != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(syncErr)));
      } else {
        Navigator.pop(context, true);
      }
    } on CheckupReportException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('New Checkup Report', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            TextField(controller: _diagCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Diagnosis / Findings *')),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: TextField(controller: _bpCtrl, decoration: const InputDecoration(labelText: 'BP', hintText: '120/80'))),
                const SizedBox(width: 10),
                Expanded(child: TextField(controller: _pulseCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Pulse bpm'))),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: TextField(controller: _tempCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Temp °C'))),
                const SizedBox(width: 10),
                Expanded(child: TextField(controller: _weightCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Weight kg'))),
              ],
            ),
            const SizedBox(height: 10),
            TextField(controller: _notesCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Clinical Notes')),
            const SizedBox(height: 10),
            TextField(controller: _followCtrl, decoration: const InputDecoration(labelText: 'Follow-up Advice')),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _saving ? null : _save,
              style: ElevatedButton.styleFrom(backgroundColor: kPrimaryBlue),
              child: Text(_saving ? 'Saving...' : 'Save Checkup Report'),
            ),
          ],
        ),
      ),
    );
  }
}
