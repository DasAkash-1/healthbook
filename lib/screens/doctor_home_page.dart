import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/app_models.dart';
import '../services/auth_service.dart';
import '../services/clinic_store.dart';
import '../services/clinical_sync_service.dart';
import '../services/payment_service.dart';
import '../services/prescription_store.dart';
import '../theme/app_theme.dart';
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

// Black - Electric Blue - White Doctor Portal Shell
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
    clinicalSyncService.initHooks();
    await Future.wait([
      clinicStore.loadDoctors(),
      clinicStore.loadAppointmentsForUser(id, isDoctor: true),
      clinicalSyncService.loadForDoctor(id),
      paymentService.loadPaymentsForUser(userId: id, isDoctor: true),
    ]);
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
          onRefresh: _syncEarnings,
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

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
      extendBody: true,
      backgroundColor: kCard,
      body: body,
      bottomNavigationBar: FloatingIosNavBar(
        currentIndex: _tab,
        activeColor: kPrimaryBlue,
        onTap: (i) => setState(() => _tab = i),
        items: const [
          (icon: CupertinoIcons.house, activeIcon: CupertinoIcons.house_fill, label: 'Home'),
          (icon: CupertinoIcons.calendar, activeIcon: CupertinoIcons.calendar, label: 'Schedule'),
          (icon: CupertinoIcons.person_2, activeIcon: CupertinoIcons.person_2_fill, label: 'Patients'),
          (icon: CupertinoIcons.person, activeIcon: CupertinoIcons.person_fill, label: 'Profile'),
        ],
      ),
      ),
    );
  }
}

class _DashboardTab extends StatefulWidget {
  final String doctorId;
  final ValueChanged<int> onSwitchTab;
  final Future<void> Function() onRefresh;
  final Future<void> Function({int initialFilter}) onOpenNotifications;

