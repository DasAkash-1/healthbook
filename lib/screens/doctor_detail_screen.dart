import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/app_models.dart';
import '../models/payment_models.dart';
import '../services/auth_service.dart';
import '../services/clinic_store.dart';
import '../services/payment_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_ui.dart';
import 'my_appointments_screen.dart';
import 'payment_checkout_screen.dart';

// Modern Doctor Details & Booking Screen (floating big-portrait hero + shared DatePillStrip & TimeSlotSlider)
class DoctorDetailScreen extends StatefulWidget {
  final Doctor doctor;
  const DoctorDetailScreen({super.key, required this.doctor});

  @override
  State<DoctorDetailScreen> createState() => _DoctorDetailScreenState();
}

class _DoctorDetailScreenState extends State<DoctorDetailScreen> {
  late final List<DateTime> _days;
  late DateTime _selectedDay;
  DateTime? _selectedSlot;
  String _visitType = kVisitTypes.first;
  final _noteCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final t = DateTime.now();
    final start = DateTime(t.year, t.month, t.day);
    _days = List.generate(kBookingWindowDays, (i) => start.add(Duration(days: i)));
    _selectedDay = _days.firstWhere(
      (d) => clinicStore.availableSlotsOn(widget.doctor.id, d).isNotEmpty,
      orElse: () => _days.first,
    );
    _syncSlot();
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  String _fmtAmPm(DateTime dt) {
    final h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    return '${two(h12)}:${two(dt.minute)} ${dt.hour >= 12 ? 'PM' : 'AM'}';
  }

  void _syncSlot() {
    final slots = clinicStore.availableSlotsOn(widget.doctor.id, _selectedDay);
    _selectedSlot = slots.isNotEmpty ? slots.first : null;
  }

