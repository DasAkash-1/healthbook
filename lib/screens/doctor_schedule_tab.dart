import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../services/clinic_store.dart';
import '../services/prescription_store.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_ui.dart';
import 'doctor_home_page.dart' show DoctorBellButton, doctorAlertCount, formatDoctorAmPm;
import 'prescriptions_screen.dart';

const int _kFirstHour = 8;
const int _kLastHour = 16;
const int _kTotalSlots = _kLastHour - _kFirstHour + 1;

// Redesigned Schedule & Fees Tab — 7-day pill strip, progress ring & 2-col tactile slot grid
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
  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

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
            style: ElevatedButton.styleFrom(backgroundColor: kIndigoDark),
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
                      Text(name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      Text(
                        '${formatDay(appt.start)} • ${formatSlot(appt.start)}',
                        style: const TextStyle(fontSize: 13, color: kTextSub),
                      ),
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
                style: ElevatedButton.styleFrom(backgroundColor: kIndigoDark),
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
                leading: const Icon(CupertinoIcons.tag, color: kIndigoDark, size: 21),
                title: Text('Change Default Fee (${formatBdt(_defaultFee)})',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                onTap: () {
                  Navigator.pop(ctx);
                  _editDefaultFee();
                },
              ),
              ListTile(
                leading: const Icon(CupertinoIcons.checkmark_circle, color: kIndigoAccent, size: 21),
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

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Schedule',
                        style: TextStyle(
                            fontSize: 24, fontWeight: FontWeight.w900, color: kTextDark, letterSpacing: -0.5)),
                    Text('Tap any slot to open or close',
                        style: TextStyle(fontSize: 13, color: kTextSub)),
                  ],
                ),
              ),
              DoctorBellButton(alertCount: alerts, onTap: widget.onOpenNotifications),
              const SizedBox(width: 8),
              IosCircleButton(icon: CupertinoIcons.ellipsis, onTap: _showBulkActionsSheet),
            ],
          ),
          const SizedBox(height: 18),

          Row(
            children: [
              Text('${_months[_day.month - 1]} ${_day.year}',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: kTextDark)),
              const Spacer(),
              Text(formatDay(_day),
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kIndigoAccent)),
            ],
          ),
          const SizedBox(height: 10),

          SizedBox(
            height: 84,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _days.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final d = _days[i];
                final sel = _day == d;
                final hasOpen = _dayHasOpenSlot(d);
                return GestureDetector(
                  onTap: () => setState(() => _day = d),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 56,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: kCard,
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: sel ? kIndigoDark : kBorder, width: sel ? 1.6 : 1),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(_weekdays[d.weekday - 1],
                            style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                                color: sel ? kTextDark : kTextSub)),
                        Container(
                          width: 34,
                          height: 34,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: sel ? kIndigoDark : Colors.transparent,
                            shape: BoxShape.circle,
                          ),
                          child: Text('${d.day}',
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: sel ? Colors.white : kTextDark)),
                        ),
                        Container(
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: hasOpen ? kIndigoAccent : Colors.transparent,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),

          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Day Availability',
                            style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: kTextDark)),
                        const SizedBox(height: 3),
                        Text('$openCount open • $bookedCount booked',
                            style: const TextStyle(fontSize: 13, color: kTextSub)),
                        const SizedBox(height: 12),
                        GestureDetector(
                          onTap: _editDefaultFee,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                              color: kIndigoSoft,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('Default Fee: ${formatBdt(_defaultFee)}',
                                    style: const TextStyle(
                                        color: kIndigoDark, fontSize: 12.5, fontWeight: FontWeight.w800)),
                                const SizedBox(width: 6),
                                const Icon(CupertinoIcons.square_pencil, size: 14, color: kIndigoAccent),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  SizedBox(
                    width: 68,
                    height: 68,
                    child: CustomPaint(
                      painter: _RingProgressPainter(progress: openCount / _kTotalSlots),
                      child: Center(
                        child: RichText(
                          text: TextSpan(
                            children: [
                              TextSpan(
                                text: '$openCount',
                                style: const TextStyle(
                                    fontSize: 19, fontWeight: FontWeight.w900, color: kTextDark),
                              ),
                              const TextSpan(
                                text: '/$_kTotalSlots',
                                style: TextStyle(
                                    fontSize: 12, fontWeight: FontWeight.w600, color: kTextMuted),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _openFullDay,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kIndigoDark,
                    minimumSize: const Size(0, 44),
                    textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  icon: const Icon(CupertinoIcons.plus_circle, size: 16),
                  label: const Text('Open Full Day'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _closeFreeSlots,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  icon: const Icon(CupertinoIcons.minus_circle, size: 16),
                  label: const Text('Close Free'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          _sectionHeader('Morning', '08:00 AM – 11:20 AM', CupertinoIcons.sun_max),
          const SizedBox(height: 10),
          _slotGrid([for (var h = _kFirstHour; h <= 11; h++) h], now),
          const SizedBox(height: 20),

          _sectionHeader('Afternoon', '12:00 PM – 04:20 PM', CupertinoIcons.sunset),
          const SizedBox(height: 10),
          _slotGrid([for (var h = 12; h <= _kLastHour; h++) h], now),
        ],
      ),
    );
  }

  Widget _sectionHeader(String title, String range, IconData icon) => Row(
        children: [
          Icon(icon, size: 17, color: kIndigoDark),
          const SizedBox(width: 7),
          Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: kTextDark)),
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
          decoration: BoxDecoration(color: kIndigoDark, borderRadius: BorderRadius.circular(20)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text(formatDoctorAmPm(hour),
                      style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w800)),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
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
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ),
                  if (fee != null)
                    Text(formatBdt(fee),
                        style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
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
          color: kCard.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: kBorder.withValues(alpha: 0.7)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(formatDoctorAmPm(hour),
                style: const TextStyle(color: kTextMuted, fontSize: 14.5, fontWeight: FontWeight.w700)),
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
            border: Border.all(color: kIndigoAccent, width: 1.6),
            boxShadow: [
              BoxShadow(
                color: kIndigoAccent.withValues(alpha: 0.08),
                blurRadius: 10,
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
                      style: const TextStyle(color: kTextDark, fontSize: 14.5, fontWeight: FontWeight.w800)),
                  const Spacer(),
                  Container(
                    width: 9,
                    height: 9,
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
                      decoration: BoxDecoration(color: kIndigoSoft, borderRadius: BorderRadius.circular(10)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(formatBdt(displayFee),
                              style: const TextStyle(color: kIndigoDark, fontSize: 12, fontWeight: FontWeight.w800)),
                          const SizedBox(width: 4),
                          const Icon(CupertinoIcons.square_pencil, size: 11.5, color: kIndigoAccent),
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
          color: kCard,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: kBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(formatDoctorAmPm(hour),
                style: const TextStyle(color: kTextSub, fontSize: 14.5, fontWeight: FontWeight.w700)),
            const Row(
              children: [
                Icon(CupertinoIcons.plus_circle, size: 14, color: kIndigoAccent),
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

class _RingProgressPainter extends CustomPainter {
  final double progress;
  _RingProgressPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width / 2) - 5;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = kIndigoSoft
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.5,
    );
    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress.clamp(0.0, 1.0),
        false,
        Paint()
          ..color = kIndigoAccent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6.5
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingProgressPainter old) => old.progress != progress;
}
