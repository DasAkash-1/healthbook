import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../services/auth_service.dart';
import '../services/clinic_store.dart';
import '../services/payment_service.dart';
import '../services/prescription_store.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_ui.dart';
import '../widgets/approval_note_dialog.dart';
import '../widgets/reason_dialog.dart';
import 'doctor_notifications_screen.dart';
import 'doctor_patients_tab.dart';
import 'doctor_schedule_tab.dart';
import 'edit_profile_screen.dart';
import 'login_screen.dart';
import 'payment_history_screen.dart';
import 'prescriptions_screen.dart';

// Shared doctor helpers used by Schedule & Patients tabs
String formatDoctorAmPm(DateTime dt) {
  final h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  return '${two(h12)}:${two(dt.minute)} ${dt.hour >= 12 ? 'PM' : 'AM'}';
}

int doctorAlertCount(String doctorId) {
  final now = DateTime.now();
  int count = 0;
  for (final a in clinicStore.appointmentsForDoctor(doctorId)) {
    if (a.status == AppointmentStatus.pending && a.end.isAfter(now)) {
      count++;
    } else if (a.status == AppointmentStatus.approved &&
        a.end.isAfter(now) &&
        a.start.year == now.year &&
        a.start.month == now.month &&
        a.start.day == now.day) {
      count++;
    }
  }
  return count;
}

int _totalDoctorPatients(String doctorId) {
  final ids = <String>{...prescriptionStore.patientsGrantingAccess(doctorId)};
  for (final a in clinicStore.appointmentsForDoctor(doctorId)) {
    if (a.patientId.isNotEmpty) ids.add(a.patientId);
  }
  return ids.length;
}

// Reusable Notification Bell with live unread dot badge
class DoctorBellButton extends StatelessWidget {
  final int alertCount;
  final VoidCallback onTap;

  const DoctorBellButton({
    super.key,
    required this.alertCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        IosCircleButton(icon: CupertinoIcons.bell, onTap: onTap),
        if (alertCount > 0)
          Positioned(
            right: 2,
            top: 2,
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: kTextDanger,
                shape: BoxShape.circle,
                border: Border.all(color: kCard, width: 1.8),
              ),
            ),
          ),
      ],
    );
  }
}

// Dark Indigo - White Doctor Portal Shell (Home, Schedule, Patients, Profile)
class DoctorHomePage extends StatefulWidget {
  const DoctorHomePage({super.key});

  @override
  State<DoctorHomePage> createState() => _DoctorHomePageState();
}

class _DoctorHomePageState extends State<DoctorHomePage> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _syncEarnings();
  }

  Future<void> _syncEarnings() async {
    final id = authService.currentUser?.id;
    if (id == null) return;
    await paymentService.loadPaymentsForUser(userId: id, isDoctor: true);
    if (mounted) setState(() {});
  }

  Future<void> _openNotifications(String doctorId, {int initialFilter = 0}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DoctorNotificationsScreen(
          doctorId: doctorId,
          initialFilter: initialFilter,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final doctorId = authService.currentUser?.id ?? '';

    final body = switch (_tab) {
      0 => _DashboardTab(
          doctorId: doctorId,
          onSwitchTab: (i) => setState(() => _tab = i),
          onOpenNotifications: ({int initialFilter = 0}) =>
              _openNotifications(doctorId, initialFilter: initialFilter),
        ),
      1 => DoctorScheduleTab(
          doctorId: doctorId,
          onOpenNotifications: () => _openNotifications(doctorId),
        ),
      2 => DoctorPatientsTab(
          doctorId: doctorId,
          onOpenNotifications: () => _openNotifications(doctorId),
        ),
      _ => _ProfileTab(doctorId: doctorId),
    };

    return Scaffold(
      extendBody: true,
      backgroundColor: kCanvas,
      body: body,
      bottomNavigationBar: FloatingIosNavBar(
        currentIndex: _tab,
        activeColor: kIndigoAccent,
        onTap: (i) => setState(() => _tab = i),
        items: const [
          (icon: CupertinoIcons.house, activeIcon: CupertinoIcons.house_fill, label: 'Home'),
          (icon: CupertinoIcons.calendar, activeIcon: CupertinoIcons.calendar, label: 'Schedule'),
          (icon: CupertinoIcons.person_2, activeIcon: CupertinoIcons.person_2_fill, label: 'Patients'),
          (icon: CupertinoIcons.person, activeIcon: CupertinoIcons.person_fill, label: 'Profile'),
        ],
      ),
    );
  }
}

