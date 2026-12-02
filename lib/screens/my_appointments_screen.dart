////
// [my_appointments_screen.dart] patient er Upcoming & Past appointments list — 1-tap Share Records with Doctor button ar Cancel + Automatic Refund flow
//
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/app_models.dart';
import '../services/auth_service.dart';
import '../services/clinic_store.dart';
import '../services/clinical_sync_service.dart';
import '../services/prescription_store.dart';
import '../services/payment_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_ui.dart';
import '../widgets/reason_dialog.dart';
import 'doctor_directory_screen.dart';
import 'payment_history_screen.dart';

// Unified Patient Appointments screen (matches Home, Health & Profile headers)
class MyAppointmentsScreen extends StatefulWidget {
  // bottom nav tab e thakle back button dekhabe na
  final bool isTab;
  const MyAppointmentsScreen({super.key, this.isTab = false});

  @override
  State<MyAppointmentsScreen> createState() => _MyAppointmentsScreenState();
}

class _MyAppointmentsScreenState extends State<MyAppointmentsScreen> {
  Future<void> _refresh() async {
    final user = authService.currentUser;
    if (user == null) return;
    await Future.wait([
      clinicStore.loadDoctors(),
      clinicStore.loadAppointmentsForUser(user.id, isDoctor: false),
      clinicalSyncService.loadForPatient(user.id, patientName: user.name, patientPhotoPath: user.profilePhotoPath),
    ]);
    if (mounted) setState(() {});
  }

