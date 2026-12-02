////
// [doctor_schedule_tab.dart] doctor er 7-day slot & fee manager — DatePillStrip + TimeSlotSlider diye slot open/close, custom fee set ar bulk full-day action
//
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../services/clinic_store.dart';
import '../services/clinical_sync_service.dart';
import '../services/prescription_store.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_ui.dart';
import 'doctor_home_page.dart' show DoctorBellButton, doctorAlertCount, formatDoctorAmPm;
import 'medical_history_screen.dart';
import 'prescriptions_screen.dart';

const int _kFirstHour = 8;
const int _kLastHour = 16;
const int _kTotalSlots = _kLastHour - _kFirstHour + 1;

// Doctor Schedule & Fees Tab — uses the exact same DatePillStrip + TimeSlotSlider as Patient Booking!
class DoctorScheduleTab extends StatefulWidget {
  final String doctorId;
  final VoidCallback onOpenNotifications;

  const DoctorScheduleTab({
    super.key,
    required this.doctorId,
    required this.onOpenNotifications,
  });

  @override
  State<DoctorScheduleTab> createState() => _DoctorScheduleTabState();
}

class _DoctorScheduleTabState extends State<DoctorScheduleTab> {
  late final List<DateTime> _days;
  late DateTime _day;
  int _selectedHourIdx = 1;
  double _defaultFee = 800;

  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  @override
  void initState() {
    super.initState();
    final t = DateTime.now();
    final start = DateTime(t.year, t.month, t.day);
    _days = List.generate(kBookingWindowDays, (i) => start.add(Duration(days: i)));
    _day = _days.first;
    _inferDefaultFee();
    _syncDefaultSelectedHour();
  }

  void _inferDefaultFee() {
    for (final d in _days) {
      for (var h = _kFirstHour; h <= _kLastHour; h++) {
        final fee = clinicStore.feeForSlot(widget.doctorId, DateTime(d.year, d.month, d.day, h));
        if (fee != null && fee > 0) {
          _defaultFee = fee;
          return;
        }
      }
    }
  }

  void _syncDefaultSelectedHour() {
    final now = DateTime.now();
    for (int i = 0; i < _kTotalSlots; i++) {
      final hr = DateTime(_day.year, _day.month, _day.day, _kFirstHour + i);
      if (hr.isAfter(now)) {
        _selectedHourIdx = i;
        return;
      }
    }
    _selectedHourIdx = 0;
  }

  bool _dayHasOpenSlot(DateTime d) {
    for (var h = _kFirstHour; h <= _kLastHour; h++) {
      if (clinicStore.isHourOpen(widget.doctorId, DateTime(d.year, d.month, d.day, h))) {
        return true;
      }
    }
    return false;
  }

  Appointment? _bookingForHour(DateTime hour) {
    for (final a in clinicStore.appointmentsForDoctor(widget.doctorId)) {
      if (a.isActive &&
          a.start.year == hour.year &&
          a.start.month == hour.month &&
          a.start.day == hour.day &&
          a.start.hour == hour.hour) {
        return a;
      }
    }
    return null;
  }

