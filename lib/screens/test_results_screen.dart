////
// [test_results_screen.dart] doctor recommended lab tests list — patient test report PDF/image upload kore, patient & authorized doctor duijonei view korte pare
//
import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/prescription_models.dart';
import '../services/auth_service.dart';
import '../services/clinical_sync_service.dart';
import '../services/prescription_store.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_ui.dart';
import '../widgets/open_file_helper.dart';

// Orange - White diagnostic test results & upload screen
class TestResultsScreen extends StatefulWidget {
  final String patientId;
  final bool isDoctor;

  const TestResultsScreen({
    super.key,
    required this.patientId,
    this.isDoctor = false,
  });

  @override
  State<TestResultsScreen> createState() => _TestResultsScreenState();
}

class _TestResultsScreenState extends State<TestResultsScreen> {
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

  void _toast(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  // patient recommended lab test er result PDF/image attach kore status "Uploaded" kore
  Future<void> _uploadResult(RecommendedTest test) async {
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'png', 'jpeg'],
      );
      if (!mounted || res == null) return;
      final file = res.files.single;
      if (file.path == null) return _toast('Save this file to your device first.');

      prescriptionStore.uploadTestResult(
        patientId: widget.patientId,
        testId: test.id,
        fileName: file.name,
        filePath: file.path!,
      );
      setState(() {});
      _toast('Test result uploaded successfully.');
    } on PlatformException {
      if (mounted) _toast('Could not open file picker.');
    } on PrescriptionException catch (e) {
      if (mounted) _toast(e.message);
    }
  }

  void _viewResult(RecommendedTest test) {
    openUploadedFile(
      context,
      title: test.uploadedFileName ?? test.name,
      path: test.uploadedFilePath ?? '',
      subtitle: test.uploadedAt != null
          ? '${test.name} • uploaded ${formatDateTime(test.uploadedAt!)}'
          : test.name,
    );
  }

  @override
  Widget build(BuildContext context) {
    final canView = prescriptionStore.canView(widget.patientId, _viewerId);
    final isPatient = _viewerId == widget.patientId;
    final tests = prescriptionStore.recommendedTestsFor(widget.patientId);
    final uploadedCount = tests.where((t) => t.status == 'Result Uploaded').length;

    return Scaffold(
      backgroundColor: kWarmCanvas,
      appBar: AppBar(title: const Text('Test Results')),
      body: !canView
          ? const EmptyStateBox(
              icon: CupertinoIcons.lock_fill,
              title: 'Access restricted',
              subtitle: 'You do not have permission to view these test results.',
              accentColor: kPrimaryBlue,
            )
          : tests.isEmpty
              ? EmptyStateBox(
                  icon: CupertinoIcons.lab_flask_solid,
                  title: 'No tests recommended yet',
                  subtitle: isPatient
                      ? 'Diagnostic tests recommended by your doctor will appear here.'
                      : 'No tests recommended for this patient yet.',
                  accentColor: kPrimaryBlue,
                )
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(18),
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        gradient: AppTheme.skyCardGradient,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: kSky.withValues(alpha: 0.55)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Diagnostic Summary',
                                    style: TextStyle(color: kSkyInk, fontSize: 12.5, fontWeight: FontWeight.w600)),
                                const SizedBox(height: 4),
                                Text(
                                  '$uploadedCount of ${tests.length} Uploaded',
                                  style: AppTheme.display(color: kTextDark, fontSize: 23, fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                          const GlassArrowBadge(
                            tintColor: kSky,
                            onDark: false,
                            size: 46,
                            iconSize: 22,
                            icon: CupertinoIcons.lab_flask_solid,
                          ),
                        ],
                      ),
                    ),
                    for (final test in tests) _testCard(test, isPatient),
                  ],
                ),
    );
  }

  Widget _testCard(RecommendedTest test, bool isPatient) {
    final uploaded = test.status == 'Result Uploaded';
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
                    child: Text(test.name, style: AppTheme.display(fontWeight: FontWeight.w700, fontSize: 16)),
                  ),
                  StatusPill(
                    label: test.status,
                    bg: uploaded ? kBgSuccess : kOrangeSoft,
                    fg: uploaded ? kTextSuccess : kOrange,
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                'By ${test.recommendingDoctorName.isEmpty ? 'Doctor' : test.recommendingDoctorName} • ${formatDateTime(test.recommendedAt)}',
                style: const TextStyle(color: kTextSub, fontSize: 13),
              ),
              if (test.instructions.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text('Note: ${test.instructions}', style: const TextStyle(color: kTextMuted, fontSize: 13)),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  if (uploaded)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _viewResult(test),
                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
                        icon: const Icon(CupertinoIcons.eye, size: 17),
                        label: Text(test.uploadedFileName ?? 'View File', overflow: TextOverflow.ellipsis),
                      ),
                    )
                  else
                    const Expanded(
                      child: Text('Awaiting upload', style: TextStyle(color: kTextMuted, fontSize: 13)),
                    ),
                  if (isPatient) ...[
                    const SizedBox(width: 10),
                    ElevatedButton.icon(
                      onPressed: () => _uploadResult(test),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: kPrimaryBlue,
                        minimumSize: const Size(0, 42),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      icon: const Icon(CupertinoIcons.cloud_upload, size: 17),
                      label: Text(uploaded ? 'Replace' : 'Upload'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
