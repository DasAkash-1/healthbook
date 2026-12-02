////
// [dose_schedule.dart] pure dose timing logic — 30 min early window, 60 min grace period, 5 min undo window ar missed dose count calculate kore
//
import 'dart:convert';

import '../models/prescription_models.dart';

// How early before its time a dose can be marked as taken.
const Duration kDoseEarlyWindow = Duration(minutes: 30);

// How long after its time a dose can still be marked as taken. After this it counts as missed.
const Duration kDoseGracePeriod = Duration(minutes: 60);

// How long after marking a dose the person can still undo it, to fix a misclick.
const Duration kDoseUndoWindow = Duration(minutes: 5);

enum DoseSlotStatus { upcoming, open, taken, skipped, missed }

// One scheduled dose of a medicine: when it is due and what happened to it.
class DoseSlot {
  final DateTime time;
  final DoseSlotStatus status;

  // When the dose was marked as taken or skipped (null if it was not).
  final DateTime? loggedAt;

  const DoseSlot({required this.time, required this.status, this.loggedAt});
}

DoseSlot _slotFor(DateTime time, DateTime now, List<DoseLog> logs) {
  for (final log in logs) {
    if (log.scheduledFor == time) {
      return DoseSlot(
        time: time,
        status: log.taken ? DoseSlotStatus.taken : DoseSlotStatus.skipped,
        loggedAt: log.at,
      );
    }
  }
  if (now.isBefore(time.subtract(kDoseEarlyWindow))) {
    return DoseSlot(time: time, status: DoseSlotStatus.upcoming);
  }
  if (!now.isAfter(time.add(kDoseGracePeriod))) {
    return DoseSlot(time: time, status: DoseSlotStatus.open);
  }
  return DoseSlot(time: time, status: DoseSlotStatus.missed);
}

// Today's dose slots for one medicine, in time order.
// [timesOfDay] are minutes after midnight, and [logs] must only hold logs of this medicine.
// Slots before [prescribedAt] are left out, so a medicine prescribed at 3 pm does not
// show a missed 9 am dose.
// ajker protita scheduled dose er status (upcoming/open/taken/skipped/missed) calculate kore
List<DoseSlot> todaysDoseSlots({
  required DateTime now,
  required List<int> timesOfDay,
  required List<DoseLog> logs,
  required DateTime prescribedAt,
}) {
  final slots = <DoseSlot>[];
  for (final minutes in timesOfDay) {
    final time = DateTime(now.year, now.month, now.day, minutes ~/ 60, minutes % 60);
    if (time.isBefore(prescribedAt)) continue;
    slots.add(_slotFor(time, now, logs));
  }
  slots.sort((a, b) => a.time.compareTo(b.time));
  return slots;
}

// The dose that can be marked right now, if any.
DoseSlot? openDoseSlot(List<DoseSlot> slots) {
  for (final slot in slots) {
    if (slot.status == DoseSlotStatus.open) return slot;
  }
  return null;
}

// How many of today's doses were not marked in time.
int missedDoseCount(List<DoseSlot> slots) {
  return slots.where((s) => s.status == DoseSlotStatus.missed).length;
}

// The dose most recently marked as taken today, if any.
DoseSlot? lastTakenSlot(List<DoseSlot> slots) {
  DoseSlot? last;
  for (final slot in slots) {
    if (slot.status != DoseSlotStatus.taken) continue;
    final at = slot.loggedAt ?? slot.time;
    if (last == null || at.isAfter(last.loggedAt ?? last.time)) last = slot;
  }
  return last;
}

// When the next dose is due: the first upcoming slot today, or the first one tomorrow.
DateTime nextDoseTime({
  required DateTime now,
  required List<int> timesOfDay,
  required List<DoseSlot> slots,
}) {
  for (final slot in slots) {
    if (slot.status == DoseSlotStatus.upcoming) return slot.time;
  }
  final first = (List<int>.from(timesOfDay)..sort()).first;
  return DateTime(now.year, now.month, now.day + 1, first ~/ 60, first % 60);
}

// "2 h 15 min", "45 min", "3 h". Rounds up, so it never says "0 min" before the time.
String formatTimeUntil(Duration d) {
  final totalMinutes = (d.inSeconds / 60).ceil();
  if (totalMinutes <= 0) return 'now';
  final h = totalMinutes ~/ 60;
  final min = totalMinutes % 60;
  if (h == 0) return '$min min';
  if (min == 0) return '$h h';
  return '$h h $min min';
}

// What a dose notification is about. It travels inside the notification's payload, so
// tapping "Taken" on the notification knows which doses to record.
class DosePayload {
  final String patientId;
  final DateTime slot;
  final List<String> medicationIds;

  const DosePayload({
    required this.patientId,
    required this.slot,
    required this.medicationIds,
  });

  String encode() => jsonEncode({
        'patient': patientId,
        'slot': slot.millisecondsSinceEpoch,
        'medicines': medicationIds,
      });

  // Returns null when [raw] is missing or is not a dose payload.
  static DosePayload? parse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final data = jsonDecode(raw);
      if (data is! Map<String, dynamic>) return null;
      final patient = data['patient'];
      final slot = data['slot'];
      final medicines = data['medicines'];
      if (patient is! String || slot is! int || medicines is! List) return null;
      return DosePayload(
        patientId: patient,
        slot: DateTime.fromMillisecondsSinceEpoch(slot),
        medicationIds: [for (final m in medicines) m.toString()],
      );
    } catch (_) {
      return null;
    }
  }
}
