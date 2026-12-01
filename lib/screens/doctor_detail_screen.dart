import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

// Modern, airy Doctor Details & Booking Screen (clean light-azure editorial hero + crisp white stats)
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
        paymentStatus: 'paid',
        paymentMethod: receipt.method.label,
        transactionId: receipt.transactionId,
      );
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
    final expLabel = doc.yearsOfExperience > 0 ? '${doc.yearsOfExperience} years' : 'Verified';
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

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
      backgroundColor: kCard,
      body: Column(
        children: [
          // Main Scrollable Body (airy soft-blue top showcase seamlessly joins the white content)
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                // ELEGANT LIGHT-AZURE EDITORIAL TOP SECTION (no bleeding shadows!)
                Container(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFE7F0FD), Color(0xFFF2F6FE)],
                    ),
                    borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
                    border: Border(
                      bottom: BorderSide(color: kBorder.withValues(alpha: 0.7), width: 1),
                    ),
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                      child: Column(
                        children: [
                          // Clean top bar
                          Row(
                            children: [
                              IosCircleButton(
                                icon: CupertinoIcons.chevron_back,
                                onTap: () => Navigator.pop(context),
                              ),
                              Expanded(
                                child: Text(
                                  'Doctor Details',
                                  textAlign: TextAlign.center,
                                  style: AppTheme.display(fontSize: 18.5, fontWeight: FontWeight.w700),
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
                          const SizedBox(height: 18),

                          // Editorial Split Header: Clean Left Info + Large Framed Portrait Right
                          _editorialDoctorHeader(doc, fee ?? 800, verified),
                          const SizedBox(height: 16),

                          // 3 Crisp Pure White Stat Cards sitting cleanly on the soft ice-blue surface
                          Row(
                            children: [
                              _statCard(CupertinoIcons.briefcase, expLabel, 'Experience'),
                              const SizedBox(width: 10),
                              _statCard(
                                CupertinoIcons.star,
                                verified ? '4.9' : 'New',
                                verified ? 'Rating' : 'Status',
                              ),
                              const SizedBox(width: 10),
                              _statCard(CupertinoIcons.person_2, patientCount, 'Patients'),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // White Content Section: About, Visit Type, Date Strip, Time Slot Slider
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text('About', style: AppTheme.sectionTitle()),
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
                        style: const TextStyle(fontSize: 13.5, color: kTextSub, height: 1.48),
                      ),
                      const SizedBox(height: 20),

                      if (!verified)
                        const EmptyStateBox(
                          icon: CupertinoIcons.hourglass,
                          title: 'Verification Pending',
                          subtitle: 'This doctor cannot take bookings until license verification is complete.',
                        )
                      else ...[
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

                        // Unified Date Pill Strip (zero clipped bottom edges!)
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

                        // Unified Time Slot Slider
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
              ],
            ),
          ),

          if (verified)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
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
            ),
        ],
      ),
    ),
    );
  }

  // Modern airy doctor hero: crisp typography + qualifications + fee on left, large portrait on right
  Widget _editorialDoctorHeader(Doctor doc, double fee, bool verified) {
    final img = resolvePhotoProvider(doc.profilePhotoPath);
    final quals = doc.qualifications.isNotEmpty
        ? doc.qualifications.join(', ')
        : doc.hospitalAffiliation;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      doc.specialty,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: kPrimaryBlue,
                      ),
                    ),
                  ),
                  if (verified) ...[
                    const SizedBox(width: 5),
                    const Icon(CupertinoIcons.checkmark_seal_fill, size: 14, color: kPrimaryBlue),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              Text(
                doc.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.display(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: kTextDark,
                  height: 1.12,
                ),
              ),
              if (quals.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  quals,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: kTextSub,
                    height: 1.35,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    formatBdt(fee),
                    style: AppTheme.display(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: kPrimaryBlue,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Text(
                    '/ session',
                    style: TextStyle(fontSize: 12.5, color: kTextMuted, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 14),

        // Large, clean modern portrait card (crisp white frame, zero harsh shadow bleed)
        Container(
          width: 136,
          height: 162,
          decoration: BoxDecoration(
            color: kCard,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: [
              BoxShadow(
                color: kInkBlack.withValues(alpha: 0.06),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: img != null
              ? Image(image: img, fit: BoxFit.cover, alignment: Alignment.topCenter)
              : Center(
                  child: Text(
                    doc.name.isNotEmpty ? doc.name[0] : 'D',
                    style: AppTheme.display(fontSize: 38, fontWeight: FontWeight.w700, color: kPrimaryBlue),
                  ),
                ),
        ),
      ],
    );
  }

  // Clean pure white stat tile with top-right outline icon (matches reference phone 2!)
  Widget _statCard(IconData icon, String value, String label) => Expanded(
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
          decoration: BoxDecoration(
            color: kCard,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: kBorder.withValues(alpha: 0.7)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: Icon(icon, size: 16, color: kPrimaryBlue),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.display(fontSize: 15.5, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 1),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5, color: kTextMuted, fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
      );
}
