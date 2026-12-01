import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../services/clinic_store.dart';
import '../services/payment_service.dart';
import '../services/prescription_store.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_ui.dart';
import '../widgets/approval_note_dialog.dart';
import '../widgets/reason_dialog.dart';
import 'prescriptions_screen.dart';

// Doctor Notifications Hub — Booking Requests, Upcoming Patient Reminders & Recent Updates
class DoctorNotificationsScreen extends StatefulWidget {
  final String doctorId;
  final int initialFilter; // 0 = All, 1 = Requests, 2 = Reminders

  const DoctorNotificationsScreen({
    super.key,
    required this.doctorId,
    this.initialFilter = 0,
  });

  @override
  State<DoctorNotificationsScreen> createState() =>
      _DoctorNotificationsScreenState();
}

class _DoctorNotificationsScreenState extends State<DoctorNotificationsScreen> {
  late int _filter = widget.initialFilter;

  String _formatAmPm(DateTime dt) {
    final h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    return '${two(h12)}:${two(dt.minute)} ${dt.hour >= 12 ? 'PM' : 'AM'}';
  }

  String _relativeTiming(DateTime start, DateTime now) {
    final diff = start.difference(now);
    if (diff.inMinutes <= 0) return 'Starting now';
    if (diff.inMinutes < 60) return 'In ${diff.inMinutes} min';
    if (start.year == now.year &&
        start.month == now.month &&
        start.day == now.day) {
      return 'Today • ${_formatAmPm(start)}';
    }
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    if (start.year == tomorrow.year &&
        start.month == tomorrow.month &&
        start.day == tomorrow.day) {
      return 'Tomorrow • ${_formatAmPm(start)}';
    }
    return '${formatDay(start)} • ${_formatAmPm(start)}';
  }