// ---------------- DASHBOARD TAB ----------------

class _DashboardTab extends StatefulWidget {
  final String doctorId;
  final ValueChanged<int> onSwitchTab;
  final Future<void> Function({int initialFilter}) onOpenNotifications;

  const _DashboardTab({
    required this.doctorId,
    required this.onSwitchTab,
    required this.onOpenNotifications,
  });

  @override
  State<_DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends State<_DashboardTab> {
  int _queueTab = 0;

  Future<void> _approve(Appointment a) async {
    final note = await askForApprovalNote(
      context,
      patientName: a.patientName.isEmpty ? 'The patient' : a.patientName,
      when: '${formatDay(a.start)} • ${formatDoctorAmPm(a.start)}',
    );
    if (!mounted || note == null) return;
    try {
      clinicStore.approveAppointment(a.id, widget.doctorId, note: note);
      setState(() {});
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
      if (mounted) setState(() {});
    } on BookingException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = authService.currentUser;
    final doc = clinicStore.doctorById(widget.doctorId);
    final summary = clinicStore.summaryForDoctor(widget.doctorId);
    final alerts = doctorAlertCount(widget.doctorId);
    final patientTotal = _totalDoctorPatients(widget.doctorId);
    final now = DateTime.now();
    final openToday = clinicStore
        .availableSlotsOn(widget.doctorId, DateTime(now.year, now.month, now.day))
        .length;

    final all = clinicStore.appointmentsForDoctor(widget.doctorId);
    final pending = all.where((a) => a.status == AppointmentStatus.pending).toList();
    final approved = all.where((a) => a.status == AppointmentStatus.approved).toList();
    final cancelled = all
        .where((a) => a.status == AppointmentStatus.cancelled && a.end.isAfter(now))
        .toList();

    final shownQueue = switch (_queueTab) { 0 => pending, 1 => approved, _ => cancelled };

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [0.0, 0.30, 1.0],
          colors: [Color(0xFFE7ECFB), kCanvas, kCanvas],
        ),
      ),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
          children: [
            Row(
              children: [
                GestureDetector(
                  onTap: () => widget.onSwitchTab(3),
                  child: ProfileAvatar(
                    name: doc?.name ?? user?.name ?? 'Dr',
                    photoPath: (doc?.profilePhotoPath.isNotEmpty == true)
                        ? doc!.profilePhotoPath
                        : user?.profilePhotoPath,
                    radius: 23,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Welcome back',
                          style: TextStyle(fontSize: 12.5, color: kTextSub, fontWeight: FontWeight.w600)),
                      Text(
                        doc?.name ?? user?.name ?? 'Doctor',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w800, color: kTextDark, letterSpacing: -0.3),
                      ),
                    ],
                  ),
                ),
                DoctorBellButton(alertCount: alerts, onTap: () => widget.onOpenNotifications()),
              ],
            ),
            const SizedBox(height: 18),

            _nextVisitCard(summary.nextVisit),
            const SizedBox(height: 16),

            Row(
              children: [
                Expanded(
                  child: _bentoTile(
                    label: 'Visits Today',
                    value: '${summary.visitsToday}',
                    sub: 'Scheduled sessions',
                    icon: CupertinoIcons.calendar_today,
                    highlighted: false,
                    onTap: () => widget.onSwitchTab(1),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _bentoTile(
                    label: 'Requests',
                    value: '${summary.pendingRequests}',
                    sub: summary.pendingRequests > 0 ? 'Needs approval' : 'All reviewed',
                    icon: CupertinoIcons.bell_fill,
                    highlighted: summary.pendingRequests > 0,
                    onTap: () => widget.onOpenNotifications(initialFilter: 1),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _bentoTile(
                    label: 'My Patients',
                    value: '$patientTotal',
                    sub: 'Active roster',
                    icon: CupertinoIcons.person_2_fill,
                    highlighted: false,
                    onTap: () => widget.onSwitchTab(2),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _bentoTile(
                    label: 'Open Today',
                    value: '$openToday',
                    sub: 'Bookable slots',
                    icon: CupertinoIcons.clock_fill,
                    highlighted: false,
                    onTap: () => widget.onSwitchTab(1),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),

            SectionHeader(
              title: 'Appointments',
              actionLabel: 'Notifications',
              actionColor: kIndigoAccent,
              onAction: () => widget.onOpenNotifications(),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: kCard,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: kBorder),
              ),
              child: Row(
                children: [
                  _queuePill(0, 'Pending (${pending.length})'),
                  _queuePill(1, 'Approved (${approved.length})'),
                  _queuePill(2, 'Cancelled (${cancelled.length})'),
                ],
              ),
            ),
            const SizedBox(height: 14),

            if (shownQueue.isEmpty)
              EmptyStateBox(
                icon: _queueTab == 0 ? CupertinoIcons.checkmark_seal : CupertinoIcons.calendar,
                title: _queueTab == 0
                    ? 'No pending requests'
                    : (_queueTab == 1 ? 'No approved visits yet' : 'No cancelled visits'),
                subtitle: _queueTab == 0
                    ? 'Open slots in the Schedule tab so patients can book and pay.'
                    : 'Appointments in this category will appear here.',
                actionLabel: _queueTab == 0 ? 'Manage Schedule' : null,
                onAction: _queueTab == 0 ? () => widget.onSwitchTab(1) : null,
                accentColor: kIndigoDark,
              )
            else
              for (final a in shownQueue) _appointmentCard(a),
          ],
        ),
      ),
    );
  }

  Widget _nextVisitCard(Appointment? next) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [kIndigoDark, kIndigoMid],
        ),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: kIndigoDark.withValues(alpha: 0.16),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: next == null
          ? Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('UPCOMING SESSION',
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.65),
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.0)),
                      const SizedBox(height: 6),
                      const Text('No upcoming visits yet',
                          style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text('Open your daily slots so patients can book with you.',
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 13)),
                      const SizedBox(height: 14),
                      ElevatedButton(
                        onPressed: () => widget.onSwitchTab(1),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: kIndigoDark,
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                        ),
                        child: const Text('Open Schedule'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                const Icon(CupertinoIcons.calendar_badge_plus, color: Colors.white, size: 40),
              ],
            )
          : InkWell(
              onTap: () => widget.onOpenNotifications(initialFilter: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('NEXT PATIENT VISIT',
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.68),
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.0)),
                      const Spacer(),
                      if (next.isPaid)
                        const StatusPill(label: 'Paid', bg: kIndigoAccent, fg: Colors.white),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      ProfileAvatar(name: next.patientName.isEmpty ? 'Patient' : next.patientName, radius: 23),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(next.patientName.isEmpty ? 'Patient' : next.patientName,
                                style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                            Text(next.visitType.isNotEmpty ? next.visitType : 'Consultation',
                                style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 13)),
                          ],
                        ),
                      ),
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(CupertinoIcons.arrow_up_right, color: Colors.white, size: 18),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.11),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        const Icon(CupertinoIcons.calendar, size: 15, color: Colors.white),
                        const SizedBox(width: 7),
                        Text(formatDay(next.start),
                            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
                        const Spacer(),
                        const Icon(CupertinoIcons.clock, size: 15, color: Colors.white),
                        const SizedBox(width: 6),
                        Text(formatDoctorAmPm(next.start),
                            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _bentoTile({
    required String label,
    required String value,
    required String sub,
    required IconData icon,
    required bool highlighted,
    required VoidCallback onTap,
  }) {
    return Material(
      color: highlighted ? kIndigoAccent : kCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: highlighted ? BorderSide.none : const BorderSide(color: kBorder),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 19, color: highlighted ? Colors.white : kIndigoDark),
                  const Spacer(),
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: highlighted ? Colors.white.withValues(alpha: 0.2) : kCanvas,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(CupertinoIcons.arrow_up_right,
                        size: 14, color: highlighted ? Colors.white : kInkBlack),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(value,
                  style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                      color: highlighted ? Colors.white : kTextDark,
                      letterSpacing: -0.6)),
              const SizedBox(height: 2),
              Text(label,
                  style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: highlighted ? Colors.white : kTextDark)),
              Text(sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 11.5,
                      color: highlighted ? Colors.white.withValues(alpha: 0.8) : kTextMuted)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _queuePill(int idx, String label) {
    final active = _queueTab == idx;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _queueTab = idx),
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: active ? kIndigoDark : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Text(label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: active ? Colors.white : kTextSub)),
        ),
      ),
    );
  }

  Widget _appointmentCard(Appointment a) {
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
                  ProfileAvatar(name: name, radius: 21),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name,
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 15.5, color: kTextDark)),
                        Text('${formatDay(a.start)} • ${formatDoctorAmPm(a.start)}',
                            style: const TextStyle(
                                fontSize: 12.5, color: kTextSub, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                  if (a.consultationFee > 0)
                    StatusPill(
                      label: a.isPaid
                          ? '${formatBdt(a.consultationFee)} • Paid'
                          : (a.isRefunded ? 'Refunded' : formatBdt(a.consultationFee)),
                      bg: a.isPaid ? kIndigoDark : (a.isRefunded ? kOrangeSoft : kIndigoSoft),
                      fg: a.isPaid ? Colors.white : (a.isRefunded ? kOrange : kIndigoDark),
                    ),
                ],
              ),
              if (a.visitType.isNotEmpty || a.note.isNotEmpty) ...[
                const SizedBox(height: 10),
                if (a.visitType.isNotEmpty)
                  Text('Visit: ${a.visitType}',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: kTextDark)),
                if (a.note.isNotEmpty)
                  Text('Note: ${a.note}', style: const TextStyle(fontSize: 12.5, color: kTextSub)),
              ],
              if (a.status == AppointmentStatus.pending) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _reject(a),
                        style: OutlinedButton.styleFrom(
                            foregroundColor: kTextDanger, minimumSize: const Size(0, 42)),
                        child: const Text('Decline'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => _approve(a),
                        style: ElevatedButton.styleFrom(
                            backgroundColor: kIndigoDark, minimumSize: const Size(0, 42)),
                        child: const Text('Approve'),
                      ),
                    ),
                  ],
                ),
              ],
              if (a.status == AppointmentStatus.approved) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    const StatusPill(label: 'Approved', bg: kBgSuccess, fg: kTextSuccess),
                    const Spacer(),
                    if (prescriptionStore.hasAccess(a.patientId, widget.doctorId))
                      TextButton(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PrescriptionsScreen(patientId: a.patientId, isDoctor: true),
                          ),
                        ).then((_) {
                          if (mounted) setState(() {});
                        }),
                        style: TextButton.styleFrom(foregroundColor: kIndigoAccent),
                        child: const Text('Open Records'),
                      ),
                  ],
                ),
              ],
              if (a.status == AppointmentStatus.cancelled && a.reason.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Reason: ${a.reason}', style: const TextStyle(fontSize: 12.5, color: kTextSub)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------- DOCTOR PROFILE TAB ----------------

class _ProfileTab extends StatefulWidget {
  final String doctorId;
  const _ProfileTab({required this.doctorId});

  @override
  State<_ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<_ProfileTab> {
  String _emailOf(AppUser u) => u.email.isNotEmpty ? u.email : u.id;

  Future<void> _openEditProfile(AppUser user, Doctor? doc) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => EditProfileScreen(user: user, doctor: doc)),
    );
    if (saved == true && mounted) setState(() {});
  }

  Future<void> _changePassword(String email) async {
    final cur = TextEditingController();
    final next = TextEditingController();
    final conf = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Change Password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: cur, obscureText: true, decoration: const InputDecoration(labelText: 'Current Password')),
            const SizedBox(height: 10),
            TextField(controller: next, obscureText: true, decoration: const InputDecoration(labelText: 'New Password')),
            const SizedBox(height: 10),
            TextField(controller: conf, obscureText: true, decoration: const InputDecoration(labelText: 'Confirm Password')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: kIndigoDark),
            onPressed: () async {
              if (next.text != conf.text) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text('New passwords do not match.')),
                );
                return;
              }
              try {
                await authService.changePassword(
                  email: email,
                  currentPassword: cur.text,
                  newPassword: next.text,
                );
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Password changed successfully.')),
                );
              } on AuthException catch (e) {
                if (!ctx.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
              }
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
    cur.dispose();
    next.dispose();
    conf.dispose();
  }

  void _showPolicySheet() {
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
            const Text('Clinical & Payout Policy',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kTextDark)),
            const SizedBox(height: 10),
            const Text(
              '• Keep your chamber address, consultation hours, and photo updated — patients see the exact same photo in directory cards and your full profile.\n'
              '• Declining a paid request automatically refunds the patient and updates your settled earnings.',
              style: TextStyle(fontSize: 13.5, color: kTextSub, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  void _logout() {
    authService.logout();
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  Widget _settingsRow({
    required IconData icon,
    required String title,
    String? trailingText,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        child: Row(
          children: [
            Icon(icon, size: 21, color: kIndigoDark),
            const SizedBox(width: 14),
            Expanded(
              child: Text(title,
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: kTextDark)),
            ),
            if (trailingText != null && trailingText.isNotEmpty) ...[
              Text(trailingText,
                  style: const TextStyle(fontSize: 13, color: kTextMuted, fontWeight: FontWeight.w600)),
              const SizedBox(width: 6),
            ],
            const Icon(CupertinoIcons.chevron_right, size: 16, color: kTextMuted),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = authService.currentUser;
    if (user == null) return const SizedBox.shrink();
    final doc = clinicStore.doctorById(widget.doctorId);
    final verified = clinicStore.isVerified(widget.doctorId);
    final email = _emailOf(user);
    final earnings = paymentService.totalEarningsForDoctor(widget.doctorId);
    final photo = (doc?.profilePhotoPath.isNotEmpty == true)
        ? doc!.profilePhotoPath
        : user.profilePhotoPath;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 108),
        children: [
          Row(
            children: [
              const Text('Profile',
                  style: TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w800, color: kTextDark, letterSpacing: -0.4)),
              const Spacer(),
              GestureDetector(
                onTap: _logout,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  child: Text('Logout',
                      style: TextStyle(color: kTextDanger, fontSize: 14.5, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          Center(
            child: Column(
              children: [
                GestureDetector(
                  onTap: () => _openEditProfile(user, doc),
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.bottomCenter,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: kCard,
                          boxShadow: [
                            BoxShadow(
                              color: kIndigoDark.withValues(alpha: 0.12),
                              blurRadius: 18,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: ProfileAvatar(name: user.name, photoPath: photo, radius: 48),
                      ),
                      Positioned(
                        bottom: -10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                          decoration: BoxDecoration(
                            color: kCard,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: kBorder),
                            boxShadow: [
                              BoxShadow(
                                color: kInkBlack.withValues(alpha: 0.08),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(CupertinoIcons.square_pencil, size: 13, color: kIndigoAccent),
                              SizedBox(width: 4),
                              Text('Edit',
                                  style: TextStyle(
                                      fontSize: 12, fontWeight: FontWeight.w700, color: kIndigoAccent)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text(doc?.name ?? user.name,
                    style: const TextStyle(
                        fontSize: 21, fontWeight: FontWeight.w800, color: kTextDark, letterSpacing: -0.4)),
                const SizedBox(height: 3),
                Text(email, style: const TextStyle(fontSize: 13, color: kTextSub)),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: verified ? kIndigoDark : kOrangeSoft,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        verified ? CupertinoIcons.checkmark_seal_fill : CupertinoIcons.clock,
                        size: 14,
                        color: verified ? Colors.white : kOrange,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        verified
                            ? 'Verified • ${doc?.specialty ?? 'Specialist'}'
                            : 'Verification Pending',
                        style: TextStyle(
                          color: verified ? Colors.white : kOrange,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                if (kDebugMode && !verified)
                  TextButton(
                    onPressed: () {
                      clinicStore.verifyDoctor(widget.doctorId);
                      setState(() {});
                    },
                    child: const Text('Mark as verified (debug)'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 26),

          const Text('Settings',
              style: TextStyle(
                  fontSize: 16.5, fontWeight: FontWeight.w800, color: kTextDark, letterSpacing: -0.2)),
          const SizedBox(height: 10),

          Container(
            decoration: BoxDecoration(
              color: kCard,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: kBorder),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                _settingsRow(
                  icon: CupertinoIcons.person,
                  title: 'Personal & Chamber Info',
                  trailingText: (doc?.yearsOfExperience ?? 0) > 0 ? '${doc!.yearsOfExperience} yrs' : null,
                  onTap: () => _openEditProfile(user, doc),
                ),
                const Divider(height: 1, indent: 52, color: kBorder),
                _settingsRow(
                  icon: CupertinoIcons.creditcard,
                  title: 'Earnings & Payouts',
                  trailingText: formatBdt(earnings),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PaymentHistoryScreen(userId: widget.doctorId, isDoctor: true),
                    ),
                  ).then((_) {
                    if (mounted) setState(() {});
                  }),
                ),
                const Divider(height: 1, indent: 52, color: kBorder),
                _settingsRow(
                  icon: CupertinoIcons.lock,
                  title: 'Change Password',
                  onTap: () => _changePassword(email),
                ),
                const Divider(height: 1, indent: 52, color: kBorder),
                _settingsRow(
                  icon: CupertinoIcons.doc_plaintext,
                  title: 'Clinical & Payout Policy',
                  onTap: _showPolicySheet,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