  const _DashboardTab({
    required this.doctorId,
    required this.onSwitchTab,
    required this.onRefresh,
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
        await clinicStore.updateAppointmentPayment(a.id, paymentStatus: 'refunded');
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
    final email = (user?.email.isNotEmpty == true) ? user!.email : (doc?.specialty ?? 'Specialist');
    final highlightRequests = summary.pendingRequests > 0;

    return Container(
      decoration: const BoxDecoration(gradient: AppTheme.doctorBackdrop),
      child: SafeArea(
        child: RefreshIndicator(
          color: kPrimaryBlue,
          onRefresh: widget.onRefresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 112),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        doc?.name ?? user?.name ?? 'Doctor',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.display(fontSize: 23, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, color: kTextSub),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                DoctorBellButton(alertCount: alerts, onTap: () => widget.onOpenNotifications()),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => widget.onSwitchTab(3),
                  child: ProfileAvatar(
                    name: doc?.name ?? user?.name ?? 'Dr',
                    photoPath: (doc?.profilePhotoPath.isNotEmpty == true)
                        ? doc!.profilePhotoPath
                        : user?.profilePhotoPath,
                    radius: 22,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            const Text('Today', style: TextStyle(fontSize: 12, color: kTextMuted, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Row(
              children: [
                Text('Appointment', style: AppTheme.display(fontSize: 18, fontWeight: FontWeight.w700)),
                const Spacer(),
                GestureDetector(
                  onTap: () => widget.onOpenNotifications(initialFilter: 2),
                  child: const Text(
                    'See all',
                    style: TextStyle(color: kPrimaryBlue, fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            _nextVisitStadiumPill(summary.nextVisit),
            const SizedBox(height: 20),

            Center(
              child: Container(
                width: 34,
                height: 4,
                decoration: BoxDecoration(color: kBorder, borderRadius: BorderRadius.circular(4)),
              ),
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                Text(
                  'Practice\nOverview',
                  style: AppTheme.display(fontSize: 20, fontWeight: FontWeight.w700, height: 1.15),
                ),
                const Spacer(),
                IosCircleButton(
                  icon: CupertinoIcons.calendar_badge_plus,
                  bgColor: kCanvas,
                  borderColor: Colors.transparent,
                  onTap: () => widget.onSwitchTab(1),
                ),
                const SizedBox(width: 8),
                IosCircleButton(
                  icon: CupertinoIcons.person_2,
                  bgColor: kCanvas,
                  borderColor: Colors.transparent,
                  onTap: () => widget.onSwitchTab(2),
                ),
              ],
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                Expanded(
                  child: _bentoTile(
                    value: two(summary.visitsToday),
                    unit: 'Today',
                    title: 'Visits Today',
                    sub: 'Scheduled sessions',
                    featured: !highlightRequests,
                    accent: kPrimaryBlue,
                    accentSoft: kPrimaryBlueSoft,
                    featuredGradient: AppTheme.electricBlueGradient,
                    onTap: () => widget.onSwitchTab(1),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _bentoTile(
                    value: two(summary.pendingRequests),
                    unit: 'Pending',
                    title: 'Requests',
                    sub: highlightRequests ? 'Needs approval' : 'All reviewed',
                    featured: highlightRequests,
                    accent: kOrange,
                    accentSoft: kOrangeSoft,
                    featuredGradient: AppTheme.orangeGradient,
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
                    value: two(patientTotal),
                    unit: 'Active',
                    title: 'My Patients',
                    sub: 'Full patient roster',
                    featured: false,
                    accent: kTeal,
                    accentSoft: kTealSoft,
                    onTap: () => widget.onSwitchTab(2),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _bentoTile(
                    value: two(openToday),
                    unit: 'Slots',
                    title: 'Open Today',
                    sub: 'Bookable hours',
                    featured: false,
                    accent: kIndigo,
                    accentSoft: kIndigoSoft,
                    onTap: () => widget.onSwitchTab(1),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            SectionHeader(
              title: 'Patient Queue',
              actionLabel: 'Alerts',
              actionColor: kPrimaryBlue,
              onAction: () => widget.onOpenNotifications(),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: kCanvas,
                borderRadius: BorderRadius.circular(28),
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
                accentColor: kPrimaryBlue,
              )
            else
              for (final a in shownQueue) _appointmentCard(a),
          ],
          ),
        ),
      ),
    );
  }

  Widget _nextVisitStadiumPill(Appointment? next) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        boxShadow: [
          BoxShadow(
            color: kDoctorHeroStart.withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => next == null
                ? widget.onSwitchTab(1)
                : widget.onOpenNotifications(initialFilter: 2),
            child: Container(
              decoration: const BoxDecoration(
                gradient: AppTheme.doctorHeroGradient,
              ),
              child: Stack(
                children: [
                  Positioned(
                    right: 14,
                    top: -36,
                    child: Container(
                      width: 112,
                      height: 112,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
                    child: Row(
                  children: [
                    if (next != null)
                      Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                        child: ProfileAvatar(
                          name: next.patientName.isEmpty ? 'Patient' : next.patientName,
                          photoPath: clinicalSyncService.patientPhotoFor(
                            next.patientId,
                            fallback: next.patientPhotoPath,
                          ),
                          radius: 24,
                        ),
                      )
                    else
                      const GlassSurface.dark(
                        borderRadius: 24,
                        blur: 16,
                        padding: EdgeInsets.all(13),
                        child: Icon(CupertinoIcons.calendar_badge_plus,
                            color: Colors.white, size: 22),
                      ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: next != null
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${formatDay(next.start)} • ${formatDoctorAmPm(next.start)}',
                                  style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.85),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  next.patientName.isEmpty ? 'Patient' : next.patientName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.display(
                                      fontSize: 17, fontWeight: FontWeight.w700, color: Colors.white),
                                ),
                                Text(
                                  next.visitType.isNotEmpty ? next.visitType : 'Scheduled Visit',
                                  style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.82), fontSize: 12.5),
                                ),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'No upcoming visits yet',
                                  style: AppTheme.display(
                                      fontSize: 16.5, fontWeight: FontWeight.w700, color: Colors.white),
                                ),
                                Text(
                                  'Tap to open consultation slots',
                                  style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.84), fontSize: 12.5),
                                ),
                              ],
                            ),
                    ),
                    const SizedBox(width: 8),
                    const GlassSurface.dark(
                      borderRadius: 20,
                      blur: 16,
                      padding: EdgeInsets.all(10),
                      child: Icon(CupertinoIcons.arrow_up_right, color: Colors.white, size: 17),
                    ),
                  ],
                ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bentoTile({
    required String value,
    required String unit,
    required String title,
    required String sub,
    required bool featured,
    Color accent = kPrimaryBlue,
    Color accentSoft = kPrimaryBlueSoft,
    LinearGradient featuredGradient = AppTheme.electricBlueGradient,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: featured ? null : kCard,
            gradient: featured ? featuredGradient : null,
            borderRadius: BorderRadius.circular(24),
            border: featured ? null : Border.all(color: kBorder.withValues(alpha: 0.85)),
            boxShadow: [
              if (featured)
                BoxShadow(
                  color: accent.withValues(alpha: 0.18),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
            ],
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
                        Text(
                          value,
                          style: AppTheme.display(
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            color: featured ? Colors.white : kTextDark,
                          ),
                        ),
                        Text(
                          unit,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: featured ? Colors.white.withValues(alpha: 0.8) : kTextMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: featured ? Colors.white : accentSoft,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      CupertinoIcons.arrow_up_right,
                      size: 16,
                      color: accent,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                title,
                style: AppTheme.display(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: featured ? Colors.white : kTextDark,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  color: featured ? Colors.white.withValues(alpha: 0.82) : kTextSub,
                ),
              ),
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
            color: active ? kInkBlack : Colors.transparent,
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
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kCanvas,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: kBorder.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ProfileAvatar(
                name: name,
                photoPath: clinicalSyncService.patientPhotoFor(a.patientId, fallback: a.patientPhotoPath),
                radius: 21,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: AppTheme.display(fontSize: 16, fontWeight: FontWeight.w700)),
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
                  bg: a.isPaid ? kTealSoft : (a.isRefunded ? kOrangeSoft : kCard),
                  fg: a.isPaid ? kTealText : (a.isRefunded ? kOrangeText : kTextDark),
                ),
            ],
          ),
          if (a.visitType.isNotEmpty || a.note.isNotEmpty) ...[
            const SizedBox(height: 10),
            if (a.visitType.isNotEmpty)
              Text('Visit: ${a.visitType}',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kTextDark)),
            if (a.note.isNotEmpty)
              Text('Note: ${a.note}', style: const TextStyle(fontSize: 12.5, color: kTextSub)),
          ],
          if (a.status == AppointmentStatus.pending) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => _reject(a),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kCard,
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
                      backgroundColor: kInkBlack,
                      minimumSize: const Size(0, 42),
                    ),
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
                    style: TextButton.styleFrom(foregroundColor: kTealText),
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
    );
  }
}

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
            style: ElevatedButton.styleFrom(backgroundColor: kInkBlack),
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
            Text('Clinical & Payout Policy',
                style: AppTheme.display(fontSize: 19, fontWeight: FontWeight.w700)),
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
            Icon(icon, size: 21, color: kInkBlack),
            const SizedBox(width: 14),
            Expanded(
              child: Text(title,
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: kTextDark)),
            ),
            if (trailingText != null && trailingText.isNotEmpty) ...[
              Text(trailingText,
                  style: const TextStyle(fontSize: 13, color: kPrimaryBlue, fontWeight: FontWeight.w700)),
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

    return Container(
      color: kDoctorCanvas,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 108),
          children: [
            Row(
              children: [
                Text('Profile',
                    style: AppTheme.display(fontSize: 26, fontWeight: FontWeight.w700)),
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
                                color: kInkBlack.withValues(alpha: 0.08),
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
                                Icon(CupertinoIcons.square_pencil, size: 13, color: kPrimaryBlue),
                                SizedBox(width: 4),
                                Text('Edit',
                                    style: TextStyle(
                                        fontSize: 12, fontWeight: FontWeight.w700, color: kPrimaryBlue)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(doc?.name ?? user.name,
                      style: AppTheme.display(fontSize: 22, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 3),
                  Text(email, style: const TextStyle(fontSize: 13, color: kTextSub)),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: verified ? kDoctorHeroEnd : kOrangeSoft,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          verified ? CupertinoIcons.checkmark_seal_fill : CupertinoIcons.clock,
                          size: 14,
                          color: verified ? kTealOnDark : kOrange,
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

            Text('Settings',
                style: AppTheme.display(fontSize: 17, fontWeight: FontWeight.w700)),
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
      ),
    );
  }
}