  Future<void> _approve(Appointment a) async {
    final note = await askForApprovalNote(
      context,
      patientName: a.patientName.isEmpty ? 'The patient' : a.patientName,
      when: '${formatDay(a.start)} • ${_formatAmPm(a.start)}',
    );
    if (!mounted || note == null) return;
    try {
      clinicStore.approveAppointment(a.id, widget.doctorId, note: note);
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Approved appointment for ${a.patientName}.')),
      );
    } on BookingException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _reject(Appointment a) async {
    final reason = await askForReason(
      context,
      title: 'Decline this request?',
      message: a.isPaid
          ? 'The patient will see your reason and receive an automatic 100% refund.'
          : 'The patient will see your reason.',
      options: kDoctorRejectReasons,
      confirmLabel: 'Decline',
    );
    if (!mounted || reason == null) return;
    try {
      clinicStore.rejectAppointment(a.id, widget.doctorId, reason: reason);
      if (a.isPaid) {
        await paymentService.refundForAppointment(a.id, reason: reason);
        a.paymentStatus = 'refunded';
      }
      if (!mounted) return;
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(a.isRefunded
              ? 'Request declined & patient fee refunded.'
              : 'Request declined.'),
        ),
      );
    } on BookingException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  void _showGuideSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: kCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => Padding(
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
            const Text('Notifications & Reminders',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kTextDark)),
            const SizedBox(height: 10),
            const Text(
              '• Booking Requests appear instantly when a patient books and pays for an open slot.\n'
              '• Upcoming Reminders track approved patient visits in chronological order so you never miss a session.\n'
              '• Cancelled slots show the patient\'s note and reopen automatically on your schedule.',
              style: TextStyle(fontSize: 13.5, color: kTextSub, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final all = clinicStore.appointmentsForDoctor(widget.doctorId);

    final requests = all
        .where((a) => a.status == AppointmentStatus.pending && a.end.isAfter(now))
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));

    final reminders = all
        .where((a) => a.status == AppointmentStatus.approved && a.end.isAfter(now))
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));

    final cancelled = all
        .where((a) => a.status == AppointmentStatus.cancelled && a.end.isAfter(now))
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));

    final showRequests = _filter == 0 || _filter == 1;
    final showReminders = _filter == 0 || _filter == 2;
    final hasAny = (showRequests && requests.isNotEmpty) ||
        (showReminders && reminders.isNotEmpty) ||
        (_filter == 0 && cancelled.isNotEmpty);

    return Scaffold(
      backgroundColor: kCanvas,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
              child: Row(
                children: [
                  IosCircleButton(
                    icon: CupertinoIcons.chevron_back,
                    onTap: () => Navigator.pop(context),
                  ),
                  const Expanded(
                    child: Text(
                      'Notifications',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: kTextDark,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  IosCircleButton(
                    icon: CupertinoIcons.ellipsis,
                    onTap: _showGuideSheet,
                  ),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: kCard,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: kBorder),
                ),
                child: Row(
                  children: [
                    _filterPill(0, 'All (${requests.length + reminders.length})'),
                    _filterPill(1, 'Requests (${requests.length})'),
                    _filterPill(2, 'Reminders (${reminders.length})'),
                  ],
                ),
              ),
            ),

            Expanded(
              child: !hasAny
                  ? EmptyStateBox(
                      icon: CupertinoIcons.bell,
                      title: _filter == 1
                          ? 'No pending requests'
                          : (_filter == 2
                              ? 'No upcoming reminders'
                              : 'All caught up'),
                      subtitle:
                          'New patient booking requests and upcoming visit reminders will appear here.',
                      accentColor: kIndigoDark,
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(20, 2, 20, 28),
                      children: [
                        if (showRequests && requests.isNotEmpty) ...[
                          _sectionTitle('Booking Requests', requests.length, kIndigoAccent),
                          const SizedBox(height: 10),
                          for (final a in requests) _requestCard(a),
                          const SizedBox(height: 16),
                        ],
                        if (showReminders && reminders.isNotEmpty) ...[
                          _sectionTitle('Patient Reminders', reminders.length, kIndigoDark),
                          const SizedBox(height: 10),
                          for (final a in reminders) _reminderCard(a, now),
                          const SizedBox(height: 16),
                        ],
                        if (_filter == 0 && cancelled.isNotEmpty) ...[
                          _sectionTitle('Cancelled Visits', cancelled.length, kTextMuted),
                          const SizedBox(height: 10),
                          for (final a in cancelled) _cancelledCard(a),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterPill(int idx, String label) {
    final active = _filter == idx;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _filter = idx),
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: active ? kIndigoDark : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: active ? Colors.white : kTextSub,
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String title, int count, Color badgeColor) => Row(
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: kTextDark,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                color: badgeColor,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      );

  Widget _requestCard(Appointment a) {
    final name = a.patientName.isEmpty ? 'Patient' : a.patientName;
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
                  ProfileAvatar(name: name, radius: 22),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name,
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 15.5, color: kTextDark)),
                        const SizedBox(height: 2),
                        Text(
                          '${formatDay(a.start)} • ${_formatAmPm(a.start)}',
                          style: const TextStyle(
                              fontSize: 13, color: kIndigoAccent, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                  if (a.consultationFee > 0)
                    StatusPill(
                      label: a.isPaid
                          ? '${formatBdt(a.consultationFee)} • Paid'
                          : formatBdt(a.consultationFee),
                      bg: a.isPaid ? kIndigoSoft : kCanvas,
                      fg: a.isPaid ? kIndigoDark : kTextSub,
                    ),
                ],
              ),
              if (a.visitType.isNotEmpty || a.note.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: kCanvas,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (a.visitType.isNotEmpty)
                        Text(
                          'Visit type: ${a.visitType}',
                          style: const TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w700, color: kTextDark),
                        ),
                      if (a.note.isNotEmpty) ...[
                        if (a.visitType.isNotEmpty) const SizedBox(height: 3),
                        Text(
                          a.note,
                          style: const TextStyle(fontSize: 12.5, color: kTextSub, height: 1.35),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _reject(a),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kTextDanger,
                        minimumSize: const Size(0, 42),
                      ),
                      child: const Text('Decline'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => _approve(a),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: kIndigoDark,
                        minimumSize: const Size(0, 42),
                      ),
                      child: const Text('Approve'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _reminderCard(Appointment a, DateTime now) {
    final name = a.patientName.isEmpty ? 'Patient' : a.patientName;
    final hasAccess = prescriptionStore.hasAccess(a.patientId, widget.doctorId);
    final isToday = a.start.year == now.year &&
        a.start.month == now.month &&
        a.start.day == now.day;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: hasAccess
              ? () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PrescriptionsScreen(
                        patientId: a.patientId,
                        isDoctor: true,
                      ),
                    ),
                  ).then((_) {
                    if (mounted) setState(() {});
                  })
              : null,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                ProfileAvatar(name: name, radius: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              name,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 15, color: kTextDark),
                            ),
                          ),
                          StatusPill(
                            label: _relativeTiming(a.start, now),
                            bg: isToday ? kOrangeSoft : kIndigoSoft,
                            fg: isToday ? kOrange : kIndigoDark,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${a.visitType.isNotEmpty ? a.visitType : 'Consultation'} • ${formatSlot(a.start)}',
                        style: const TextStyle(fontSize: 13, color: kTextSub),
                      ),
                      if (hasAccess) ...[
                        const SizedBox(height: 6),
                        const Row(
                          children: [
                            Icon(CupertinoIcons.doc_text, size: 13.5, color: kIndigoAccent),
                            SizedBox(width: 4),
                            Text(
                              'Tap to open prescriptions & records',
                              style: TextStyle(
                                  fontSize: 12, color: kIndigoAccent, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _cancelledCard(Appointment a) {
    final name = a.patientName.isEmpty ? 'Patient' : a.patientName;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(CupertinoIcons.xmark_circle_fill, color: kTextMuted, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$name cancelled ${formatDay(a.start)} • ${_formatAmPm(a.start)}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 13.5, color: kTextDark),
                    ),
                    if (a.reason.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text('Reason: ${a.reason}',
                          style: const TextStyle(fontSize: 12.5, color: kTextSub)),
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
}
