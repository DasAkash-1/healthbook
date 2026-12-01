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

// Black-Blue-White doctor profile & appointment booking screen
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

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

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
            Text(doc.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(doc.specialty, style: const TextStyle(color: kPrimaryBlue, fontWeight: FontWeight.w600)),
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

  // checkout screen e niye jabe -> payment hole appointment confirm hobe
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
    final fee = _selectedSlot != null
        ? clinicStore.feeForSlot(doc.id, _selectedSlot!)
        : (slots.isNotEmpty ? clinicStore.feeForSlot(doc.id, slots.first) : 800.0);
    final expLabel = doc.yearsOfExperience > 0 ? '${doc.yearsOfExperience} Year+' : 'Verified';
    final patientCount = doc.yearsOfExperience > 0 ? '${doc.yearsOfExperience * 420}+' : '500+';

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppTheme.softBlueBackdrop),
        child: SafeArea(
          child: Column(
            children: [
              // top iOS header row (<  Appointments  Info)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
                child: Row(
                  children: [
                    IosCircleButton(
                      icon: CupertinoIcons.chevron_back,
                      onTap: () => Navigator.pop(context),
                    ),
                    const Expanded(
                      child: Text(
                        'Appointments',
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
                      onTap: _showChamberSheet,
                    ),
                  ],
                ),
              ),

              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
                  children: [
                    // HERO DOCTOR PROFILE CARD (matching reference screenshot!)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: kCard,
                        borderRadius: BorderRadius.circular(26),
                        border: Border.all(color: kBorder),
                        boxShadow: [
                          BoxShadow(
                            color: kInkBlack.withValues(alpha: 0.04),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // boro square-rounded doctor portrait
                              DoctorPortrait(
                                name: doc.name,
                                photoPath: doc.profilePhotoPath,
                                width: 114,
                                height: 130,
                                radius: 20,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      doc.name,
                                      style: const TextStyle(
                                        fontSize: 18.5,
                                        fontWeight: FontWeight.w800,
                                        color: kTextDark,
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      doc.specialty,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        color: kTextSub,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.baseline,
                                      textBaseline: TextBaseline.alphabetic,
                                      children: [
                                        Text(
                                          formatBdt(fee ?? 800),
                                          style: const TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w900,
                                            color: kPrimaryBlue,
                                          ),
                                        ),
                                        const SizedBox(width: 5),
                                        const Text(
                                          'Per Session',
                                          style: TextStyle(fontSize: 12.5, color: kTextSub),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: OutlinedButton(
                                            onPressed: _showChamberSheet,
                                            style: OutlinedButton.styleFrom(
                                              minimumSize: const Size(0, 38),
                                              padding: const EdgeInsets.symmetric(horizontal: 8),
                                              textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                                            ),
                                            child: const Text('Chamber'),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: ElevatedButton(
                                            onPressed: doc.assistantPhone.isNotEmpty
                                                ? () => _callAssistant(doc.assistantPhone)
                                                : _showChamberSheet,
                                            style: ElevatedButton.styleFrom(
                                              minimumSize: const Size(0, 38),
                                              padding: const EdgeInsets.symmetric(horizontal: 8),
                                              textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                                            ),
                                            child: const Text('Call Desk'),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),

                          // 3 crisp stat tiles (Patients | Experience | Rating)
                          Row(
                            children: [
                              _statTile('Patients', patientCount),
                              const SizedBox(width: 8),
                              _statTile('Experience', expLabel),
                              const SizedBox(width: 8),
                              _statTile(
                                verified ? 'Verified' : 'Status',
                                verified ? '4.9 ★' : 'Pending',
                                highlightStar: verified,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    if (!verified)
                      const EmptyStateBox(
                        icon: CupertinoIcons.hourglass,
                        title: 'Verification Pending',
                        subtitle: 'This doctor cannot take bookings until license verification is complete.',
                      )
                    else ...[
                      // Visit type section (pill selector matching "Reception type")
                      const Text(
                        'Visit type',
                        style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: kTextDark),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 44,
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
                                padding: const EdgeInsets.symmetric(horizontal: 20),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: sel ? kPrimaryBlue : kCard,
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(color: sel ? kPrimaryBlue : kBorder),
                                ),
                                child: Text(
                                  t,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: sel ? Colors.white : kTextDark,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Month Year + Tall Pill 7-Day Calendar Strip (exact match to Wed [17] pill!)
                      Text(
                        '${_months[_selectedDay.month - 1]} ${_selectedDay.year}',
                        style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: kTextDark),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 82,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _days.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 10),
                          itemBuilder: (_, i) {
                            final d = _days[i];
                            final sel = _selectedDay == d;
                            return GestureDetector(
                              onTap: () => setState(() {
                                _selectedDay = d;
                                _syncSlot();
                              }),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                width: 56,
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                decoration: BoxDecoration(
                                  color: kCard,
                                  borderRadius: BorderRadius.circular(28),
                                  border: Border.all(
                                    color: sel ? kPrimaryBlue : kBorder,
                                    width: sel ? 1.6 : 1,
                                  ),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      _weekdays[d.weekday - 1],
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                                        color: sel ? kTextDark : kTextSub,
                                      ),
                                    ),
                                    Container(
                                      width: 34,
                                      height: 34,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: sel ? kPrimaryBlue : Colors.transparent,
                                        shape: BoxShape.circle,
                                      ),
                                      child: Text(
                                        '${d.day}',
                                        style: TextStyle(
                                          fontSize: 14.5,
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

                      // Choose your Time (2-column crisp pills with flat iOS calendar/clock icon)
                      const Text(
                        'Choose your Time',
                        style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: kTextDark),
                      ),
                      const SizedBox(height: 10),
                      if (slots.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: kCard,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: kBorder),
                          ),
                          child: const Text(
                            'No open slots on this date. Pick another day above.',
                            style: TextStyle(color: kTextSub),
                          ),
                        )
                      else
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: slots.length,
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                            mainAxisExtent: 48,
                          ),
                          itemBuilder: (_, i) {
                            final s = slots[i];
                            final sel = _selectedSlot == s;
                            return GestureDetector(
                              onTap: () => setState(() => _selectedSlot = s),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                                decoration: BoxDecoration(
                                  color: sel ? kPrimaryBlue : kCard,
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(color: sel ? kPrimaryBlue : kBorder),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      CupertinoIcons.clock,
                                      size: 16,
                                      color: sel ? Colors.white : kInkBlack,
                                    ),
                                    const SizedBox(width: 7),
                                    Text(
                                      formatSlot(s),
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: sel ? Colors.white : kTextDark,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      const SizedBox(height: 16),

                      TextField(
                        controller: _noteCtrl,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Note for the doctor (optional)',
                          hintText: 'Brief symptoms or previous reports',
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // full-width blue CTA button at bottom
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
      ),
    );
  }

  Widget _statTile(String label, String val, {bool highlightStar = false}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(
          color: kCanvas,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Text(label, style: const TextStyle(fontSize: 11.5, color: kTextSub, fontWeight: FontWeight.w500)),
            const SizedBox(height: 4),
            Text(
              val,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: highlightStar ? kInkBlack : kTextDark,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
