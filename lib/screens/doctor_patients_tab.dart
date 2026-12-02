import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../services/clinic_store.dart';
import '../services/clinical_sync_service.dart';
import '../services/prescription_store.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_ui.dart';
import '../widgets/approval_note_dialog.dart';
import 'checkup_reports_screen.dart';
import 'doctor_home_page.dart' show DoctorBellButton, doctorAlertCount, formatDoctorAmPm;
import 'medical_history_screen.dart';
import 'prescriptions_screen.dart';
import 'test_results_screen.dart';

class _PatientRosterItem {
  final String patientId;
  final String name;
  final String? photoPath;
  final int appointmentCount;
  final bool hasSharedRecords;
  final Appointment? nextVisit;
  final Appointment? pendingRequest;
  final Appointment? latestVisit;

  const _PatientRosterItem({
    required this.patientId,
    required this.name,
    this.photoPath,
    required this.appointmentCount,
    required this.hasSharedRecords,
    this.nextVisit,
    this.pendingRequest,
    this.latestVisit,
  });
}

// All current patients of the doctor — Space Grotesk header + Black/White/Blue cards
class DoctorPatientsTab extends StatefulWidget {
  final String doctorId;
  final VoidCallback onOpenNotifications;

  const DoctorPatientsTab({
    super.key,
    required this.doctorId,
    required this.onOpenNotifications,
  });

  @override
  State<DoctorPatientsTab> createState() => _DoctorPatientsTabState();
}

class _DoctorPatientsTabState extends State<DoctorPatientsTab> {
  String _query = '';
  int _filter = 0;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  // age doctors & appointments load kore tarpor clinical records pull kore (no race condition)
  Future<void> _refresh() async {
    await Future.wait([
      clinicStore.loadDoctors(),
      clinicStore.loadAppointmentsForUser(widget.doctorId, isDoctor: true),
    ]);
    await clinicalSyncService.loadForDoctor(widget.doctorId);
    if (mounted) setState(() {});
  }

