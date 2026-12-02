////
// [doctor_detail_screen.dart] doctor er full profile, chamber map preview, Visit Type, DatePillStrip, TimeSlotSlider, auto record-share toggle ar 4-step payment checkout launch
//
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/app_models.dart';
import '../models/payment_models.dart';
import '../services/auth_service.dart';
import '../services/clinic_store.dart';
import '../services/clinical_sync_service.dart';
import '../services/payment_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_ui.dart';
import '../widgets/chamber_map.dart';
import 'home_page.dart';
import 'payment_checkout_screen.dart';

// Two-Tone Doctor Profile & Booking Screen:
// Upper showcase in luminous new Healthbook Blue + flat dark-frosted stat boxes;
// Lower booking surface from "About" downward in pure crisp white.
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
  bool _shareRecords = true;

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

  ////
  // booking + payment checkout + auto record share logic
  //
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
        patientPhotoPath: user.profilePhotoPath ?? '',
        doctorId: widget.doctor.id,
        start: slot,
        visitType: _visitType,
        note: _noteCtrl.text.trim(),
        paymentStatus: 'paid',
        paymentMethod: receipt.method.label,
        transactionId: receipt.transactionId,
      );
      await paymentService.bindAppointmentId(tempRef, appt.id);
      if (_shareRecords) {
        await clinicalSyncService.authorizeDoctorInCloud(user.id, widget.doctor.id);
      }

      if (!mounted) return;
      _syncSlot();
      setState(() {});
      if (result.goHome) {
        Navigator.popUntil(context, (route) => route.isFirst);
      } else {
        // booking shesh hole direct Visits tab e niye jay (bottom nav thakbe, stale booking page thakbe na)
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const HomePage(initialTab: 2)),
          (_) => false,
        );
      }
    } on BookingException catch (e) {
      await paymentService.refundForAppointment(tempRef, reason: e.message);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${e.message} Payment automatically refunded.')),
      );
    }
  }

  Widget _glassIconButton({required IconData icon, required VoidCallback onTap}) {
    return GlassSurface.dark(
      borderRadius: 21,
      blur: 16,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(icon, size: 18, color: Colors.white),
          ),
        ),
      ),
    );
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
    final expLabel = doc.yearsOfExperience > 0 ? '${doc.yearsOfExperience} Years' : 'Verified';
    final patientCount = doc.yearsOfExperience > 0 ? '${doc.yearsOfExperience * 420}+' : '500+';
    final reviewLabel = verified ? '4.9' : 'New';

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
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: kCard,
        body: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  // UPPER PART: Luminous New Blue Showcase with Rounded White Sheet rising from "About"
                  Container(
                    decoration: const BoxDecoration(
                      gradient: AppTheme.electricBlueGradient,
                    ),
                    clipBehavior: Clip.hardEdge,
                    child: Stack(
                      children: [
                        // Smooth edge-to-edge ambient circles
                        Positioned(
                          right: -46,
                          top: -40,
                          child: Container(
                            width: 190,
                            height: 190,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withValues(alpha: 0.12),
                            ),
                          ),
                        ),
                        Positioned(
                          left: -52,
                          bottom: -16,
                          child: Container(
                            width: 170,
                            height: 170,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withValues(alpha: 0.08),
                            ),
                          ),
                        ),

                        Column(
                          children: [
                            SafeArea(
                              bottom: false,
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
                                child: Column(
                                  children: [
                                    // Crisp white header with flat dark-frosted circular controls
                                    Row(
                                      children: [
                                        _glassIconButton(
                                          icon: CupertinoIcons.chevron_back,
                                          onTap: () => Navigator.pop(context),
                                        ),
                                        Expanded(
                                          child: Text(
                                            'Doctor Details',
                                            textAlign: TextAlign.center,
                                            style: AppTheme.display(
                                              fontSize: 18.5,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                        if (doc.assistantPhone.isNotEmpty) ...[
                                          _glassIconButton(
                                            icon: CupertinoIcons.phone,
                                            onTap: () => _callAssistant(doc.assistantPhone),
                                          ),
                                          const SizedBox(width: 8),
                                        ],
                                        _glassIconButton(
                                          icon: CupertinoIcons.ellipsis,
                                          onTap: _showChamberSheet,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 20),

                                    // Split Editorial Doctor Info + Concentric Square Portrait
                                    _heroDoctorHeader(doc, fee ?? 800, verified),
                                    const SizedBox(height: 18),

                                    // 3 Balanced Flat Dark-Frosted Stat Boxes (Experience · Rating · Patients)
                                    Row(
                                      children: [
                                        _glassStatBox(
                                          icon: CupertinoIcons.briefcase_fill,
                                          iconColor: Colors.white,
                                          value: expLabel,
                                          label: 'Experience',
                                        ),
                                        const SizedBox(width: 10),
                                        _glassStatBox(
                                          icon: CupertinoIcons.star_fill,
                                          iconColor: const Color(0xFFFDE047),
                                          value: reviewLabel,
                                          label: verified ? 'Rating' : 'Status',
                                        ),
                                        const SizedBox(width: 10),
                                        _glassStatBox(
                                          icon: CupertinoIcons.person_2_fill,
                                          iconColor: Colors.white,
                                          value: patientCount,
                                          label: 'Patients',
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            // Rounded White Sheet Top Cap rising seamlessly into the blue hero
                            Container(
                              height: 30,
                              width: double.infinity,
                              decoration: const BoxDecoration(
                                color: kCard,
                                borderRadius: BorderRadius.vertical(top: Radius.circular(34)),
                              ),
                              alignment: Alignment.center,
                              child: Container(
                                width: 40,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: kBorder,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // LOWER PART: Pure Crisp White from "About" downward
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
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
                        const SizedBox(height: 7),
                        Text(
                          bioText,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13.5, color: kTextSub, height: 1.5),
                        ),
                        const SizedBox(height: 22),

                        // Interactive In-App Chamber Location Map
                        Builder(builder: (_) {
                          final chamberPoint = chamberLatLngFor(doc);
                          final chamberLabel = doc.chamberAddress.trim().isNotEmpty
                              ? doc.chamberAddress.trim()
                              : (doc.hospitalAffiliation.trim().isNotEmpty
                                  ? doc.hospitalAffiliation.trim()
                                  : 'Sylhet Medical Chamber');
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text('Chamber Location', style: AppTheme.sectionTitle()),
                                  const Spacer(),
                                  GestureDetector(
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => ChamberMapViewerScreen(
                                          doctor: doc,
                                          point: chamberPoint,
                                        ),
                                      ),
                                    ),
                                    child: const Text(
                                      'Full map',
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
                              Row(
                                children: [
                                  const Icon(CupertinoIcons.location_solid,
                                      size: 13.5, color: kPrimaryBlue),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: Text(
                                      chamberLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: kTextSub,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              ChamberMapPreview(
                                point: chamberPoint,
                                title: doc.name,
                                doctorPhotoPath: doc.profilePhotoPath,
                                height: 184,
                                interactive: true,
                                onExpandTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ChamberMapViewerScreen(
                                      doctor: doc,
                                      point: chamberPoint,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        }),
                        const SizedBox(height: 22),

                        if (!verified)
                          const EmptyStateBox(
                            icon: CupertinoIcons.hourglass,
                            title: 'Verification Pending',
                            subtitle:
                                'This doctor cannot take bookings until license verification is complete.',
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
                                    ////
                                    // visit type chip (selected -> obsidian glass)
                                    //
                                    decoration: sel
                                        ? obsidianBoxDecoration(radius: 22)
                                        : BoxDecoration(
                                            color: kCanvas,
                                            borderRadius: BorderRadius.circular(22),
                                            border: Border.all(color: kBorder),
                                          ),
                                    //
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
                          const SizedBox(height: 12),
                          // booking er somoy patient chaile doctor k medical history & prescription access dibe
                          Container(
                            decoration: BoxDecoration(
                              color: kCanvas,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: kBorder),
                            ),
                            child: SwitchListTile.adaptive(
                              value: _shareRecords,
                              activeTrackColor: kPrimaryBlue,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                              title: const Text(
                                'Share medical history & prescriptions',
                                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: kTextDark),
                              ),
                              subtitle: const Text(
                                'Lets this doctor view vitals, allergies & prescribe medicines (revoke anytime).',
                                style: TextStyle(fontSize: 12, color: kTextSub),
                              ),
                              onChanged: (v) => setState(() => _shareRecords = v),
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

  // Split Hero Row: Crisp white identity & fee on left, concentric framed portrait on right
  // doctor detail er top blue card — kMint verified specialty pill, qualifications, fee ar portrait
  Widget _heroDoctorHeader(Doctor doc, double fee, bool verified) {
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
              GlassSurface.dark(
                borderRadius: 16,
                blur: 16,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        doc.specialty,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    if (verified) ...[
                      const SizedBox(width: 5),
                      const Icon(CupertinoIcons.checkmark_seal_fill, size: 13.5, color: kMint),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                doc.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.display(
                  fontSize: 23,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  height: 1.14,
                ),
              ),
              if (quals.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  quals,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Colors.white.withValues(alpha: 0.85),
                    height: 1.35,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    formatBdt(fee),
                    style: AppTheme.display(
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '/ session',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.8),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 14),

        // Concentric crisp-framed rounded-square portrait (outer radius 24, 3px frame -> inner radius 21!)
        DoctorPortrait(
          name: doc.name,
          photoPath: doc.profilePhotoPath,
          width: 134,
          height: 158,
          radius: 24,
          frameColor: Colors.white,
          framePadding: 3,
          borderColor: Colors.white.withValues(alpha: 0.55),
          borderWidth: 1,
        ),
      ],
    );
  }

  // Flat dark frosted-glass stat tile (Experience · Rating · Patients) inside the blue upper card
  // blue header er niche 3 ta dark frosted-glass stat tile (Experience, Rating, Patients)
  Widget _glassStatBox({
    required IconData icon,
    required Color iconColor,
    required String value,
    required String label,
  }) {
    return Expanded(
      child: GlassSurface.dark(
        borderRadius: 18,
        blur: 16,
        padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Icon(icon, size: 15.5, color: iconColor),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.display(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: Colors.white.withValues(alpha: 0.78),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
