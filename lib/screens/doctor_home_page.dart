import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../services/auth_service.dart';
import '../services/clinic_store.dart';
import '../services/payment_service.dart';
import '../services/prescription_store.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_ui.dart';
import '../widgets/approval_note_dialog.dart';
import '../widgets/reason_dialog.dart';
import 'edit_profile_screen.dart';
import 'login_screen.dart';
import 'payment_history_screen.dart';
import 'prescriptions_screen.dart';

const int _firstHour = 8;
const int _lastHour = 16;

// Dark Indigo - White Doctor Portal (Requests, Schedule & Fees, Patients, Profile + Photo Upload)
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

  @override
  Widget build(BuildContext context) {
    final doctorId = authService.currentUser?.id ?? '';
    final titles = ['Clinical Queue', 'Schedule & Fees', 'Shared Patients', 'Doctor Profile'];

    final body = switch (_tab) {
      0 => _RequestsTab(doctorId: doctorId),
      1 => _ScheduleTab(doctorId: doctorId),
      2 => _PatientsTab(doctorId: doctorId),
      _ => _ProfileTab(doctorId: doctorId),
    };

    return Scaffold(
      extendBody: true,
      appBar: (_tab == 0 || _tab == 3)
          ? null
          : AppBar(
              title: Text(titles[_tab]),
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: IosCircleButton(
                    icon: CupertinoIcons.creditcard,
                    size: 38,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PaymentHistoryScreen(userId: doctorId, isDoctor: true),
                      ),
                    ).then((_) {
                      if (mounted) setState(() {});
                    }),
                  ),
                ),
              ],
            ),
      body: body,
      bottomNavigationBar: FloatingIosNavBar(
        currentIndex: _tab,
        activeColor: kIndigoAccent,
        onTap: (i) => setState(() => _tab = i),
        items: const [
          (icon: CupertinoIcons.tray, activeIcon: CupertinoIcons.tray_fill, label: 'Queue'),
          (icon: CupertinoIcons.calendar, activeIcon: CupertinoIcons.calendar, label: 'Schedule'),
          (icon: CupertinoIcons.person_2, activeIcon: CupertinoIcons.person_2_fill, label: 'Patients'),
          (icon: CupertinoIcons.person, activeIcon: CupertinoIcons.person_fill, label: 'Profile'),
        ],
      ),
    );
  }
}

// ---------------- REQUESTS TAB ----------------

class _RequestsTab extends StatefulWidget {
  final String doctorId;
  const _RequestsTab({required this.doctorId});

  @override
  State<_RequestsTab> createState() => _RequestsTabState();
}