  List<_PatientRosterItem> _buildRoster() {
    final now = DateTime.now();
    final appts = clinicStore.appointmentsForDoctor(widget.doctorId);
    final sharedIds = prescriptionStore.patientsGrantingAccess(widget.doctorId).toSet();

    final byPatient = <String, List<Appointment>>{};
    for (final a in appts) {
      if (a.patientId.isEmpty) continue;
      byPatient.putIfAbsent(a.patientId, () => []).add(a);
    }
    for (final pid in sharedIds) {
      byPatient.putIfAbsent(pid, () => []);
    }

    final items = <_PatientRosterItem>[];
    for (final entry in byPatient.entries) {
      final pid = entry.key;
      final list = List<Appointment>.from(entry.value)
        ..sort((a, b) => b.start.compareTo(a.start));

      String name = clinicalSyncService.patientNameFor(pid) ?? pid;
      String? photo = clinicalSyncService.patientPhotoFor(pid);
      for (final a in list) {
        if (a.patientName.trim().isNotEmpty && name == pid) {
          name = a.patientName.trim();
        }
        if ((photo == null || photo.isEmpty) && a.patientPhotoPath.trim().isNotEmpty) {
          photo = a.patientPhotoPath.trim();
        }
      }

      Appointment? nextVisit;
      Appointment? pendingReq;
      for (final a in list.reversed) {
        if (nextVisit == null && a.status == AppointmentStatus.approved && a.end.isAfter(now)) {
          nextVisit = a;
        }
        if (pendingReq == null && a.status == AppointmentStatus.pending && a.end.isAfter(now)) {
          pendingReq = a;
        }
      }

      items.add(_PatientRosterItem(
        patientId: pid,
        name: name,
        photoPath: photo,
        appointmentCount: list.length,
        hasSharedRecords: sharedIds.contains(pid),
        nextVisit: nextVisit,
        pendingRequest: pendingReq,
        latestVisit: list.isNotEmpty ? list.first : null,
      ));
    }

    items.sort((a, b) {
      final aPri = (a.nextVisit != null || a.pendingRequest != null)
          ? 0
          : (a.hasSharedRecords ? 1 : 2);
      final bPri = (b.nextVisit != null || b.pendingRequest != null)
          ? 0
          : (b.hasSharedRecords ? 1 : 2);
      return aPri != bPri ? aPri.compareTo(bPri) : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return items;
  }

  Future<void> _approvePending(Appointment a) async {
    final note = await askForApprovalNote(
      context,
      patientName: a.patientName.isEmpty ? 'The patient' : a.patientName,
      when: '${formatDay(a.start)} • ${formatDoctorAmPm(a.start)}',
    );
    if (!mounted || note == null) return;
    try {
      clinicStore.approveAppointment(a.id, widget.doctorId, note: note);
      await clinicalSyncService.loadForDoctor(widget.doctorId);
      if (mounted) setState(() {});
    } on BookingException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  void _openRecordsSheet(_PatientRosterItem item) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: kCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: kBorder, borderRadius: BorderRadius.circular(4)),
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text('${item.name} — Clinical Records',
                    style: AppTheme.display(fontSize: 18, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 8),
              _sheetAction(ctx, CupertinoIcons.capsule_fill, 'Prescriptions',
                  PrescriptionsScreen(patientId: item.patientId, isDoctor: true),
                  badgeBg: kLavender),
              _sheetAction(ctx, CupertinoIcons.doc_plaintext, 'Checkup Reports',
                  CheckupReportsScreen(patientId: item.patientId, isDoctor: true),
                  badgeBg: kMint),
              _sheetAction(ctx, CupertinoIcons.lab_flask_solid, 'Lab Test Results',
                  TestResultsScreen(patientId: item.patientId, isDoctor: true),
                  badgeBg: kSky),
              _sheetAction(ctx, CupertinoIcons.heart_fill, 'Medical History & Allergies',
                  MedicalHistoryScreen(patientId: item.patientId),
                  badgeBg: kPeach),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sheetAction(BuildContext ctx, IconData icon, String title, Widget screen, {Color badgeBg = kMint}) => ListTile(
        leading: PastelIconCircle(icon: icon, bg: badgeBg, iconColor: kInkBlack, size: 36, iconSize: 17),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        trailing: const Icon(CupertinoIcons.chevron_right, size: 16),
        onTap: () {
          Navigator.pop(ctx);
          Navigator.push(context, MaterialPageRoute(builder: (_) => screen)).then((_) {
            if (mounted) setState(() {});
          });
        },
      );

  void _openVisitInfoSheet(_PatientRosterItem item) {
    final visit = item.nextVisit ?? item.pendingRequest ?? item.latestVisit;
    var checking = false;
    String? statusNote;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: kCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: kBorder, borderRadius: BorderRadius.circular(4)),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  ProfileAvatar(name: item.name, photoPath: item.photoPath, radius: 24),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.name, style: AppTheme.display(fontSize: 18, fontWeight: FontWeight.w700)),
                        Text('${two(item.appointmentCount)} Appointment${item.appointmentCount == 1 ? '' : 's'}',
                            style: const TextStyle(fontSize: 13, color: kTextSub)),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 24, color: kBorder),
              if (visit != null) ...[
                Text('Latest Visit: ${formatDay(visit.start)} • ${formatDoctorAmPm(visit.start)}',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kTextDark)),
                if (visit.visitType.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text('Type: ${visit.visitType}', style: const TextStyle(fontSize: 13, color: kTextSub)),
                ],
                if (visit.note.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text('Note: ${visit.note}', style: const TextStyle(fontSize: 13, color: kTextSub)),
                ],
                const SizedBox(height: 12),
              ],
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: kPrimaryBlueSoft, borderRadius: BorderRadius.circular(14)),
                child: Row(
                  children: [
                    const Icon(CupertinoIcons.shield, size: 18, color: kPrimaryBlue),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        statusNote ??
                            'Ask ${item.name} to tap "Share Records with Doctor" on their Visits tab (or Profile → Doctor Access), then tap Refresh below.',
                        style: const TextStyle(fontSize: 12.5, color: kTextDark, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: checking
                      ? null
                      : () async {
                          setSheet(() => checking = true);
                          // direct patient doc pull kore check kori access peyeche kina
                          await clinicalSyncService.refreshPatient(item.patientId);
                          await _refresh();
                          final unlocked = prescriptionStore.hasAccess(item.patientId, widget.doctorId);
                          if (!ctx.mounted) return;
                          if (unlocked) {
                            Navigator.pop(ctx);
                            final refreshed = _buildRoster().where((e) => e.patientId == item.patientId);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Records unlocked for ${item.name}!')),
                              );
                              if (refreshed.isNotEmpty) _openRecordsSheet(refreshed.first);
                            }
                          } else {
                            setSheet(() {
                              checking = false;
                              statusNote =
                                  'Still not shared by ${item.name}. On the patient app, open Visits → tap "Share Records with Doctor".';
                            });
                          }
                        },
                  style: ElevatedButton.styleFrom(backgroundColor: kPrimaryBlue),
                  icon: checking
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(CupertinoIcons.refresh, size: 16),
                  label: Text(checking ? 'Checking Access...' : 'Refresh Access Status'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allRoster = _buildRoster();
    final alerts = doctorAlertCount(widget.doctorId);

    final filtered = allRoster.where((p) {
      if (_query.trim().isNotEmpty &&
          !p.name.toLowerCase().contains(_query.trim().toLowerCase())) {
        return false;
      }
      if (_filter == 1) return p.nextVisit != null || p.pendingRequest != null;
      if (_filter == 2) return p.hasSharedRecords;
      return true;
    }).toList();

    return Container(
      color: kCard,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
              child: Row(
                children: [
                  Text('My Patients',
                      style: AppTheme.display(fontSize: 28, fontWeight: FontWeight.w700)),
                  const SizedBox(width: 8),
                  StatusPill(label: '${allRoster.length}', bg: kPrimaryBlueSoft, fg: kPrimaryBlue),
                  const Spacer(),
                  DoctorBellButton(alertCount: alerts, onTap: widget.onOpenNotifications),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: kCanvas,
                  hintText: 'Search patients...',
                  prefixIcon: const Icon(CupertinoIcons.search, size: 19, color: kInkBlack),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(CupertinoIcons.xmark_circle_fill, size: 18, color: kTextMuted),
                          onPressed: () => setState(() => _query = ''),
                        )
                      : null,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(30),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(30),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(30),
                    borderSide: const BorderSide(color: kPrimaryBlue, width: 1.5),
                  ),
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: kCanvas,
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Row(
                  children: [
                    _filterChip(0, 'All (${allRoster.length})'),
                    _filterChip(1, 'Upcoming'),
                    _filterChip(2, 'Shared'),
                  ],
                ),
              ),
            ),

            Expanded(
              child: filtered.isEmpty
                  ? EmptyStateBox(
                      icon: CupertinoIcons.person_2,
                      title: allRoster.isEmpty ? 'No patients yet' : 'No matching patients',
                      subtitle: allRoster.isEmpty
                          ? 'Patients who book appointments with you or share their records will appear here.'
                          : 'Try clearing your search or switching filters.',
                      accentColor: kPrimaryBlue,
                    )
                  : RefreshIndicator(
                      color: kPrimaryBlue,
                      onRefresh: _refresh,
                      child: ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(20, 2, 20, 112),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 14),
                        itemBuilder: (_, i) => _patientCard(filtered[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(int idx, String label) {
    final active = _filter == idx;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _filter = idx),
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: active ? kInkBlack : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: active ? Colors.white : kTextSub)),
        ),
      ),
    );
  }

  Widget _patientCard(_PatientRosterItem item) {
    final visit = item.nextVisit ?? item.pendingRequest ?? item.latestVisit;
    final (badgeLabel, badgeDot, badgeBg, badgeFg) = item.hasSharedRecords
        ? ('Records Shared', kMintText, kMintSoft, kMintText)
        : (item.pendingRequest != null
            ? ('Pending Request', kPeachText, kPeachSoft, kPeachText)
            : (item.nextVisit != null
                ? ('Upcoming Visit', kSkyText, kSkySoft, kSkyText)
                : ('Past Patient', kTextMuted, kCard, kTextSub)));

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kCanvas,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(color: badgeDot, shape: BoxShape.circle),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                badgeLabel,
                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: badgeFg),
                              ),
                            ],
                          ),
                        ),
                        if (visit != null && visit.consultationFee > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: kCard,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Text(
                              formatBdt(visit.consultationFee),
                              style: const TextStyle(
                                  fontSize: 11.5, fontWeight: FontWeight.w800, color: kTextDark),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(item.name, style: AppTheme.display(fontSize: 18, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      visit != null && visit.visitType.isNotEmpty
                          ? '${visit.visitType} • ${formatDay(visit.start)}'
                          : (visit != null ? formatDay(visit.start) : 'Shared health records'),
                      style: const TextStyle(fontSize: 13, color: kTextSub),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${two(item.appointmentCount)} Appointment${item.appointmentCount == 1 ? '' : 's'}',
                      style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w700, color: kTextDark),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ProfileAvatar(name: item.name, photoPath: item.photoPath, radius: 34),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: item.hasSharedRecords
                ? [
                    if (item.pendingRequest != null) ...[
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => _approvePending(item.pendingRequest!),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: kPrimaryBlue,
                            minimumSize: const Size(0, 44),
                          ),
                          child: const Text('Approve'),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ] else ...[
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => PrescriptionsScreen(patientId: item.patientId, isDoctor: true),
                            ),
                          ).then((_) {
                            if (mounted) setState(() {});
                          }),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: kInkBlack,
                            minimumSize: const Size(0, 44),
                          ),
                          child: const Text('Prescriptions'),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => _openRecordsSheet(item),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: kCard,
                          foregroundColor: kInkBlack,
                          minimumSize: const Size(0, 44),
                        ),
                        child: const Text('Records'),
                      ),
                    ),
                  ]
                : [
                    if (item.pendingRequest != null) ...[
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => _approvePending(item.pendingRequest!),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: kInkBlack,
                            minimumSize: const Size(0, 44),
                          ),
                          child: const Text('Approve'),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => _openVisitInfoSheet(item),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: kCard,
                          foregroundColor: kTextDark,
                          minimumSize: const Size(0, 44),
                        ),
                        child: const Text('Visit Info'),
                      ),
                    ),
                  ],
          ),
        ],
      ),
    );
  }
}
