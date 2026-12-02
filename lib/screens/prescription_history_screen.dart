////
// [prescription_history_screen.dart] prescription e doctor kokhon ki change/update/remove korse tar full version audit history dekhay
//
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/prescription_models.dart';
import '../services/auth_service.dart';
import '../services/prescription_store.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_ui.dart';

// Orange - White prescription version audit trail
class PrescriptionHistoryScreen extends StatelessWidget {
  final String patientId;
  const PrescriptionHistoryScreen({super.key, required this.patientId});

  @override
  Widget build(BuildContext context) {
    final viewerId = authService.currentUser?.id ?? '';
    List<PrescriptionVersion> versions = const [];
    String? error;
    try {
      versions = prescriptionStore.historyFor(patientId, viewerId);
    } on PrescriptionException catch (e) {
      error = e.message;
    }

    return Scaffold(
      backgroundColor: kWarmCanvas,
      appBar: AppBar(title: const Text('Prescription History')),
      body: error != null
          ? EmptyStateBox(icon: CupertinoIcons.lock_fill, title: 'Access restricted', subtitle: error, accentColor: kPrimaryBlue)
          : versions.isEmpty
              ? const EmptyStateBox(
                  icon: CupertinoIcons.clock,
                  title: 'No changes yet',
                  subtitle: 'Doctor edits to your prescription will appear here.',
                  accentColor: kPrimaryBlue,
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(20),
                  itemCount: versions.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (_, i) {
                    final v = versions[i];
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                StatusPill(label: 'v${v.number}', bg: kLavenderSoft, fg: kLavenderText),
                                const SizedBox(width: 8),
                                Text(formatDateTime(v.at), style: const TextStyle(fontSize: 12.5, color: kTextMuted)),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(v.summary, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                            const SizedBox(height: 2),
                            Text('By ${v.byName}', style: const TextStyle(color: kTextSub, fontSize: 13)),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