  Future<void> _callAssistant(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Assistant Phone: $phone')),
      );
    }
  }

  void _showChamberSheet() {
    final doc = widget.doctor;
    showModalBottomSheet(
      context: context,
      backgroundColor: kCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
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
            Text(doc.name, style: AppTheme.display(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(doc.specialty, style: const TextStyle(color: kPrimaryBlue, fontWeight: FontWeight.w700)),
            if (doc.biography.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(doc.biography, style: const TextStyle(fontSize: 13.5, color: kTextSub, height: 1.45)),
            ],
            const Divider(height: 24, color: kBorder),
            if (doc.hospitalAffiliation.isNotEmpty) ...[
              _sheetRow(CupertinoIcons.building_2_fill, 'Hospital', doc.hospitalAffiliation),
              const SizedBox(height: 10),
            ],
            if (doc.chamberAddress.isNotEmpty) ...[
              _sheetRow(CupertinoIcons.location_solid, 'Chamber', doc.chamberAddress),
              const SizedBox(height: 10),
            ],
            if (doc.qualifications.isNotEmpty) ...[
              _sheetRow(CupertinoIcons.rosette, 'Qualifications', doc.qualifications.join(', ')),
              const SizedBox(height: 10),
            ],
            if (doc.assistantPhone.isNotEmpty)
              _sheetRow(CupertinoIcons.phone_fill, 'Assistant Desk', doc.assistantPhone),
          ],
        ),
      ),
    );
  }

  Widget _sheetRow(IconData icon, String label, String val) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: kInkBlack),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 12, color: kTextMuted)),
                Text(val, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kTextDark)),
              ],
            ),
          ),
        ],
      );

  Future<void> _bookAndPay() async {
    final user = authService.currentUser;
    final slot = _selectedSlot;
    if (user == null || slot == null) return;

    final fee = clinicStore.feeForSlot(widget.doctor.id, slot);
    if (fee == null) return;

    final tempRef = 'tmp_${user.id}_${slot.millisecondsSinceEpoch}';
    final result = await Navigator.push<PaymentCheckoutResult>(
      context,
      MaterialPageRoute(
        builder: (_) => PaymentCheckoutScreen(
          doctor: widget.doctor,
          slotStart: slot,
          visitType: _visitType,
          consultationFee: fee,
          patientId: user.id,
          patientName: user.name,
          patientEmail: user.email.isNotEmpty ? user.email : user.id,
          appointmentRef: tempRef,
        ),
      ),
    );
    if (result == null || !mounted) return;
    final receipt = result.receipt;

    try {
      final appt = clinicStore.requestAppointment(
        patientId: user.id,
        patientName: user.name,
        doctorId: widget.doctor.id,
        start: slot,
        visitType: _visitType,
        note: _noteCtrl.text.trim(),
      );
      appt.paymentStatus = 'paid';
      appt.paymentMethod = receipt.method.label;
      appt.transactionId = receipt.transactionId;
      await paymentService.bindAppointmentId(tempRef, appt.id);

      if (!mounted) return;
      _syncSlot();
      setState(() {});
      if (result.goHome) {
        Navigator.popUntil(context, (route) => route.isFirst);
      } else {
        Navigator.push(context, MaterialPageRoute(builder: (_) => const MyAppointmentsScreen()));
      }
    } on BookingException catch (e) {
      await paymentService.refundForAppointment(tempRef, reason: e.message);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${e.message} Payment automatically refunded.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final doc = widget.doctor;
    final verified = clinicStore.isVerified(doc.id);
    final slots = clinicStore.availableSlotsOn(doc.id, _selectedDay);
    final selectedIdx = _selectedSlot != null ? slots.indexOf(_selectedSlot!) : 0;
    final safeIdx = selectedIdx >= 0 ? selectedIdx : 0;

    final fee = _selectedSlot != null
        ? clinicStore.feeForSlot(doc.id, _selectedSlot!)
        : (slots.isNotEmpty ? clinicStore.feeForSlot(doc.id, slots.first) : 800.0);
    final expLabel = doc.yearsOfExperience > 0 ? '${doc.yearsOfExperience} Yr+' : 'Verified';
    final patientCount = doc.yearsOfExperience > 0 ? '${doc.yearsOfExperience * 420}+' : '500+';

    final bioText = doc.biography.trim().isNotEmpty
        ? doc.biography.trim()
        : '${doc.name} is a verified ${doc.specialty} specialist'
            '${doc.hospitalAffiliation.isNotEmpty ? ' affiliated with ${doc.hospitalAffiliation}' : ''}'
            '${doc.chamberAddress.isNotEmpty ? ', consulting at ${doc.chamberAddress}' : ''}.';

    final sliderItems = [
      for (final s in slots)
        TimeSlotItem(
          label: _fmtAmPm(s),
          sublabel:
              '${kSlotLength.inMinutes} min session • ${formatBdt(clinicStore.feeForSlot(doc.id, s) ?? 800)}',
          statusDotColor: kTextSuccess,
        ),
    ];

    return Scaffold(
      backgroundColor: kCard,
      body: SafeArea(
        child: Column(
          children: [
            // Clean Crisp White Top App Bar (<   Doctor Details   [Call] [•••])
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
              child: Row(
                children: [
                  IosCircleButton(
                    icon: CupertinoIcons.chevron_back,
                    onTap: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: Text(
                      'Doctor Details',
                      textAlign: TextAlign.center,
                      style: AppTheme.display(fontSize: 19, fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (doc.assistantPhone.isNotEmpty) ...[
                    IosCircleButton(
                      icon: CupertinoIcons.phone,
                      onTap: () => _callAssistant(doc.assistantPhone),
                    ),
                    const SizedBox(width: 8),
                  ],
                  IosCircleButton(
                    icon: CupertinoIcons.ellipsis,
                    onTap: _showChamberSheet,
                  ),
                ],
              ),
            ),

            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
                children: [
                  // MODERN FLOATING ROUNDED HERO CARD WITH BIG EDITORIAL PORTRAIT
                  _heroDoctorCard(doc, fee ?? 800, verified),
                  const SizedBox(height: 14),

                  // 3 Clean Soft-Ice Stat Pills (Patients | Experience | Chamber)
                  Row(
                    children: [
                      _statPill(CupertinoIcons.person_2_fill, patientCount, 'Patients'),
                      const SizedBox(width: 10),
                      _statPill(CupertinoIcons.briefcase_fill, expLabel, 'Experience'),
                      const SizedBox(width: 10),
                      _statPill(
                        CupertinoIcons.checkmark_seal_fill,
                        verified ? '4.9 ★' : 'Pending',
                        verified ? 'Verified' : 'Status',
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Details / About Section
                  Row(
                    children: [
                      Text('Details', style: AppTheme.sectionTitle()),
                      const Spacer(),
                      GestureDetector(
                        onTap: _showChamberSheet,
                        child: const Text(
                          'Chamber info',
                          style: TextStyle(
                            color: kPrimaryBlue,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    bioText,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13.5, color: kTextSub, height: 1.45),
                  ),
                  const SizedBox(height: 20),

                  if (!verified)
                    const EmptyStateBox(
                      icon: CupertinoIcons.hourglass,
                      title: 'Verification Pending',
                      subtitle: 'This doctor cannot take bookings until license verification is complete.',
                    )
                  else ...[
                    // Visit Type Pills
                    Text('Visit Type', style: AppTheme.sectionTitle()),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 40,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: kVisitTypes.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, i) {
                          final t = kVisitTypes[i];
                          final sel = _visitType == t;
                          return GestureDetector(
                            onTap: () => setState(() => _visitType = t),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.symmetric(horizontal: 17),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: sel ? kInkBlack : kCanvas,
                                borderRadius: BorderRadius.circular(22),
                                border: Border.all(color: sel ? kInkBlack : kBorder),
                              ),
                              child: Text(
                                t,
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
                    const SizedBox(height: 22),

                    // SHARED UNIFIED DATE PILL STRIP (same exact design as Doctor Schedule!)
                    DatePillStrip(
                      days: _days,
                      selectedDay: _selectedDay,
                      title: 'Choose a Date',
                      subtitle: 'Pick your preferred consultation day',
                      hasDot: (d) => clinicStore.availableSlotsOn(doc.id, d).isNotEmpty,
                      onSelected: (d) => setState(() {
                        _selectedDay = d;
                        _syncSlot();
                      }),
                    ),
                    const SizedBox(height: 22),

                    // SHARED UNIFIED TIME SLOT SLIDER
                    Row(
                      children: [
                        Text('Select Time Slot', style: AppTheme.sectionTitle()),
                        const Spacer(),
                        Text(
                          '${slots.length} open',
                          style: const TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w700, color: kTextSub),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TimeSlotSlider(
                      items: sliderItems,
                      selectedIndex: safeIdx,
                      accentColor: kPrimaryBlue,
                      emptyMessage: 'No open slots on this date. Pick another day above.',
                      onChanged: (idx) {
                        if (idx >= 0 && idx < slots.length) {
                          setState(() => _selectedSlot = slots[idx]);
                        }
                      },
                    ),
                    const SizedBox(height: 16),

                    TextField(
                      controller: _noteCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        fillColor: kCanvas,
                        labelText: 'Note for the doctor (optional)',
                        hintText: 'Brief symptoms or previous reports',
                      ),
                    ),
                  ],
                ],
              ),
            ),

            if (verified)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _selectedSlot == null ? null : _bookAndPay,
                    child: Text(
                      _selectedSlot == null
                          ? 'Select a Time Slot'
                          : 'Book Appointment • ${formatBdt(fee ?? 800)}',
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // Modern floating Electric Blue card with big right-aligned portrait (inspired by doctor profile.jpeg!)
  Widget _heroDoctorCard(Doctor doc, double fee, bool verified) {
    final img = resolvePhotoProvider(doc.profilePhotoPath);
    return Container(
      height: 214,
      decoration: BoxDecoration(
        gradient: AppTheme.electricBlueGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: kPrimaryBlue.withValues(alpha: 0.24),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // Soft ambient glow orbs behind text & portrait
          Positioned(
            left: -30,
            bottom: -36,
            child: Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.12),
              ),
            ),
          ),
          Positioned(
            right: 90,
            top: -40,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.10),
              ),
            ),
          ),

          Row(
            children: [
              // Left Typography & Fee Stack
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 10, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GlassSurface(
                        borderRadius: 16,
                        blur: 10,
                        tint: Colors.white.withValues(alpha: 0.22),
                        borderColor: Colors.white.withValues(alpha: 0.34),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(CupertinoIcons.star_fill,
                                size: 12, color: Color(0xFFFDE047)),
                            const SizedBox(width: 5),
                            Text(
                              verified ? '4.9' : 'New',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        doc.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.display(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        doc.specialty,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.88),
                        ),
                      ),
                      const Spacer(),
                      GlassSurface(
                        borderRadius: 18,
                        blur: 10,
                        tint: kInkBlack.withValues(alpha: 0.28),
                        borderColor: Colors.white.withValues(alpha: 0.22),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              formatBdt(fee),
                              style: AppTheme.display(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '/ visit',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Colors.white.withValues(alpha: 0.82),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Right Big Modern Portrait Frame
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 12, 12, 12),
                child: Container(
                  width: 142,
                  height: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.42),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: kInkBlack.withValues(alpha: 0.16),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: img != null
                      ? Image(image: img, fit: BoxFit.cover, alignment: Alignment.topCenter)
                      : Center(
                          child: Text(
                            doc.name.isNotEmpty ? doc.name[0] : 'D',
                            style: AppTheme.display(
                                fontSize: 40, fontWeight: FontWeight.w700, color: Colors.white),
                          ),
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statPill(IconData icon, String value, String label) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 10),
          decoration: BoxDecoration(
            color: kCanvas,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: kBorder.withValues(alpha: 0.8)),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 13.5, color: kPrimaryBlue),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.display(fontSize: 14.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(label, style: const TextStyle(fontSize: 11.5, color: kTextSub)),
            ],
          ),
        ),
      );
}