  Future<double?> _askFeeDialog(double current, String title, String sub) {
    final ctrl = TextEditingController(text: current.toStringAsFixed(0));
    return showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(sub, style: const TextStyle(fontSize: 13, color: kTextSub)),
            const SizedBox(height: 14),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Consultation Fee (BDT ৳)',
                prefixIcon: Icon(CupertinoIcons.tag, size: 18),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: obsidianButtonStyle(minHeight: 44),
            onPressed: () {
              final v = double.tryParse(ctrl.text.trim());
              if (v != null && v >= 0) Navigator.pop(ctx, v);
            },
            child: const Text('Save Fee'),
          ),
        ],
      ),
    );
  }

  Future<void> _editDefaultFee() async {
    final picked = await _askFeeDialog(
      _defaultFee,
      'Default Session Fee',
      'Applied automatically whenever you open new slots.',
    );
    if (picked == null || !mounted) return;
    setState(() => _defaultFee = picked);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Default slot fee set to ${formatBdt(picked)}.')),
    );
  }

  Future<void> _editSingleSlotFee(DateTime hour, double currentFee) async {
    final picked = await _askFeeDialog(
      currentFee,
      'Fee for ${formatDoctorAmPm(hour)}',
      'Customize the consultation fee for this specific hour.',
    );
    if (picked == null || !mounted) return;
    clinicStore.setSlotFee(widget.doctorId, hour, picked);
    setState(() {});
  }

  ////
  // single slot open/close logic
  //
  void _toggleSlot(DateTime hour, bool open) {
    try {
      clinicStore.setHourOpen(widget.doctorId, hour, open, fee: open ? _defaultFee : null);
      setState(() {});
    } on BookingException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  // selected din er sob future slot (8am-4pm) ek click e default fee diye open kore
  void _openFullDay() {
    final now = DateTime.now();
    int opened = 0;
    for (var h = _kFirstHour; h <= _kLastHour; h++) {
      final hour = DateTime(_day.year, _day.month, _day.day, h);
      if (!hour.isAfter(now) || clinicStore.isHourOpen(widget.doctorId, hour)) continue;
      try {
        clinicStore.setHourOpen(widget.doctorId, hour, true, fee: _defaultFee);
        opened++;
      } on BookingException {
        // skip
      }
    }
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(opened > 0
            ? 'Opened $opened slot(s) at ${formatBdt(_defaultFee)}.'
            : 'All upcoming slots for this day are already open.'),
      ),
    );
  }

  // selected din er sudhu unbooked open slot gula close kore (booked appointment touch kore na)
  void _closeFreeSlots() {
    final now = DateTime.now();
    int closed = 0;
    for (var h = _kFirstHour; h <= _kLastHour; h++) {
      final hour = DateTime(_day.year, _day.month, _day.day, h);
      if (!hour.isAfter(now) ||
          !clinicStore.isHourOpen(widget.doctorId, hour) ||
          clinicStore.isHourBooked(widget.doctorId, hour)) {
        continue;
      }
      try {
        clinicStore.setHourOpen(widget.doctorId, hour, false);
        closed++;
      } on BookingException {
        // skip
      }
    }
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(closed > 0
            ? 'Closed $closed unbooked slot(s).'
            : 'No free open slots left to close.'),
      ),
    );
  }

  void _showBookedSheet(Appointment appt) {
    final name = appt.patientName.isEmpty ? 'Patient' : appt.patientName;
    final hasAccess = prescriptionStore.hasAccess(appt.patientId, widget.doctorId);

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: kCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: kBorder, borderRadius: BorderRadius.circular(4)),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                ProfileAvatar(name: name, photoPath: clinicalSyncService.patientPhotoFor(appt.patientId, fallback: appt.patientPhotoPath), radius: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: AppTheme.display(fontSize: 18, fontWeight: FontWeight.w700)),
                      Text('${formatDay(appt.start)} • ${formatSlot(appt.start)}',
                          style: const TextStyle(fontSize: 13, color: kTextSub)),
                    ],
                  ),
                ),
                StatusPill(
                  label: appt.status == AppointmentStatus.approved ? 'Approved' : 'Pending',
                  bg: appt.status == AppointmentStatus.approved ? kBgSuccess : kOrangeSoft,
                  fg: appt.status == AppointmentStatus.approved ? kTextSuccess : kOrange,
                ),
              ],
            ),
            const Divider(height: 24, color: kBorder),
            if (appt.visitType.isNotEmpty)
              Text('Visit Type: ${appt.visitType}',
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
            if (appt.consultationFee > 0) ...[
              const SizedBox(height: 4),
              Text(
                'Fee: ${formatBdt(appt.consultationFee)} (${appt.isPaid ? 'Paid via ${appt.paymentMethod}' : 'Unpaid'})',
                style: const TextStyle(fontSize: 13.5, color: kTextSub),
              ),
            ],
            if (appt.note.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Patient Note: ${appt.note}', style: const TextStyle(fontSize: 13, color: kTextSub)),
            ],
            if (hasAccess) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: kPrimaryBlue),
                      onPressed: () {
                        Navigator.pop(ctx);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PrescriptionsScreen(patientId: appt.patientId, isDoctor: true),
                          ),
                        );
                      },
                      child: const Text('Prescriptions'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => MedicalHistoryScreen(patientId: appt.patientId),
                          ),
                        );
                      },
                      child: const Text('Patient Info'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showBulkActionsSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: kCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: kBorder, borderRadius: BorderRadius.circular(4)),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(CupertinoIcons.tag, color: kInkBlack, size: 21),
                title: Text('Change Default Fee (${formatBdt(_defaultFee)})',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                onTap: () {
                  Navigator.pop(ctx);
                  _editDefaultFee();
                },
              ),
              ListTile(
                leading: const Icon(CupertinoIcons.checkmark_circle, color: kPrimaryBlue, size: 21),
                title: const Text('Open All Upcoming Slots Today',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                onTap: () {
                  Navigator.pop(ctx);
                  _openFullDay();
                },
              ),
              ListTile(
                leading: const Icon(CupertinoIcons.xmark_circle, color: kTextDanger, size: 21),
                title: const Text('Close All Unbooked Slots Today',
                    style: TextStyle(fontWeight: FontWeight.w700, color: kTextDanger)),
                onTap: () {
                  Navigator.pop(ctx);
                  _closeFreeSlots();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final alerts = doctorAlertCount(widget.doctorId);

    int openCount = 0;
    int bookedCount = 0;
    final hours = <DateTime>[];
    final sliderItems = <TimeSlotItem>[];

    for (var h = _kFirstHour; h <= _kLastHour; h++) {
      final hr = DateTime(_day.year, _day.month, _day.day, h);
      hours.add(hr);
      final passed = !hr.isAfter(now);
      final booked = clinicStore.isHourBooked(widget.doctorId, hr);
      final open = clinicStore.isHourOpen(widget.doctorId, hr);
      final fee = clinicStore.feeForSlot(widget.doctorId, hr);

      if (open) openCount++;
      if (booked) bookedCount++;

      final (sub, dot, dimmed) = booked
          ? ('Booked • ${formatBdt(fee ?? _defaultFee)}', kPrimaryBlue, false)
          : (passed
              ? ('Passed', kTextMuted, true)
              : (open
                  ? ('Open • ${formatBdt(fee ?? _defaultFee)}', kTextSuccess, false)
                  : ('Closed • Tap below to open', kBorder, true)));

      sliderItems.add(TimeSlotItem(
        label: formatDoctorAmPm(hr),
        sublabel: sub,
        statusDotColor: dot,
        dimmed: dimmed,
      ));
    }

    final safeIdx = _selectedHourIdx.clamp(0, hours.length - 1);
    final selectedHour = hours[safeIdx];

    return Container(
      color: kCard,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 112),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Schedule', style: AppTheme.pageTitle()),
                      Text(
                        '${_months[_day.month - 1]} ${_day.year} • ${formatDay(_day)}',
                        style: const TextStyle(fontSize: 13, color: kTextSub, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
                DoctorBellButton(alertCount: alerts, onTap: widget.onOpenNotifications),
                const SizedBox(width: 8),
                IosCircleButton(icon: CupertinoIcons.ellipsis, onTap: _showBulkActionsSheet),
              ],
            ),
            const SizedBox(height: 18),

            // Clean Compact Electric Blue Summary Card (Fee + Ring + Batch Controls)
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                boxShadow: [
                  BoxShadow(
                    color: kPrimaryBlue.withValues(alpha: 0.20),
                    blurRadius: 18,
                    offset: const Offset(0, 7),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(26),
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: AppTheme.electricBlueGradient,
                  ),
                child: Stack(
                  children: [
                    Positioned(
                      right: -32,
                      top: -32,
                      child: Container(
                        width: 140,
                        height: 140,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    GestureDetector(
                                      onTap: _editDefaultFee,
                                      child: GlassSurface.dark(
                                        borderRadius: 20,
                                        blur: 16,
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              '${formatBdt(_defaultFee)} / session',
                                              style: const TextStyle(
                                                  color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                                            ),
                                            const SizedBox(width: 5),
                                            const Icon(CupertinoIcons.square_pencil,
                                                size: 13, color: Colors.white),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      '$openCount Open Slots',
                                      style: AppTheme.display(
                                          fontSize: 24, fontWeight: FontWeight.w700, color: Colors.white),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '$bookedCount booked • ${formatDay(_day)}',
                                      style: TextStyle(
                                          fontSize: 12.5, color: Colors.white.withValues(alpha: 0.86)),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              SizedBox(
                                width: 66,
                                height: 66,
                                child: CustomPaint(
                                  painter: _WhiteRingPainter(progress: openCount / _kTotalSlots),
                                  child: Center(
                                    child: Text(
                                      '$openCount/$_kTotalSlots',
                                      style: AppTheme.display(
                                          fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: GlassPillButton(
                                  label: 'Open Full Day',
                                  icon: CupertinoIcons.plus_circle,
                                  tintColor: kPrimaryBlue,
                                  primary: true,
                                  height: 42,
                                  onTap: _openFullDay,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: GlassPillButton(
                                  label: 'Close Free',
                                  icon: CupertinoIcons.minus_circle,
                                  primary: false,
                                  height: 42,
                                  onTap: _closeFreeSlots,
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
            ),
            const SizedBox(height: 22),

            // EXACT SAME SHARED DATE PILL STRIP AS PATIENT BOOKING SCREEN
            DatePillStrip(
              days: _days,
              selectedDay: _day,
              title: 'Choose a Date',
              subtitle: 'Manage daily consultation availability',
              hasDot: _dayHasOpenSlot,
              onSelected: (d) => setState(() {
                _day = d;
                _syncDefaultSelectedHour();
              }),
            ),
            const SizedBox(height: 22),

            // EXACT SAME SHARED TIME SLOT SLIDER
            Row(
              children: [
                Text('Select Time Slot', style: AppTheme.sectionTitle()),
                const Spacer(),
                const Text('08:00 AM – 04:00 PM', style: TextStyle(fontSize: 12, color: kTextMuted)),
              ],
            ),
            const SizedBox(height: 10),
            TimeSlotSlider(
              items: sliderItems,
              selectedIndex: safeIdx,
              accentColor: kPrimaryBlue,
              onChanged: (i) => setState(() => _selectedHourIdx = i),
            ),
            const SizedBox(height: 14),

            // Focused Control Card for the Currently Selected Slot
            _selectedSlotCard(selectedHour, now),
          ],
        ),
      ),
    );
  }

  Widget _selectedSlotCard(DateTime hour, DateTime now) {
    final passed = !hour.isAfter(now);
    final booked = clinicStore.isHourBooked(widget.doctorId, hour);
    final open = clinicStore.isHourOpen(widget.doctorId, hour);
    final fee = clinicStore.feeForSlot(widget.doctorId, hour) ?? _defaultFee;
    final booking = booked ? _bookingForHour(hour) : null;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: booked ? kPrimaryBlue : (open ? kPrimaryBlue.withValues(alpha: 0.45) : kBorder),
          width: booked ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatSlot(hour),
                      style: AppTheme.display(fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      booked
                          ? 'Booked by ${booking?.patientName ?? 'Patient'}'
                          : (passed
                              ? 'This hour has already passed'
                              : (open
                                  ? 'Visible to patients • 20-min consultation'
                                  : 'Hidden from patients right now')),
                      style: const TextStyle(fontSize: 13, color: kTextSub),
                    ),
                  ],
                ),
              ),
              StatusPill(
                label: booked
                    ? 'Booked'
                    : (passed ? 'Passed' : (open ? 'Open' : 'Closed')),
                bg: booked
                    ? kPrimaryBlueSoft
                    : (passed ? kCanvas : (open ? kBgSuccess : kCanvas)),
                fg: booked
                    ? kPrimaryBlue
                    : (passed ? kTextMuted : (open ? kTextSuccess : kTextSub)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (booked && booking != null)
            ElevatedButton(
              onPressed: () => _showBookedSheet(booking),
              style: ElevatedButton.styleFrom(backgroundColor: kPrimaryBlue, minimumSize: const Size(0, 46)),
              child: const Text('View Patient & Visit Details'),
            )
          else if (!passed)
            Row(
              children: [
                if (open) ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _editSingleSlotFee(hour, fee),
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
                      icon: const Icon(CupertinoIcons.square_pencil, size: 15, color: kPrimaryBlue),
                      label: Text('Fee ${formatBdt(fee)}'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => _toggleSlot(hour, false),
                      style: obsidianButtonStyle(minHeight: 46),
                      child: const Text('Close Slot'),
                    ),
                  ),
                ] else
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => _toggleSlot(hour, true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: kPrimaryBlue,
                        minimumSize: const Size(0, 46),
                      ),
                      child: Text('Open Slot at ${formatBdt(_defaultFee)}'),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _WhiteRingPainter extends CustomPainter {
  final double progress;
  _WhiteRingPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width / 2) - 5;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );
    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress.clamp(0.0, 1.0),
        false,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WhiteRingPainter old) => old.progress != progress;
}