class _RequestsTabState extends State<_RequestsTab> {
  Future<void> _approve(Appointment a) async {
    final note = await askForApprovalNote(
      context,
      patientName: a.patientName.isEmpty ? 'The patient' : a.patientName,
      when: '${formatDay(a.start)} • ${formatSlot(a.start)}',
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
      title: 'Reject this request?',
      message: a.isPaid
          ? 'The patient will see your reason and receive an automatic refund.'
          : 'The patient will see your reason.',
      options: kDoctorRejectReasons,
      confirmLabel: 'Reject request',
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
    final earnings = paymentService.totalEarningsForDoctor(widget.doctorId);
    final all = clinicStore.appointmentsForDoctor(widget.doctorId);
    final now = DateTime.now();
    final pending = all.where((a) => a.status == AppointmentStatus.pending).toList();
    final approved = all.where((a) => a.status == AppointmentStatus.approved).toList();
    final cancelled = all.where((a) => a.status == AppointmentStatus.cancelled && a.end.isAfter(now)).toList();

    return Column(
      children: [
        // Dark Indigo executive header
        Container(
          padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 14, 20, 22),
          decoration: const BoxDecoration(
            gradient: AppTheme.indigoHeader,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ProfileAvatar(
                    name: user?.name ?? 'Dr',
                    photoPath: doc?.profilePhotoPath ?? user?.profilePhotoPath,
                    radius: 23,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('DOCTOR PORTAL',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.6),
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.0,
                            )),
                        Text(
                          user?.name ?? 'Doctor',
                          style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                  IosCircleButton(
                    icon: CupertinoIcons.creditcard,
                    bgColor: Colors.white.withValues(alpha: 0.12),
                    borderColor: Colors.white.withValues(alpha: 0.2),
                    iconColor: Colors.white,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PaymentHistoryScreen(userId: widget.doctorId, isDoctor: true),
                      ),
                    ).then((_) {
                      if (mounted) setState(() {});
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  _kpi('${summary.visitsToday}', 'Visits Today'),
                  _kpi('${summary.pendingRequests}', 'Pending'),
                  _kpi(formatBdt(earnings), 'Earnings'),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    const Icon(CupertinoIcons.clock_fill, size: 16, color: Colors.white),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        summary.nextVisit == null
                            ? 'No more scheduled visits today.'
                            : 'Next: ${formatSlot(summary.nextVisit!.start)} • ${summary.nextVisit!.patientName}',
                        style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 100),
            children: [
              if (pending.isEmpty && approved.isEmpty && cancelled.isEmpty)
                const EmptyStateBox(
                  icon: CupertinoIcons.tray,
                  title: 'No requests yet',
                  subtitle: 'Open slots in the Schedule tab so patients can book and pay.',
                  accentColor: kIndigoDark,
                )
              else ...[
                if (pending.isNotEmpty) ...[
                  const Text('Pending Approval', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5)),
                  const SizedBox(height: 10),
                  for (final a in pending) _card(a),
                ],
                if (approved.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Text('Approved Visits', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5)),
                  const SizedBox(height: 10),
                  for (final a in approved) _card(a),
                ],
                if (cancelled.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Text('Cancelled by Patients', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5)),
                  const SizedBox(height: 10),
                  for (final a in cancelled) _card(a),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _kpi(String v, String label) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(v, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white)),
            Text(label, style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.7))),
          ],
        ),
      );

  Widget _card(Appointment a) {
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
                    child: Text(
                      a.patientName.isEmpty ? 'Patient' : a.patientName,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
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
              const SizedBox(height: 6),
              Text('${formatDay(a.start)} • ${formatSlot(a.start)}',
                  style: const TextStyle(color: kTextSub, fontWeight: FontWeight.w600)),
              if (a.visitType.isNotEmpty)
                Text('Visit: ${a.visitType}', style: const TextStyle(color: kTextMuted, fontSize: 13)),
              if (a.note.isNotEmpty)
                Text('Note: ${a.note}', style: const TextStyle(color: kTextSub, fontSize: 13)),
              if (a.status == AppointmentStatus.pending) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _reject(a),
                        style: OutlinedButton.styleFrom(foregroundColor: kTextDanger, minimumSize: const Size(0, 42)),
                        child: const Text('Reject'),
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
              if (a.status == AppointmentStatus.approved) ...[
                const SizedBox(height: 8),
                const StatusPill(label: 'Approved', bg: kBgSuccess, fg: kTextSuccess),
              ],
              if (a.status == AppointmentStatus.cancelled && a.reason.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Reason: ${a.reason}', style: const TextStyle(fontSize: 13, color: kTextSub)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------- SCHEDULE TAB ----------------

class _ScheduleTab extends StatefulWidget {
  final String doctorId;
  const _ScheduleTab({required this.doctorId});

  @override
  State<_ScheduleTab> createState() => _ScheduleTabState();
}

class _ScheduleTabState extends State<_ScheduleTab> {
  late final List<DateTime> _days;
  late DateTime _day;

  @override
  void initState() {
    super.initState();
    final t = DateTime.now();
    final start = DateTime(t.year, t.month, t.day);
    _days = List.generate(kBookingWindowDays, (i) => start.add(Duration(days: i)));
    _day = _days.first;
  }

  Future<double?> _askFee(double current, String title) {
    final ctrl = TextEditingController(text: current.toStringAsFixed(0));
    return showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Consultation Fee (BDT ৳)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: kIndigoDark),
            onPressed: () {
              final v = double.tryParse(ctrl.text.trim());
              if (v != null && v >= 0) Navigator.pop(ctx, v);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _toggle(DateTime hour, bool open) async {
    double? fee = clinicStore.feeForSlot(widget.doctorId, hour);
    if (open) {
      fee = await _askFee(fee ?? 800, 'Set Consultation Fee');
      if (!mounted || fee == null) return;
    }
    try {
      clinicStore.setHourOpen(widget.doctorId, hour, open, fee: fee);
      setState(() {});
    } on BookingException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 100),
        children: [
          SizedBox(
            height: 42,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _days.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final d = _days[i];
                final sel = _day == d;
                return GestureDetector(
                  onTap: () => setState(() => _day = d),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: sel ? kIndigoDark : kCard,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: sel ? kIndigoDark : kBorder),
                    ),
                    child: Text(
                      formatDay(d),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: sel ? Colors.white : kTextDark,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          for (var h = _firstHour; h <= _lastHour; h++)
            Builder(builder: (_) {
              final hour = DateTime(_day.year, _day.month, _day.day, h);
              final booked = clinicStore.isHourBooked(widget.doctorId, hour);
              final open = clinicStore.isHourOpen(widget.doctorId, hour);
              final passed = !hour.isAfter(now);
              final fee = clinicStore.feeForSlot(widget.doctorId, hour);

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: ListTile(
                    leading: Icon(
                      CupertinoIcons.clock,
                      color: open ? kIndigoDark : kTextMuted,
                      size: 20,
                    ),
                    title: Text(formatSlot(hour), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      passed
                          ? 'Passed'
                          : booked
                              ? 'Booked • ${fee != null ? formatBdt(fee) : ''}'
                              : open
                                  ? 'Open • ${fee != null ? formatBdt(fee) : 'Not set'}'
                                  : 'Closed',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (open && !passed)
                          TextButton(
                            onPressed: () async {
                              final f = await _askFee(fee ?? 800, 'Edit Fee');
                              if (f != null && mounted) {
                                clinicStore.setSlotFee(widget.doctorId, hour, f);
                                setState(() {});
                              }
                            },
                            child: const Text('Fee'),
                          ),
                        Switch.adaptive(
                          value: open,
                          activeTrackColor: kIndigoDark,
                          onChanged: (passed || booked) ? null : (v) => _toggle(hour, v),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

// ---------------- PATIENTS TAB ----------------

class _PatientsTab extends StatefulWidget {
  final String doctorId;
  const _PatientsTab({required this.doctorId});

  @override
  State<_PatientsTab> createState() => _PatientsTabState();
}

class _PatientsTabState extends State<_PatientsTab> {
  String _nameFor(String pid) {
    for (final a in clinicStore.appointmentsForDoctor(widget.doctorId)) {
      if (a.patientId == pid && a.patientName.isNotEmpty) return a.patientName;
    }
    return pid;
  }

  @override
  Widget build(BuildContext context) {
    final ids = prescriptionStore.patientsGrantingAccess(widget.doctorId);
    if (ids.isEmpty) {
      return const EmptyStateBox(
        icon: CupertinoIcons.person_2,
        title: 'No shared patients yet',
        subtitle: 'Patients appear here after an appointment is approved and they grant you access.',
        accentColor: kIndigoDark,
      );
    }

    return SafeArea(
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 100),
        itemCount: ids.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final name = _nameFor(ids[i]);
          return Card(
            child: ListTile(
              leading: ProfileAvatar(name: name, radius: 22),
              title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('Records & prescriptions shared'),
              trailing: const Icon(CupertinoIcons.chevron_right, size: 16),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => PrescriptionsScreen(patientId: ids[i], isDoctor: true)),
              ).then((_) {
                if (mounted) setState(() {});
              }),
            ),
          );
        },
      ),
    );
  }
}

// ---------------- DOCTOR PROFILE TAB (MODERN iOS DARK INDIGO LAYOUT) ----------------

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
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: kTextDark,
                ),
              ),
            ),
            if (trailingText != null && trailingText.isNotEmpty) ...[
              Text(
                trailingText,
                style: const TextStyle(fontSize: 13, color: kTextMuted, fontWeight: FontWeight.w600),
              ),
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
    final photo = (doc?.profilePhotoPath.isNotEmpty == true)
        ? doc!.profilePhotoPath
        : user.profilePhotoPath;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 108),
        children: [
          // Top Header: Left "Profile" + Right red "Logout"
          Row(
            children: [
              const Text(
                'Profile',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: kTextDark,
                  letterSpacing: -0.4,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: _logout,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  child: Text(
                    'Logout',
                    style: TextStyle(
                      color: kTextDanger,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Centered Doctor Avatar + Floating "[square_pencil] Edit" Pill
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
                        child: ProfileAvatar(
                          name: user.name,
                          photoPath: photo,
                          radius: 48,
                        ),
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
                              Text(
                                'Edit',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: kIndigoAccent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  doc?.name ?? user.name,
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    color: kTextDark,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  email,
                  style: const TextStyle(fontSize: 13, color: kTextSub),
                ),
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

          const Text(
            'Settings',
            style: TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w800,
              color: kTextDark,
              letterSpacing: -0.2,
            ),
          ),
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
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PaymentHistoryScreen(userId: widget.doctorId, isDoctor: true),
                    ),
                  ),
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
