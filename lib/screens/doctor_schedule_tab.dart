import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../services/clinic_store.dart';
import '../services/prescription_store.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_ui.dart';
import 'doctor_home_page.dart' show DoctorBellButton, doctorAlertCount, formatDoctorAmPm;
import 'prescriptions_screen.dart';

const int _kFirstHour = 8;
const int _kLastHour = 16;
const int _kTotalSlots = _kLastHour - _kFirstHour + 1;

// Electric Blue + Frosted Glass Schedule & Fees Tab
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
  double _defaultFee = 800;

  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];
  static const _weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  void initState() {
    super.initState();
    final t = DateTime.now();
    final start = DateTime(t.year, t.month, t.day);
    _days = List.generate(kBookingWindowDays, (i) => start.add(Duration(days: i)));
    _day = _days.first;
    _inferDefaultFee();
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
            style: ElevatedButton.styleFrom(backgroundColor: kInkBlack),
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

  void _toggleSlot(DateTime hour, bool open) {
    try {
      clinicStore.setHourOpen(widget.doctorId, hour, open, fee: open ? _defaultFee : null);
      setState(() {});
    } on BookingException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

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
                ProfileAvatar(name: name, radius: 24),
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
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: kInkBlack),
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PrescriptionsScreen(patientId: appt.patientId, isDoctor: true),
                    ),
                  );
                },
                child: const Text('Open Patient Prescriptions'),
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
    for (var h = _kFirstHour; h <= _kLastHour; h++) {
      final hr = DateTime(_day.year, _day.month, _day.day, h);
      if (clinicStore.isHourOpen(widget.doctorId, hr)) openCount++;
      if (clinicStore.isHourBooked(widget.doctorId, hr)) bookedCount++;
    }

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
                      Text('Schedule',
                          style: AppTheme.display(fontSize: 28, fontWeight: FontWeight.w700)),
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

            // SIGNATURE HERO CARD: Electric Blue Gradient + Floating Frosted Glass 7-Day Dock
            ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: Container(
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
                child: Stack(
                  children: [
                    Positioned(
                      right: -36,
                      top: -36,
                      child: Container(
                        width: 150,
                        height: 150,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                      ),
                    ),
                    Positioned(
                      left: -24,
                      bottom: 24,
                      child: Container(
                        width: 110,
                        height: 110,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.10),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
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
                                      child: GlassSurface(
                                        borderRadius: 20,
                                        blur: 10,
                                        tint: Colors.white.withValues(alpha: 0.22),
                                        borderColor: Colors.white.withValues(alpha: 0.35),
                                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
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
                                      '$bookedCount booked • Tap slots below to toggle',
                                      style: TextStyle(
                                          fontSize: 12.5, color: Colors.white.withValues(alpha: 0.85)),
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

                          // FLOATING FROSTED DARK-GLASS 7-DAY SCHEDULE DOCK
                          GlassSurface(
                            borderRadius: 22,
                            blur: 14,
                            tint: kInkBlack.withValues(alpha: 0.34),
                            borderColor: Colors.white.withValues(alpha: 0.24),
                            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Select Day',
                                          style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.white.withValues(alpha: 0.8))),
                                      const SizedBox(height: 7),
                                      SizedBox(
                                        height: 46,
                                        child: ListView.separated(
                                          scrollDirection: Axis.horizontal,
                                          itemCount: _days.length,
                                          separatorBuilder: (_, _) => const SizedBox(width: 7),
                                          itemBuilder: (_, i) {
                                            final d = _days[i];
                                            final sel = _day == d;
                                            final hasOpen = _dayHasOpenSlot(d);
                                            return GestureDetector(
                                              onTap: () => setState(() => _day = d),
                                              child: Column(
                                                mainAxisAlignment: MainAxisAlignment.center,
                                                children: [
                                                  AnimatedContainer(
                                                    duration: const Duration(milliseconds: 160),
                                                    width: 34,
                                                    height: 34,
                                                    alignment: Alignment.center,
                                                    decoration: BoxDecoration(
                                                      shape: BoxShape.circle,
                                                      color: sel ? kPrimaryBlue : Colors.white,
                                                      border: sel
                                                          ? Border.all(color: Colors.white, width: 1.6)
                                                          : null,
                                                    ),
                                                    child: Text(
                                                      '${d.day}',
                                                      style: AppTheme.display(
                                                        fontSize: 13.5,
                                                        fontWeight: FontWeight.w700,
                                                        color: sel ? Colors.white : kInkBlack,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(height: 3),
                                                  Text(
                                                    hasOpen ? '•' : _weekdays[d.weekday - 1],
                                                    style: TextStyle(
                                                      fontSize: hasOpen ? 8 : 9,
                                                      height: 0.9,
                                                      fontWeight: FontWeight.w700,
                                                      color: hasOpen
                                                          ? Colors.white
                                                          : Colors.white.withValues(alpha: 0.65),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                GestureDetector(
                                  onTap: _showBulkActionsSheet,
                                  child: Container(
                                    width: 42,
                                    height: 42,
                                    decoration: const BoxDecoration(
                                      color: kInkBlack,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      CupertinoIcons.arrow_up_right,
                                      color: Colors.white,
                                      size: 18,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _openFullDay,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kInkBlack,
                      minimumSize: const Size(0, 46),
                      textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                    ),
                    icon: const Icon(CupertinoIcons.plus_circle, size: 17),
                    label: const Text('Open Full Day'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _closeFreeSlots,
                    style: OutlinedButton.styleFrom(
                      backgroundColor: kCanvas,
                      minimumSize: const Size(0, 46),
                      textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                    ),
                    icon: const Icon(CupertinoIcons.minus_circle, size: 17),
                    label: const Text('Close Free'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),

            _sectionHeader('Morning', '08:00 AM – 11:20 AM', CupertinoIcons.sun_max),
            const SizedBox(height: 10),
            _slotGrid([for (var h = _kFirstHour; h <= 11; h++) h], now),
            const SizedBox(height: 22),

            _sectionHeader('Afternoon', '12:00 PM – 04:20 PM', CupertinoIcons.sunset),
            const SizedBox(height: 10),
            _slotGrid([for (var h = 12; h <= _kLastHour; h++) h], now),
          ],
        ),
      ),
    );
  }

  Widget _sectionHeader(String title, String range, IconData icon) => Row(
        children: [
          Icon(icon, size: 17, color: kInkBlack),
          const SizedBox(width: 7),
          Text(title, style: AppTheme.display(fontSize: 17, fontWeight: FontWeight.w700)),
          const Spacer(),
          Text(range, style: const TextStyle(fontSize: 12, color: kTextMuted)),
        ],
      );

  Widget _slotGrid(List<int> hours, DateTime now) => GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: hours.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          mainAxisExtent: 98,
        ),
        itemBuilder: (_, i) => _slotTile(DateTime(_day.year, _day.month, _day.day, hours[i]), now),
      );

  Widget _slotTile(DateTime hour, DateTime now) {
    final passed = !hour.isAfter(now);
    final booked = clinicStore.isHourBooked(widget.doctorId, hour);
    final open = clinicStore.isHourOpen(widget.doctorId, hour);
    final fee = clinicStore.feeForSlot(widget.doctorId, hour);
    final booking = booked ? _bookingForHour(hour) : null;

    if (booked) {
      final pName = booking?.patientName.isNotEmpty == true
          ? booking!.patientName.split(' ').first
          : 'Patient';
      return GestureDetector(
        onTap: booking != null ? () => _showBookedSheet(booking) : null,
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            gradient: AppTheme.electricBlueGradient,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text(formatDoctorAmPm(hour),
                      style: AppTheme.display(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text('Booked',
                        style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(pName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.88), fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ),
                  if (fee != null)
                    Text(formatBdt(fee),
                        style: AppTheme.display(fontSize: 13.5, fontWeight: FontWeight.w700, color: Colors.white)),
                ],
              ),
            ],
          ),
        ),
      );
    }

    if (passed) {
      return Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: kCanvas.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: kBorder.withValues(alpha: 0.6)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(formatDoctorAmPm(hour),
                style: AppTheme.display(fontSize: 14.5, fontWeight: FontWeight.w600, color: kTextMuted)),
            const Text('Passed', style: TextStyle(color: kTextMuted, fontSize: 12)),
          ],
        ),
      );
    }

    if (open) {
      final displayFee = fee ?? _defaultFee;
      return GestureDetector(
        onTap: () => _toggleSlot(hour, false),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: kCard,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: kPrimaryBlue, width: 1.6),
            boxShadow: [
              BoxShadow(
                color: kPrimaryBlue.withValues(alpha: 0.08),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text(formatDoctorAmPm(hour),
                      style: AppTheme.display(fontSize: 15, fontWeight: FontWeight.w700)),
                  const Spacer(),
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(color: kTextSuccess, shape: BoxShape.circle),
                  ),
                ],
              ),
              Row(
                children: [
                  GestureDetector(
                    onTap: () => _editSingleSlotFee(hour, displayFee),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: kPrimaryBlueSoft, borderRadius: BorderRadius.circular(10)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(formatBdt(displayFee),
                              style: const TextStyle(color: kPrimaryBlue, fontSize: 12, fontWeight: FontWeight.w800)),
                          const SizedBox(width: 4),
                          const Icon(CupertinoIcons.square_pencil, size: 11.5, color: kPrimaryBlue),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  const Text('Open',
                      style: TextStyle(color: kTextSuccess, fontSize: 11.5, fontWeight: FontWeight.w700)),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: () => _toggleSlot(hour, true),
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: kCanvas,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: kBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(formatDoctorAmPm(hour),
                style: AppTheme.display(fontSize: 14.5, fontWeight: FontWeight.w700, color: kTextSub)),
            const Row(
              children: [
                Icon(CupertinoIcons.plus_circle, size: 14, color: kPrimaryBlue),
                SizedBox(width: 5),
                Text('Tap to open',
                    style: TextStyle(color: kTextMuted, fontSize: 12, fontWeight: FontWeight.w600)),
              ],
            ),
          ],
        ),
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
