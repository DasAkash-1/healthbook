import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/app_models.dart';
import '../services/auth_service.dart';
import '../services/checkup_report_store.dart';
import '../services/clinic_store.dart';
import '../services/medical_history_store.dart';
import '../services/payment_service.dart';
import '../services/prescription_store.dart';
import '../services/reminder_service.dart';
import '../utils/app_colors.dart';
import '../utils/bmi.dart';
import '../utils/formatters.dart';
import '../widgets/app_ui.dart';
import 'bmi_screen.dart';
import 'checkup_reports_screen.dart';
import 'doctor_access_screen.dart';
import 'doctor_detail_screen.dart';
import 'doctor_directory_screen.dart';
import 'edit_profile_screen.dart';
import 'login_screen.dart';
import 'medical_history_screen.dart';
import 'my_appointments_screen.dart';
import 'payment_history_screen.dart';
import 'prescriptions_screen.dart';
import 'test_results_screen.dart';

// patient er main app shell: Home (Black-Blue-White), Records (Orange-White), Visits, Profile
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _tab = 0;
  int _dayIdx = 0;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  Future<void> _sync() async {
    final u = authService.currentUser;
    if (u == null) return;
    reminderService.refreshFor(u.id);
    await paymentService.loadPaymentsForUser(userId: u.id, isDoctor: false);
    if (mounted) setState(() {});
  }

  String _emailOf(AppUser u) => u.email.isNotEmpty ? u.email : u.id;

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted) setState(() {});
    final id = authService.currentUser?.id;
    if (id != null) reminderService.refreshFor(id);
  }

  // ---------------- HOME TAB (BLACK - BLUE - WHITE) ----------------

  Widget _homeTab() {
    final user = authService.currentUser;
    final pid = user?.id ?? '';
    final meds = prescriptionStore.medicationsFor(pid);
    final tests = prescriptionStore.recommendedTestsFor(pid);
    final uploaded = tests.where((t) => t.status == 'Result Uploaded').length;
    final history = medicalHistoryStore.historyFor(pid, pid);
    final next = clinicStore.nextApprovedAppointmentFor(pid);
    final nextDoc = next != null ? clinicStore.doctorById(next.doctorId) : null;
    final doctors = clinicStore.doctors.where((d) => clinicStore.isVerified(d.id)).toList();

    BmiResult? bmi;
    if (history?.heightCm != null && history?.weightKg != null) {
      bmi = calculateBmi(heightCm: history!.heightCm!, weightKg: history.weightKg!);
    }

    final today = DateTime.now();
    final days = List.generate(7, (i) => DateTime(today.year, today.month, today.day + i));
    const wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 100),
        children: [
          // clean iOS header row (Avatar + Name + bare hairline Search & Receipts buttons)
          Row(
            children: [
              GestureDetector(
                onTap: () => setState(() => _tab = 3),
                child: ProfileAvatar(name: user?.name ?? 'P', photoPath: user?.profilePhotoPath, radius: 23),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user?.name ?? 'Patient',
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: kTextDark),
                    ),
                    Text(
                      user?.gender?.isNotEmpty == true ? '${user!.gender} • Patient' : 'Healthbook Hub',
                      style: const TextStyle(fontSize: 12.5, color: kTextSub),
                    ),
                  ],
                ),
              ),
              IosCircleButton(
                icon: CupertinoIcons.search,
                onTap: () => _open(const DoctorDirectoryScreen()),
              ),
              const SizedBox(width: 8),
              IosCircleButton(
                icon: CupertinoIcons.creditcard,
                onTap: () => _open(PaymentHistoryScreen(userId: pid, isDoctor: false)),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // bold flat iOS quick action bar (no solid colored boxes behind icons!)
          Row(
            children: [
              _quickTile(CupertinoIcons.person_2_fill, 'Doctors', kPrimaryBlue,
                  () => _open(const DoctorDirectoryScreen())),
              const SizedBox(width: 10),
              _quickTile(CupertinoIcons.capsule_fill, 'Meds', kOrange,
                  () => _open(PrescriptionsScreen(patientId: pid))),
              const SizedBox(width: 10),
              _quickTile(CupertinoIcons.lab_flask_solid, 'Tests', kInkBlack,
                  () => _open(TestResultsScreen(patientId: pid))),
              const SizedBox(width: 10),
              _quickTile(CupertinoIcons.heart_fill, 'Vitals', kOrange,
                  () => _open(const BmiScreen())),
            ],
          ),
          const SizedBox(height: 18),

          // Obsidian Black upcoming appointment banner (Black - Blue - White signature)
          if (next != null)
            _upcomingDarkCard(next, nextDoc)
          else
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: kInkBlack,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'VERIFIED SPECIALISTS',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.6),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.0,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Book your next doctor visit anytime',
                          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800, height: 1.2),
                        ),
                        const SizedBox(height: 14),
                        ElevatedButton(
                          onPressed: () => _open(const DoctorDirectoryScreen()),
                          style: ElevatedButton.styleFrom(minimumSize: const Size(0, 42)),
                          child: const Text('Find a Doctor'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Icon(CupertinoIcons.calendar_today, color: Colors.white, size: 38),
                ],
              ),
            ),
          const SizedBox(height: 20),

          // 7-day tall pill calendar strip (matching Doctor Profile calendar style)
          SectionHeader(
            title: 'Today, ${formatDay(days[_dayIdx])}',
            actionLabel: 'All visits',
            onAction: () => setState(() => _tab = 2),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 76,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: days.length,
              separatorBuilder: (_, _) => const SizedBox(width: 9),
              itemBuilder: (_, i) {
                final d = days[i];
                final sel = _dayIdx == i;
                return GestureDetector(
                  onTap: () => setState(() => _dayIdx = i),
                  child: Container(
                    width: 54,
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    decoration: BoxDecoration(
                      color: kCard,
                      borderRadius: BorderRadius.circular(26),
                      border: Border.all(color: sel ? kPrimaryBlue : kBorder, width: sel ? 1.5 : 1),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          wd[d.weekday - 1],
                          style: TextStyle(fontSize: 11.5, color: sel ? kTextDark : kTextSub, fontWeight: FontWeight.w600),
                        ),
                        Container(
                          width: 32,
                          height: 32,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: sel ? kPrimaryBlue : Colors.transparent,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${d.day}',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: sel ? Colors.white : kTextDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 20),

          // Top Specialists horizontal cards (showing real doctor portraits!)
          SectionHeader(
            title: 'Doctors',
            actionLabel: 'See all',
            onAction: () => _open(const DoctorDirectoryScreen()),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 196,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: doctors.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final doc = doctors[i];
                return SizedBox(
                  width: 164,
                  child: Card(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(22),
                      onTap: () => _open(DoctorDetailScreen(doctor: doc)),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            DoctorPortrait(
                              name: doc.name,
                              photoPath: doc.profilePhotoPath,
                              width: double.infinity,
                              height: 106,
                              radius: 16,
                            ),
                            const SizedBox(height: 9),
                            Text(
                              doc.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: kTextDark),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              doc.specialty,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, color: kPrimaryBlue, fontWeight: FontWeight.w600),
                            ),
                            const Spacer(),
                            Row(
                              children: [
                                Text(
                                  doc.yearsOfExperience > 0 ? '${doc.yearsOfExperience} yr+' : 'Verified',
                                  style: const TextStyle(fontSize: 11.5, color: kTextMuted, fontWeight: FontWeight.w600),
                                ),
                                const Spacer(),
                                const Icon(CupertinoIcons.chevron_right, size: 14, color: kInkBlack),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 20),

          // Clean Orange-White Health Summary Preview (bridging smoothly to Vitals & Records)
          SectionHeader(
            title: 'Health Snapshot',
            actionLabel: 'Records',
            actionColor: kOrange,
            onAction: () => setState(() => _tab = 1),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _metricCard(
                  icon: CupertinoIcons.heart_fill,
                  label: 'BMI Score',
                  value: bmi != null ? bmi.value.toStringAsFixed(1) : '--',
                  sub: bmi?.categoryLabel ?? 'Tap to measure',
                  onTap: () => _open(const BmiScreen()),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _metricCard(
                  icon: CupertinoIcons.capsule_fill,
                  label: 'Care Plan',
                  value: '${meds.length}',
                  sub: '$uploaded/${tests.length} lab reports',
                  onTap: () => _open(PrescriptionsScreen(patientId: pid)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // bare bold iOS icon on crisp white hairline tile (no colored icon box!)
  Widget _quickTile(IconData icon, String label, Color accent, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: kCard,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: kBorder),
          ),
          child: Column(
            children: [
              Icon(icon, size: 23, color: accent),
              const SizedBox(height: 7),
              Text(
                label,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kTextDark),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _metricCard({
    required IconData icon,
    required String label,
    required String value,
    required String sub,
    required VoidCallback onTap,
  }) {
    return Card(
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
                  Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: kTextSub)),
                  const Spacer(),
                  Icon(icon, size: 18, color: kOrange),
                ],
              ),
              const SizedBox(height: 10),
              Text(value, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: kTextDark)),
              const SizedBox(height: 2),
              Text(sub, style: const TextStyle(fontSize: 12, color: kOrange, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _upcomingDarkCard(Appointment next, Doctor? doc) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: kInkBlack, borderRadius: BorderRadius.circular(24)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  doc?.chamberAddress.isNotEmpty == true ? doc!.chamberAddress : 'Upcoming Appointment',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 12),
                ),
              ),
              if (next.isPaid) const StatusPill(label: 'Paid', bg: kPrimaryBlue, fg: Colors.white),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(formatDay(next.start),
                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
              const Spacer(),
              Text('${two(next.start.hour)}:${two(next.start.minute)}',
                  style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              ProfileAvatar(name: doc?.name ?? 'Dr', photoPath: doc?.profilePhotoPath, radius: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(doc?.name ?? 'Your Doctor',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                    Text(doc?.specialty ?? '',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 12.5)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => setState(() => _tab = 2),
              style: ElevatedButton.styleFrom(minimumSize: const Size(0, 44)),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('View Visit${next.consultationFee > 0 ? ' • ${formatBdt(next.consultationFee)}' : ''}'),
                  const Icon(CupertinoIcons.chevron_right, size: 17),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------- RECORDS TAB (ORANGE - WHITE HEALTH PROFILE) ----------------

  Widget _recordsTab() {
    final pid = authService.currentUser?.id ?? '';
    final meds = prescriptionStore.medicationsFor(pid).length;
    final tests = prescriptionStore.recommendedTestsFor(pid);
    final reports = checkupReportStore.canView(pid, pid)
        ? checkupReportStore.reportsFor(pid, pid).length
        : 0;
    final history = medicalHistoryStore.historyFor(pid, pid);
    BmiResult? bmi;
    if (history?.heightCm != null && history?.weightKg != null) {
      bmi = calculateBmi(heightCm: history!.heightCm!, weightKg: history.weightKg!);
    }

    return Container(
      color: kWarmCanvas,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 100),
          children: [
            const Text(
              'Health Records',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: kTextDark, letterSpacing: -0.5),
            ),
            const SizedBox(height: 4),
            const Text(
              'Your vitals, prescriptions, lab reports, and medical summary.',
              style: TextStyle(color: kTextSub, fontSize: 13.5),
            ),
            const SizedBox(height: 16),

            // Orange-White clinical insight banner (matching orange-white screen idea.jpeg!)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: kOrange,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  const Icon(CupertinoIcons.heart_circle_fill, color: Colors.white, size: 26),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      bmi != null
                          ? 'BMI ${bmi.value.toStringAsFixed(1)} (${bmi.categoryLabel}) • $meds active medicine(s)'
                          : 'Keep your vitals, allergies, and lab reports updated for faster visits.',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13.5),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            _recRow(CupertinoIcons.capsule_fill, 'Prescriptions',
                meds == 0 ? 'No active medicines yet' : '$meds active medicine(s)',
                () => _open(PrescriptionsScreen(patientId: pid))),
            _recRow(CupertinoIcons.lab_flask_solid, 'Test Results',
                tests.isEmpty ? 'No tests recommended yet' : '${tests.length} diagnostic test(s)',
                () => _open(TestResultsScreen(patientId: pid))),
            _recRow(CupertinoIcons.doc_plaintext, 'Checkup Reports',
                reports == 0 ? 'No checkup reports yet' : '$reports doctor report(s)',
                () => _open(CheckupReportsScreen(patientId: pid))),
            _recRow(CupertinoIcons.heart_fill, 'BMI & Body Vitals',
                bmi != null ? '${bmi.value.toStringAsFixed(1)} • ${bmi.categoryLabel}' : 'Measure adult BMI score',
                () => _open(const BmiScreen())),
            _recRow(CupertinoIcons.shield_lefthalf_fill, 'Medical History',
                history == null ? 'Add allergies & conditions' : 'Updated ${formatDay(history.updatedAt)}',
                () => _open(MedicalHistoryScreen(patientId: pid))),
            _recRow(CupertinoIcons.creditcard_fill, 'Payment Receipts',
                'Consultation invoices & refunds',
                () => _open(PaymentHistoryScreen(userId: pid, isDoctor: false))),
          ],
        ),
      ),
    );
  }

  // bare bold iOS orange icon on crisp white card (no colored background box!)
  Widget _recRow(IconData icon, String title, String sub, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
          leading: Icon(icon, color: kOrange, size: 24),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, color: kTextDark)),
          subtitle: Text(sub, style: const TextStyle(fontSize: 13, color: kTextSub)),
          trailing: const Icon(CupertinoIcons.chevron_right, size: 17, color: kTextMuted),
          onTap: onTap,
        ),
      ),
    );
  }

  // ---------------- PROFILE TAB (MODERN iOS SETTINGS LAYOUT) ----------------

  Future<void> _openEditProfile(AppUser user) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => EditProfileScreen(user: user)),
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

  void _showTermsSheet() {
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
            const Text('Terms & Privacy Policy',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kTextDark)),
            const SizedBox(height: 10),
            const Text(
              '• Your medical history, prescriptions, and lab reports remain private until you explicitly grant a doctor access.\n'
              '• All appointment payments are verified by 6-digit Email OTP and automatically refunded if declined or cancelled early.\n'
              '• Healthbook supports digital clinic workflows and does not replace emergency medical care.',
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

  Widget _profileTab() {
    final user = authService.currentUser;
    if (user == null) return const SizedBox.shrink();
    final email = _emailOf(user);
    final hist = medicalHistoryStore.historyFor(user.id, user.id);
    final blood = hist?.bloodGroup.trim().isNotEmpty == true ? hist!.bloodGroup : '';
    final shortId = user.id.length > 10 ? user.id.substring(0, 10).toUpperCase() : user.id.toUpperCase();

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 108),
        children: [
          // Top Header: Left "Profile" + Right red "Logout" (matching reference!)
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

          // Centered Avatar + Floating Modern "[square_pencil] Edit" Pill
          Center(
            child: Column(
              children: [
                GestureDetector(
                  onTap: () => _openEditProfile(user),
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
                        child: ProfileAvatar(
                          name: user.name,
                          photoPath: user.profilePhotoPath,
                          radius: 46,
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
                              Icon(CupertinoIcons.square_pencil, size: 13, color: kPrimaryBlue),
                              SizedBox(width: 4),
                              Text(
                                'Edit',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: kPrimaryBlue,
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
                  user.name,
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
                    color: kInkBlack,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(CupertinoIcons.checkmark_seal_fill, size: 14, color: Colors.white),
                      const SizedBox(width: 6),
                      Text(
                        blood.isNotEmpty ? 'Healthbook ID • $blood' : 'Healthbook ID • $shortId',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          _EmergencyCard(patientId: user.id),
          const SizedBox(height: 20),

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

          // Unified crisp white Settings group (matching reference!)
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
                  title: 'Personal Information',
                  onTap: () => _openEditProfile(user),
                ),
                const Divider(height: 1, indent: 52, color: kBorder),
                _settingsRow(
                  icon: CupertinoIcons.heart,
                  title: 'Medical History & Vitals',
                  trailingText: blood.isNotEmpty ? blood : null,
                  onTap: () => _open(MedicalHistoryScreen(patientId: user.id)),
                ),
                const Divider(height: 1, indent: 52, color: kBorder),
                _settingsRow(
                  icon: CupertinoIcons.doc_text,
                  title: 'Payment Receipts',
                  onTap: () => _open(PaymentHistoryScreen(userId: user.id, isDoctor: false)),
                ),
                const Divider(height: 1, indent: 52, color: kBorder),
                _settingsRow(
                  icon: CupertinoIcons.shield,
                  title: 'Doctor Access & Privacy',
                  onTap: () => _open(DoctorAccessScreen(patientId: user.id)),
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
                  title: 'Terms & Privacy Policy',
                  onTap: _showTermsSheet,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = switch (_tab) {
      0 => _homeTab(),
      1 => _recordsTab(),
      2 => const MyAppointmentsScreen(),
      _ => _profileTab(),
    };

    return Scaffold(
      extendBody: true,
      body: body,
      bottomNavigationBar: FloatingIosNavBar(
        currentIndex: _tab,
        activeColor: _tab == 1 ? kOrange : kPrimaryBlue,
        onTap: (i) {
          setState(() => _tab = i);
          final id = authService.currentUser?.id;
          if (id != null) reminderService.refreshFor(id);
        },
        items: const [
          (icon: CupertinoIcons.house, activeIcon: CupertinoIcons.house_fill, label: 'Home'),
          (icon: CupertinoIcons.heart, activeIcon: CupertinoIcons.heart_fill, label: 'Health'),
          (icon: CupertinoIcons.calendar, activeIcon: CupertinoIcons.calendar, label: 'Visits'),
          (icon: CupertinoIcons.person, activeIcon: CupertinoIcons.person_fill, label: 'Profile'),
        ],
      ),
    );
  }
}

class _EmergencyCard extends StatelessWidget {
  final String patientId;
  const _EmergencyCard({required this.patientId});

  @override
  Widget build(BuildContext context) {
    final h = medicalHistoryStore.historyFor(patientId, patientId);
    final blood = h?.bloodGroup.trim().isNotEmpty == true ? h!.bloodGroup : 'N/A';
    final allergies = h?.allergies.trim().isNotEmpty == true ? h!.allergies : 'None listed';
    final ecName = h?.emergencyContactName.trim().isNotEmpty == true ? h!.emergencyContactName : 'Not set';
    final ecPhone = h?.emergencyContactPhone.trim() ?? '';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFFCA5A5), width: 1.3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(CupertinoIcons.exclamationmark_shield_fill, color: kTextDanger, size: 22),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Emergency Medical ID', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ),
              StatusPill(label: 'Blood: $blood', bg: kTextDanger, fg: Colors.white),
            ],
          ),
          const SizedBox(height: 8),
          Text('Allergies: $allergies', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Contact: $ecName${ecPhone.isNotEmpty ? ' ($ecPhone)' : ''}',
                  style: const TextStyle(fontSize: 13, color: kTextSub),
                ),
              ),
              if (ecPhone.isNotEmpty)
                ElevatedButton.icon(
                  onPressed: () async {
                    final uri = Uri(scheme: 'tel', path: ecPhone);
                    if (await canLaunchUrl(uri)) await launchUrl(uri);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kTextDanger,
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: const Icon(CupertinoIcons.phone_fill, size: 14),
                  label: const Text('Call'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
