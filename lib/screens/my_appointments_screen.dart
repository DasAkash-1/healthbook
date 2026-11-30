import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../services/auth_service.dart';
import '../services/clinic_store.dart';
import '../services/payment_service.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_ui.dart';
import '../widgets/reason_dialog.dart';
import 'doctor_directory_screen.dart';
import 'payment_history_screen.dart';

// patient er Black-Blue-White appointments screen (Obsidian upcoming + crisp white past)
class MyAppointmentsScreen extends StatefulWidget {
  const MyAppointmentsScreen({super.key});

  @override
  State<MyAppointmentsScreen> createState() => _MyAppointmentsScreenState();
}

class _MyAppointmentsScreenState extends State<MyAppointmentsScreen> {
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
        a.paymentStatus = 'refunded';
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Appointments'),
        actions: [
          if (user != null)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: IosCircleButton(
                icon: CupertinoIcons.creditcard,
                size: 38,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PaymentHistoryScreen(userId: user.id, isDoctor: false),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: all.isEmpty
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
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
              children: [
                if (upcoming.isNotEmpty) ...[
                  Row(
                    children: [
                      const Text('Upcoming', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      const SizedBox(width: 8),
                      StatusPill(label: '${upcoming.length}', bg: kPrimaryBlueSoft, fg: kPrimaryBlue),
                    ],
                  ),
                  const SizedBox(height: 12),
                  for (final a in upcoming) _upcomingCard(a),
                  const SizedBox(height: 14),
                ],
                if (past.isNotEmpty) ...[
                  const Text('Past & Others', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  for (final a in past) _pastCard(a),
                ],
              ],
            ),
    );
  }

  Widget _upcomingCard(Appointment a) {
    final doc = clinicStore.doctorById(a.doctorId);
    final canCancel = a.isActive && a.start.isAfter(DateTime.now());

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: kInkBlack,
        borderRadius: BorderRadius.circular(24),
      ),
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
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 12),
                ),
              ),
              _statusPill(a.status, onDark: true),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(formatDay(a.start),
                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
              const Spacer(),
              Text('${two(a.start.hour)}:${two(a.start.minute)}',
                  style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              ProfileAvatar(name: doc?.name ?? 'Dr', photoPath: doc?.profilePhotoPath, radius: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(doc?.name ?? 'Doctor',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
                    Text(
                      '${doc?.specialty ?? ''}${a.visitType.isNotEmpty ? ' • ${a.visitType}' : ''}',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.68), fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              if (a.isPaid)
                StatusPill(
                  label: 'Paid ${formatBdt(a.consultationFee)}',
                  bg: kPrimaryBlue,
                  fg: Colors.white,
                ),
            ],
          ),
          if (a.transactionId.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('Txn: ${a.transactionId} (${a.paymentMethod})',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.55), fontSize: 12)),
          ],
          if (a.approvalNote.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Doctor note: ${a.approvalNote}',
                style: const TextStyle(color: Color(0xFF93C5FD), fontSize: 12.5)),
          ],
          if (canCancel) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => _cancel(a),
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.08),
                  foregroundColor: Colors.white,
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
                  minimumSize: const Size(0, 42),
                ),
                child: Text(a.status == AppointmentStatus.approved ? 'Cancel Appointment' : 'Cancel Request'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _pastCard(Appointment a) {
    final doc = clinicStore.doctorById(a.doctorId);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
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
                        Text(doc?.name ?? 'Doctor', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                        Text(
                          '${doc?.specialty ?? ''} — ${formatDay(a.start)} • ${two(a.start.hour)}:${two(a.start.minute)}',
                          style: const TextStyle(fontSize: 12.5, color: kTextSub),
                        ),
                      ],
                    ),
                  ),
                  if (a.consultationFee > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                      decoration: BoxDecoration(color: kInkBlack, borderRadius: BorderRadius.circular(14)),
                      child: Text(
                        formatBdt(a.consultationFee),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5),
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
        ),
      ),
    );
  }

  Widget _statusPill(AppointmentStatus s, {bool onDark = false}) {
    final (label, bg, fg) = switch (s) {
      AppointmentStatus.pending => ('Pending', onDark ? Colors.white.withValues(alpha: 0.14) : kOrangeSoft, onDark ? Colors.white : kOrange),
      AppointmentStatus.approved => ('Approved', kBgSuccess, kTextSuccess),
      AppointmentStatus.rejected => ('Rejected', kBgDanger, kTextDanger),
      AppointmentStatus.cancelled => ('Cancelled', kCanvas, kTextMuted),
    };
    return StatusPill(label: label, bg: bg, fg: fg);
  }
}
