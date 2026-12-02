import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/app_models.dart';
import '../services/auth_service.dart';
import '../services/checkup_report_store.dart';
import '../services/clinic_store.dart';
import '../services/clinical_sync_service.dart';
import '../services/medical_history_store.dart';
import '../services/payment_service.dart';
import '../services/prescription_store.dart';
import '../services/reminder_service.dart';
import '../theme/app_theme.dart';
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

// Unified Patient Shell: Home (Electric Blue/Black/White), Health (Orange/White), Visits, Profile
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  Future<void> _sync() async {
    final u = authService.currentUser;
    if (u == null) return;
    clinicalSyncService.initHooks();
    await Future.wait([
      clinicStore.loadDoctors(),
      clinicStore.loadAppointmentsForUser(u.id, isDoctor: false),
      clinicalSyncService.loadForPatient(u.id, patientName: u.name, patientPhotoPath: u.profilePhotoPath),
      paymentService.loadPaymentsForUser(userId: u.id, isDoctor: false),
    ]);
    reminderService.refreshFor(u.id);
    if (mounted) setState(() {});
  }

  String _emailOf(AppUser u) => u.email.isNotEmpty ? u.email : u.id;

  static const _cardMonths = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  static const _cardWeekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  String _fmtCardDate(DateTime dt) =>
      '${two(dt.day)} ${_cardMonths[dt.month - 1]}, ${_cardWeekdays[dt.weekday - 1]}';

  String _fmtTimeRange(DateTime start) {
    final end = start.add(kSlotLength);
    final s12 = start.hour % 12 == 0 ? 12 : start.hour % 12;
    final e12 = end.hour % 12 == 0 ? 12 : end.hour % 12;
    final sPeriod = start.hour >= 12 ? 'PM' : 'AM';
    final ePeriod = end.hour >= 12 ? 'PM' : 'AM';
    if (sPeriod == ePeriod) {
      return '${two(s12)}:${two(start.minute)}–${two(e12)}:${two(end.minute)} $ePeriod';
    }
    return '${two(s12)}:${two(start.minute)} $sPeriod–${two(e12)}:${two(end.minute)} $ePeriod';
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted) setState(() {});
    final id = authService.currentUser?.id;
    if (id != null) reminderService.refreshFor(id);
  }

  // ---------------- HOME TAB (BALANCED, CLEAN, UNIFIED WITH DOCTOR DASHBOARD) ----------------

  Widget _homeTab() {
    final user = authService.currentUser;
    final pid = user?.id ?? '';
    final meds = prescriptionStore.medicationsFor(pid);
    final tests = prescriptionStore.recommendedTestsFor(pid);
    final uploaded = tests.where((t) => t.status == 'Result Uploaded').length;
    final history = medicalHistoryStore.historyFor(pid, pid);
    final now = DateTime.now();
    final activeUpcoming = clinicStore
        .appointmentsForPatient(pid)
        .where((a) => a.isUpcomingAt(now))
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    final next = clinicStore.nextApprovedAppointmentFor(pid) ??
        (activeUpcoming.isNotEmpty ? activeUpcoming.first : null);
    final nextDoc = next != null ? clinicStore.doctorById(next.doctorId) : null;
    final doctors = clinicStore.doctors.where((d) => clinicStore.isVerified(d.id)).toList();

    BmiResult? bmi;
    if (history?.heightCm != null && history?.weightKg != null) {
      bmi = calculateBmi(heightCm: history!.heightCm!, weightKg: history.weightKg!);
    }

    final firstName = (user?.name.trim().isNotEmpty == true)
        ? user!.name.trim().split(RegExp(r'\s+')).first
        : 'there';

    return Container(
      decoration: const BoxDecoration(gradient: AppTheme.softBlueBackdrop),
      child: SafeArea(
        child: RefreshIndicator(
          color: kPrimaryBlue,
          onRefresh: _sync,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 112),
          children: [
            // Clean iOS Header: Bold Space Grotesk greeting on left, Search + Avatar on right
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Hi, $firstName',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.pageTitle(),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        user?.email.isNotEmpty == true ? user!.email : 'Your digital health hub',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, color: kTextSub),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                IosCircleButton(
                  icon: CupertinoIcons.search,
                  onTap: () => _open(const DoctorDirectoryScreen()),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => setState(() => _tab = 3),
                  child: ProfileAvatar(
                    name: user?.name ?? 'P',
                    photoPath: user?.profilePhotoPath,
                    radius: 22,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Upcoming Appointment Section (Electric Blue Stadium Pill — matches Doctor Portal!)
            SectionHeader(
              title: 'Upcoming Visit',
              actionLabel: 'See all',
              onAction: () => setState(() => _tab = 2),
            ),
            const SizedBox(height: 12),
            _upcomingStadiumCard(next, nextDoc),
            const SizedBox(height: 22),

            // Quick Actions 2x2 Bento Grid (Electric Blue, Jet Black, Soft Ice & Clinical Orange!)
            SectionHeader(
              title: 'Quick Access',
              actionLabel: 'All records',
              onAction: () => setState(() => _tab = 1),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _bentoTile(
                    value: two(doctors.length),
                    unit: 'Verified',
                    title: 'Doctors',
                    sub: 'Book a specialist',
                    tone: _BentoTone.blue,
                    onTap: () => _open(const DoctorDirectoryScreen()),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _bentoTile(
                    value: two(meds.length),
                    unit: 'Active',
                    title: 'Medicines',
                    sub: 'Prescriptions & doses',
                    tone: _BentoTone.black,
                    onTap: () => _open(PrescriptionsScreen(patientId: pid)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _bentoTile(
                    value: '$uploaded/${tests.length}',
                    unit: 'Reports',
                    title: 'Lab Tests',
                    sub: 'Diagnostic results',
                    tone: _BentoTone.teal,
                    onTap: () => _open(TestResultsScreen(patientId: pid)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _bentoTile(
                    value: bmi != null ? bmi.value.toStringAsFixed(1) : '--',
                    unit: bmi != null ? bmi.categoryLabel : 'BMI',
                    title: 'Body Vitals',
                    sub: 'Measure health score',
                    tone: _BentoTone.orange,
                    onTap: () => _open(const BmiScreen()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Top Doctors Showcase (large portrait cards + frosted glass bottom overlay!)
            SectionHeader(
              title: 'Top Doctors',
              actionLabel: 'See all',
              onAction: () => _open(const DoctorDirectoryScreen()),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 224,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: doctors.length,
                separatorBuilder: (_, _) => const SizedBox(width: 14),
                itemBuilder: (_, i) => _topDoctorCard(doctors[i]),
              ),
            ),
          ],
          ),
        ),
      ),
    );
  }

  // Upcoming Visit hero card: Electric Blue gradient, Date & Time with icons, Solid White + Frosted Blur buttons
  Widget _upcomingStadiumCard(Appointment? next, Doctor? doc) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: kPrimaryBlue.withValues(alpha: 0.14),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Container(
          decoration: const BoxDecoration(
            gradient: AppTheme.electricBlueGradient,
          ),
          child: Stack(
            children: [
              // Decorative ambient circles sit directly inside the unpadded Stack so they clip smoothly to the card's 28px rounded edge!
              Positioned(
                right: -34,
                top: -40,
                child: Container(
                  width: 150,
                  height: 150,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.13),
                  ),
                ),
              ),
              Positioned(
                left: -34,
                bottom: -44,
                child: Container(
                  width: 130,
                  height: 130,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: next != null ?
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top Doctor Row
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(2.5),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: ProfileAvatar(
                          name: doc?.name ?? 'Dr',
                          photoPath: doc?.profilePhotoPath,
                          radius: 26,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              doc?.name ?? 'Your Doctor',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.display(
                                fontSize: 18.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              doc?.specialty ?? 'Scheduled Consultation',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.86),
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      GlassSurface.dark(
                        borderRadius: 16,
                        blur: 16,
                        elevated: false,
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                        child: Text(
                          next.status == AppointmentStatus.approved ? 'Confirmed' : 'Pending',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 15),

                  // Crisp translucent divider
                  Container(
                    height: 1,
                    color: Colors.white.withValues(alpha: 0.22),
                  ),
                  const SizedBox(height: 15),

                  // Date & Time Columns with Circular Frosted-Glass Icons
                  Row(
                    children: [
                      Expanded(
                        child: _cardInfoItem(
                          icon: CupertinoIcons.calendar,
                          label: 'Date',
                          value: _fmtCardDate(next.start),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _cardInfoItem(
                          icon: CupertinoIcons.alarm,
                          label: 'Time',
                          value: _fmtTimeRange(next.start),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Two Contrasting Pill Buttons: Solid White + Frosted Glass Blur
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => setState(() => _tab = 2),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: kPrimaryBlue,
                            elevation: 0,
                            minimumSize: const Size(0, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Appointment Details',
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _glassCardButton(
                          label: 'View Profile',
                          onTap: () => doc != null
                              ? _open(DoctorDetailScreen(doctor: doc))
                              : _open(const DoctorDirectoryScreen()),
                        ),
                      ),
                    ],
                  ),
                ],
              )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const GlassSurface.dark(
                            borderRadius: 18,
                        blur: 16,
                        padding: EdgeInsets.all(12),
                        child: Icon(CupertinoIcons.calendar_badge_plus,
                            color: Colors.white, size: 24),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Book your next visit',
                              style: AppTheme.display(
                                fontSize: 19,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Pick a verified specialist & 20-minute slot',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.86),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 15),
                  Container(
                    height: 1,
                    color: Colors.white.withValues(alpha: 0.22),
                  ),
                  const SizedBox(height: 15),
                  Row(
                    children: [
                      Expanded(
                        child: _cardInfoItem(
                          icon: CupertinoIcons.calendar,
                          label: 'Date',
                          value: 'Flexible 7 days',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _cardInfoItem(
                          icon: CupertinoIcons.alarm,
                          label: 'Duration',
                          value: '20 min session',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => _open(const DoctorDirectoryScreen()),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: kPrimaryBlue,
                            elevation: 0,
                            minimumSize: const Size(0, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Find a Specialist',
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _glassCardButton(
                          label: 'My Visits',
                          onTap: () => setState(() => _tab = 2),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cardInfoItem({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      children: [
        GlassSurface.dark(
          borderRadius: 20,
          blur: 16,
          elevated: false,
          padding: const EdgeInsets.all(9),
          child: Icon(icon, size: 17, color: Colors.white),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: Colors.white.withValues(alpha: 0.78),
                ),
              ),
              const SizedBox(height: 1),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _glassCardButton({
    required String label,
    required VoidCallback onTap,
  }) {
    return GlassSurface.dark(
      borderRadius: 24,
      blur: 18,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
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
    required _BentoTone tone,
    required VoidCallback onTap,
  }) {
    final isLight = tone == _BentoTone.light || tone == _BentoTone.teal;
    final Gradient? grad = switch (tone) {
      _BentoTone.blue => AppTheme.electricBlueGradient,
      _BentoTone.orange => AppTheme.orangeGradient,
      _ => null,
    };
    final Color? solidBg = switch (tone) {
      _BentoTone.black => kInkBlack,
      _BentoTone.teal => kTealSoft,
      _BentoTone.light => kCanvas,
      _ => null,
    };
    final Color shadowColor = switch (tone) {
      _BentoTone.blue => kPrimaryBlue.withValues(alpha: 0.13),
      _BentoTone.orange => kOrange.withValues(alpha: 0.15),
      _BentoTone.black => kInkBlack.withValues(alpha: 0.16),
      _ => Colors.transparent,
    };
    final Color arrowBg = switch (tone) {
      _BentoTone.blue => Colors.white,
      _BentoTone.orange => Colors.white,
      _BentoTone.black => Colors.white.withValues(alpha: 0.15),
      _BentoTone.teal => kCard,
      _BentoTone.light => kPrimaryBlueSoft,
    };
    final Color arrowFg = switch (tone) {
      _BentoTone.blue => kInkBlack,
      _BentoTone.orange => kOrange,
      _BentoTone.black => Colors.white,
      _BentoTone.teal => kTeal,
      _BentoTone.light => kPrimaryBlue,
    };

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: solidBg,
            gradient: grad,
            borderRadius: BorderRadius.circular(24),
            border: isLight ? Border.all(color: (tone == _BentoTone.teal ? kTeal : kBorder).withValues(alpha: tone == _BentoTone.teal ? 0.22 : 0.75)) : null,
            boxShadow: [
              if (!isLight)
                BoxShadow(
                  color: shadowColor,
                  blurRadius: 18,
                  offset: const Offset(0, 8),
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
                            fontSize: 25,
                            fontWeight: FontWeight.w700,
                            color: isLight ? kTextDark : Colors.white,
                          ),
                        ),
                        Text(
                          unit,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: isLight ? kTextMuted : Colors.white.withValues(alpha: 0.82),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(color: arrowBg, shape: BoxShape.circle),
                    child: Icon(CupertinoIcons.arrow_up_right, size: 16, color: arrowFg),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: AppTheme.display(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: isLight ? kTextDark : Colors.white,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  color: isLight ? kTextSub : Colors.white.withValues(alpha: 0.84),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Portrait card with frosted-glass bottom bar (inspired by image_9ac6f5.png!)
  Widget _topDoctorCard(Doctor doc) {
    final img = resolvePhotoProvider(doc.profilePhotoPath);
    return GestureDetector(
      onTap: () => _open(DoctorDetailScreen(doctor: doc)),
      child: Container(
        width: 176,
        decoration: BoxDecoration(
          color: kPrimaryBlueSoft,
          borderRadius: BorderRadius.circular(24),
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: kBorder, width: 1),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Stack(
          fit: StackFit.expand,
          children: [
            if (img != null)
              Image(image: img, fit: BoxFit.cover, alignment: Alignment.topCenter)
            else
              Center(
                child: Text(
                  doc.name.isNotEmpty ? doc.name[0] : 'D',
                  style: AppTheme.display(fontSize: 36, fontWeight: FontWeight.w700),
                ),
              ),

            // Top-left verified rating badge
            Positioned(
              left: 10,
              top: 10,
              child: GlassSurface(
                borderRadius: 16,
                blur: 10,
                tint: Colors.white.withValues(alpha: 0.85),
                borderColor: Colors.white.withValues(alpha: 0.6),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(CupertinoIcons.star_fill, size: 11, color: Color(0xFFF59E0B)),
                    SizedBox(width: 4),
                    Text(
                      '4.9',
                      style: TextStyle(
                          fontSize: 11.5, fontWeight: FontWeight.w800, color: kTextDark),
                    ),
                  ],
                ),
              ),
            ),

            // Bottom Frosted-Glass Doctor Info Strip
            Positioned(
              left: 8,
              right: 8,
              bottom: 8,
              child: GlassSurface.dark(
                borderRadius: 18,
                blur: 18,
                padding: const EdgeInsets.fromLTRB(11, 9, 9, 9),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            doc.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.display(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            doc.specialty,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.white.withValues(alpha: 0.82),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 28,
                      height: 28,
                      decoration: const BoxDecoration(
                        color: kPrimaryBlue,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(CupertinoIcons.arrow_up_right,
                          size: 14, color: Colors.white),
                    ),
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

  // ---------------- HEALTH RECORDS TAB (ORANGE - WHITE + UNIFIED PAGE TITLE) ----------------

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
        child: RefreshIndicator(
          color: kOrange,
          onRefresh: _sync,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 112),
          children: [
            Text('Health Records', style: AppTheme.pageTitle()),
            const SizedBox(height: 4),
            const Text(
              'Your vitals, prescriptions, lab reports, and medical summary.',
              style: TextStyle(color: kTextSub, fontSize: 13.5),
            ),
            const SizedBox(height: 18),

            // Clinical Orange summary banner
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
              decoration: BoxDecoration(
                gradient: AppTheme.orangeGradient,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Row(
                children: [
                  const Icon(CupertinoIcons.heart_circle_fill, color: Colors.white, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      bmi != null
                          ? 'BMI ${bmi.value.toStringAsFixed(1)} (${bmi.categoryLabel}) • $meds active medicine(s)'
                          : 'Keep your vitals, allergies, and lab reports updated for faster visits.',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            Text('Records & Tools', style: AppTheme.sectionTitle()),
            const SizedBox(height: 10),

            // Unified crisp white grouped card (clean rhythm, zero clutter!)
            Container(
              decoration: BoxDecoration(
                color: kCard,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: kBorder),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  _recRow(CupertinoIcons.capsule_fill, 'Prescriptions',
                      meds == 0 ? 'No active medicines yet' : '$meds active medicine(s)',
                      () => _open(PrescriptionsScreen(patientId: pid)),
                      iconColor: kOrange),
                  const Divider(height: 1, indent: 56, color: kBorder),
                  _recRow(CupertinoIcons.lab_flask_solid, 'Test Results',
                      tests.isEmpty ? 'No tests recommended yet' : '${tests.length} diagnostic test(s)',
                      () => _open(TestResultsScreen(patientId: pid)),
                      iconColor: kTeal),
                  const Divider(height: 1, indent: 56, color: kBorder),
                  _recRow(CupertinoIcons.doc_plaintext, 'Checkup Reports',
                      reports == 0 ? 'No checkup reports yet' : '$reports doctor report(s)',
                      () => _open(CheckupReportsScreen(patientId: pid)),
                      iconColor: kTeal),
                  const Divider(height: 1, indent: 56, color: kBorder),
                  _recRow(CupertinoIcons.heart_fill, 'BMI & Body Vitals',
                      bmi != null ? '${bmi.value.toStringAsFixed(1)} • ${bmi.categoryLabel}' : 'Measure adult BMI score',
                      () => _open(const BmiScreen()),
                      iconColor: kOrange),
                  const Divider(height: 1, indent: 56, color: kBorder),
                  _recRow(CupertinoIcons.shield_lefthalf_fill, 'Medical History',
                      history == null ? 'Add allergies & conditions' : 'Updated ${formatDay(history.updatedAt)}',
                      () => _open(MedicalHistoryScreen(patientId: pid)),
                      iconColor: kTextDanger),
                  const Divider(height: 1, indent: 56, color: kBorder),
                  _recRow(CupertinoIcons.creditcard_fill, 'Payment Receipts',
                      'Consultation invoices & refunds',
                      () => _open(PaymentHistoryScreen(userId: pid, isDoctor: false)),
                      iconColor: kPrimaryBlue),
                ],
              ),
            ),
          ],
          ),
        ),
      ),
    );
  }

  Widget _recRow(IconData icon, String title, String sub, VoidCallback onTap, {Color iconColor = kOrange}) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      leading: Icon(icon, color: iconColor, size: 22),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: kTextDark)),
      subtitle: Text(sub, style: const TextStyle(fontSize: 12.5, color: kTextSub)),
      trailing: const Icon(CupertinoIcons.chevron_right, size: 16, color: kTextMuted),
      onTap: onTap,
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
            Text('Terms & Privacy Policy',
                style: AppTheme.display(fontSize: 19, fontWeight: FontWeight.w700)),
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
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: kTextDark),
              ),
            ),
            if (trailingText != null && trailingText.isNotEmpty) ...[
              Text(
                trailingText,
                style: const TextStyle(fontSize: 13, color: kPrimaryBlue, fontWeight: FontWeight.w700),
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

    return Container(
      color: kCanvas,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 112),
          children: [
            Row(
              children: [
                Text('Profile', style: AppTheme.pageTitle()),
                const Spacer(),
                GestureDetector(
                  onTap: _logout,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                    child: Text(
                      'Logout',
                      style: TextStyle(color: kTextDanger, fontSize: 14.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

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
                          child: ProfileAvatar(name: user.name, photoPath: user.profilePhotoPath, radius: 46),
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
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kPrimaryBlue)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(user.name, style: AppTheme.display(fontSize: 22, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 3),
                  Text(email, style: const TextStyle(fontSize: 13, color: kTextSub)),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(color: kInkBlack, borderRadius: BorderRadius.circular(20)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(CupertinoIcons.checkmark_seal_fill, size: 14, color: Colors.white),
                        const SizedBox(width: 6),
                        Text(
                          blood.isNotEmpty ? 'Healthbook ID • $blood' : 'Healthbook ID • $shortId',
                          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),

            _EmergencyCard(patientId: user.id),
            const SizedBox(height: 22),

            Text('Settings', style: AppTheme.sectionTitle()),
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

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
      extendBody: true,
      backgroundColor: kCard,
      body: body,
      // Unified navbar background & accent color across the entire app!
      bottomNavigationBar: FloatingIosNavBar(
        currentIndex: _tab,
        activeColor: kPrimaryBlue,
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
              Expanded(
                child: Text('Emergency Medical ID',
                    style: AppTheme.display(fontSize: 15.5, fontWeight: FontWeight.w700)),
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

enum _BentoTone { blue, black, teal, light, orange }