  // approved appointment card thekei 1 tap e doctor k medical records share ba revoke kore
  ////
  // 1-tap medical record share/revoke logic
  //
  Future<void> _toggleShareRecords(Appointment a) async {
    final user = authService.currentUser;
    if (user == null) return;
    final shared = prescriptionStore.hasAccess(user.id, a.doctorId);
    try {
      if (shared) {
        prescriptionStore.revokeAccess(user.id, a.doctorId);
      } else {
        prescriptionStore.grantAccess(user.id, a.doctorId);
      }
      final err = await clinicalSyncService.setDoctorAccessInCloud(user.id, a.doctorId, grant: !shared);
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err ??
              (shared
                  ? 'Medical record access revoked for this doctor.'
                  : 'Records shared — doctor can now view history & prescribe medicines.')),
        ),
      );
    } on PrescriptionException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  String _fmtAmPm(DateTime dt) {
    final h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    return '${two(h12)}:${two(dt.minute)} ${dt.hour >= 12 ? 'PM' : 'AM'}';
  }

  ////
  // appointment cancel & automatic refund logic
  //
  Future<void> _cancel(Appointment a) async {
    final user = authService.currentUser;
    if (user == null) return;

    var reason = '';
    if (a.status == AppointmentStatus.approved) {
      final picked = await askForReason(
        context,
        title: 'Cancel this appointment?',
        message: a.isPaid
            ? 'Tell the doctor why you are cancelling. Your fee will be refunded automatically.'
            : 'This appointment is approved. Please tell the doctor why you are cancelling.',
        options: kPatientCancelReasons,
        confirmLabel: 'Cancel appointment',
      );
      if (picked == null || !mounted) return;
      reason = picked;
    } else {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Cancel this request?'),
          content: Text(a.isPaid
              ? 'The slot will be released and your payment will be refunded.'
              : 'The slot will be released for other patients.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Cancel', style: TextStyle(color: kTextDanger)),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }

    try {
      clinicStore.cancelAppointment(a.id, user.id, reason: reason);
      if (a.isPaid) {
        await paymentService.refundForAppointment(
          a.id,
          reason: reason.isEmpty ? 'Cancelled by patient' : reason,
        );
        await clinicStore.updateAppointmentPayment(a.id, paymentStatus: 'refunded');
      }
      if (!mounted) return;
      setState(() {});
      if (a.isRefunded) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Appointment cancelled & payment refunded.')),
        );
      }
    } on BookingException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = authService.currentUser;
    final all = user == null ? <Appointment>[] : clinicStore.appointmentsForPatient(user.id);
    final now = DateTime.now();
    final upcoming = all.where((a) => a.isUpcomingAt(now)).toList();
    final past = all.where((a) => !a.isUpcomingAt(now)).toList();
    final showBack = !widget.isTab && Navigator.canPop(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
      backgroundColor: kCard,
      body: SafeArea(
        child: Column(
          children: [
            // Unified Page Header (shows < Back only when pushed from booking, otherwise matches tabs!)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
              child: Row(
                children: [
                  if (showBack) ...[
                    IosCircleButton(
                      icon: CupertinoIcons.chevron_back,
                      onTap: () => Navigator.pop(context),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Text('Appointments', style: AppTheme.pageTitle()),
                  ),
                  if (user != null)
                    IosCircleButton(
                      icon: CupertinoIcons.creditcard,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PaymentHistoryScreen(userId: user.id, isDoctor: false),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            Expanded(
              child: all.isEmpty
                  ? EmptyStateBox(
                      icon: CupertinoIcons.calendar,
                      title: 'No appointments yet',
                      subtitle: 'Find a verified specialist and pick a 20-minute slot.',
                      actionLabel: 'Find a Doctor',
                      onAction: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const DoctorDirectoryScreen()),
                      ).then((_) {
                        if (mounted) setState(() {});
                      }),
                    )
                  : RefreshIndicator(
                      color: kPrimaryBlue,
                      onRefresh: _refresh,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 112),
                      children: [
                        if (upcoming.isNotEmpty) ...[
                          Row(
                            children: [
                              Text('Upcoming', style: AppTheme.sectionTitle()),
                              const SizedBox(width: 8),
                              StatusPill(
                                label: '${upcoming.length}',
                                bg: kPrimaryBlueSoft,
                                fg: kPrimaryBlue,
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          for (final a in upcoming) _upcomingCard(a),
                          const SizedBox(height: 12),
                        ],
                        if (past.isNotEmpty) ...[
                          Text('Past & Others', style: AppTheme.sectionTitle()),
                          const SizedBox(height: 12),
                          for (final a in past) _pastCard(a),
                        ],
                      ],
                      ),
                    ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _upcomingCard(Appointment a) {
    final doc = clinicStore.doctorById(a.doctorId);
    final canCancel = a.isActive && a.start.isAfter(DateTime.now());

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: kPrimaryBlue.withValues(alpha: 0.14),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: Container(
          decoration: const BoxDecoration(
            gradient: AppTheme.electricBlueGradient,
          ),
          child: Stack(
            children: [
              Positioned(
                right: -34,
                top: -38,
                child: Container(
                  width: 144,
                  height: 144,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  doc?.chamberAddress.isNotEmpty == true ? doc!.chamberAddress : 'Scheduled Visit',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12),
                ),
              ),
              _statusPill(a.status, onDark: true),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                formatDay(a.start),
                style: AppTheme.display(fontSize: 22, fontWeight: FontWeight.w700, color: Colors.white),
              ),
              const Spacer(),
              Text(
                _fmtAmPm(a.start),
                style: AppTheme.display(fontSize: 19, fontWeight: FontWeight.w700, color: Colors.white),
              ),
            ],
          ),
          const SizedBox(height: 14),
          GlassSurface.tinted(
            tintColor: kPrimaryBlue,
            onDark: true,
            borderRadius: 18,
            blur: 16,
            padding: const EdgeInsets.all(11),
            child: Row(
              children: [
                ProfileAvatar(name: doc?.name ?? 'Dr', photoPath: doc?.profilePhotoPath, radius: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        doc?.name ?? 'Doctor',
                        style: AppTheme.display(fontSize: 15.5, fontWeight: FontWeight.w700, color: Colors.white),
                      ),
                      Text(
                        '${doc?.specialty ?? ''}${a.visitType.isNotEmpty ? ' • ${a.visitType}' : ''}',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.84), fontSize: 12),
                      ),
                    ],
                  ),
                ),
                if (a.isPaid)
                  ////
                  // paid consultation fee pill (obsidian glass)
                  //
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: obsidianBoxDecoration(radius: 14),
                    child: Text(
                      formatBdt(a.consultationFee),
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                  //
              ],
            ),
          ),
          if (a.transactionId.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Receipt: ${a.transactionId} (${a.paymentMethod})',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12),
            ),
          ],
          if (a.approvalNote.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Doctor note: ${a.approvalNote}',
              style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ],
          if (a.status == AppointmentStatus.approved) ...[
            const SizedBox(height: 14),
            Builder(builder: (_) {
              final uid = authService.currentUser?.id ?? '';
              final shared = uid.isNotEmpty && prescriptionStore.hasAccess(uid, a.doctorId);
              return GlassPillButton(
                label: shared ? 'Records Shared ✓' : 'Share Records with Doctor',
                icon: shared ? CupertinoIcons.checkmark_shield_fill : CupertinoIcons.shield_lefthalf_fill,
                tintColor: kPrimaryBlue,
                primary: true,
                height: 42,
                onTap: () => _toggleShareRecords(a),
              );
            }),
          ],
          if (canCancel) ...[
            const SizedBox(height: 10),
            GlassPillButton(
              label: a.status == AppointmentStatus.approved
                  ? 'Cancel Appointment'
                  : 'Cancel Request',
              primary: false,
              height: 42,
              onTap: () => _cancel(a),
            ),
          ],
        ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pastCard(Appointment a) {
    final doc = clinicStore.doctorById(a.doctorId);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kCanvas,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: kBorder.withValues(alpha: 0.75)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ProfileAvatar(name: doc?.name ?? 'Dr', photoPath: doc?.profilePhotoPath, radius: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(doc?.name ?? 'Doctor',
                        style: AppTheme.display(fontSize: 15.5, fontWeight: FontWeight.w700)),
                    Text(
                      '${doc?.specialty ?? ''} — ${formatDay(a.start)} • ${_fmtAmPm(a.start)}',
                      style: const TextStyle(fontSize: 12.5, color: kTextSub),
                    ),
                  ],
                ),
              ),
              if (a.consultationFee > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: obsidianBoxDecoration(radius: 14),
                  child: Text(
                    formatBdt(a.consultationFee),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              _statusPill(a.status),
              if (a.isRefunded) const StatusPill(label: 'Refunded', bg: kOrangeSoft, fg: kOrange),
            ],
          ),
          if (a.reason.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('Reason: ${a.reason}', style: const TextStyle(fontSize: 12.5, color: kTextSub)),
          ],
        ],
      ),
    );
  }

  Widget _statusPill(AppointmentStatus s, {bool onDark = false}) {
    if (onDark) {
      final label = switch (s) {
        AppointmentStatus.pending => 'Pending',
        AppointmentStatus.approved => 'Confirmed',
        AppointmentStatus.rejected => 'Rejected',
        AppointmentStatus.cancelled => 'Cancelled',
      };
      return GlassSurface.dark(
        borderRadius: 16,
        blur: 16,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }
    final (label, bg, fg) = switch (s) {
      AppointmentStatus.pending => ('Pending', kOrangeSoft, kOrange),
      AppointmentStatus.approved => ('Approved', kBgSuccess, kTextSuccess),
      AppointmentStatus.rejected => ('Rejected', kBgDanger, kTextDanger),
      AppointmentStatus.cancelled => ('Cancelled', kCard, kTextMuted),
    };
    return StatusPill(label: label, bg: bg, fg: fg);
  }
}
