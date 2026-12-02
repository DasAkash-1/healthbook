////
// [reminder_planner.dart] active medication gula theke next koyekdin er exact notification schedule ar missed-dose alert plan banay
//
import '../models/app_models.dart';
import '../models/prescription_models.dart';
import 'dose_schedule.dart';

// How many days ahead we plan local notifications so we don't schedule infinite timers.
const int kReminderDaysAhead = 7;

// Reminder times are stored as minutes after midnight, so 09:30 is 570.
const int kMinutesPerDay = 24 * 60;

// Default daily reminder times keyed by how many times per day a medicine is taken.
const Map<int, List<int>> kDefaultDoseTimesByFrequency = {
  1: [9 * 60],
  2: [9 * 60, 21 * 60],
  3: [9 * 60, 14 * 60, 21 * 60],
  4: [9 * 60, 13 * 60, 17 * 60, 21 * 60],
};

// Turns minutes after midnight into text like "09:05".
String formatMinutesOfDay(int minutes) {
  final h = (minutes ~/ 60).toString().padLeft(2, '0');
  final m = (minutes % 60).toString().padLeft(2, '0');
  return '$h:$m';
}

// Represents a single scheduled reminder notification at [time].
class PlannedReminder {
  final DateTime time;
  final String title;
  final String body;

  // Only for medicine notifications: which medicines are due, and the dose time they
  // are due at. Appointment reminders leave these empty.
  final List<String> medicationIds;
  final DateTime? doseTime;

  const PlannedReminder({
    required this.time,
    required this.title,
    required this.body,
    this.medicationIds = const [],
    this.doseTime,
  });
}

String _medicineLabel(Medication med) {
  return med.dose.trim().isEmpty
      ? med.name.trim()
      : '${med.name.trim()} ${med.dose.trim()}';
}

// Returns sorted daily dose times (minutes after midnight) for [timesPerDay],
// using custom overrides if valid.
List<int> _timesForFrequency(
  int timesPerDay, {
  Map<int, List<int>>? customTimesByFrequency,
}) {
  final custom = customTimesByFrequency?[timesPerDay];
  if (custom != null && custom.length == timesPerDay) {
    final valid =
        custom.where((t) => t >= 0 && t < kMinutesPerDay).toSet().toList()..sort();
    if (valid.length == timesPerDay) {
      return valid;
    }
  }
  return kDefaultDoseTimesByFrequency[timesPerDay] ?? const [9 * 60];
}

// Computes upcoming medicine and approved-appointment reminders starting from [now].
// Medicines due at the exact same timestamp are combined into one notification.
// ekoi time e thaka medicine gula group kore next koyekdin er exact notification schedule banay
List<PlannedReminder> planReminders({
  required DateTime now,
  required List<Medication> medications,
  required List<Appointment> appointments,
  required String Function(String doctorId) doctorName,
  Map<int, List<int>>? customTimesByFrequency,
  Map<String, Set<DateTime>> loggedSlots = const {},
}) {
  final endWindow = now.add(const Duration(days: kReminderDaysAhead));

  // Group medicine labels ("Metformin 500 mg") by exact scheduled DateTime.
  final Map<DateTime, List<String>> groupedMeds = {};
  final Map<DateTime, List<String>> groupedIds = {};

  for (final med in medications) {
    if (med.remainingDoses <= 0) continue;

    final times = _timesForFrequency(
      med.timesPerDay,
      customTimesByFrequency: customTimesByFrequency,
    );

    // Doses already taken or skipped need no reminder.
    final doneSlots = loggedSlots[med.id] ?? const <DateTime>{};

    int dosesPlanned = 0;
    // Loop strictly within [0, kReminderDaysAhead - 1] so slots stay inside endWindow.
    for (int dayOffset = 0; dayOffset < kReminderDaysAhead; dayOffset++) {
      if (dosesPlanned >= med.remainingDoses) break;

      final day = DateTime(now.year, now.month, now.day + dayOffset);
      for (final minutes in times) {
        if (dosesPlanned >= med.remainingDoses) break;

        final slot = DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);
        if (doneSlots.contains(slot)) continue;
        // Skip times already passed or outside the planning window.
        if (!slot.isAfter(now)) continue;
        if (!slot.isBefore(endWindow)) continue;

        groupedMeds.putIfAbsent(slot, () => <String>[]).add(_medicineLabel(med));
        groupedIds.putIfAbsent(slot, () => <String>[]).add(med.id);
        dosesPlanned++;
      }
    }
  }

  final List<PlannedReminder> reminders = [];

  for (final entry in groupedMeds.entries) {
    reminders.add(
      PlannedReminder(
        time: entry.key,
        title: 'Time for your medicine',
        body: entry.value.join(', '),
        medicationIds: groupedIds[entry.key] ?? const <String>[],
        doseTime: entry.key,
      ),
    );
  }

  // Plan reminders for upcoming approved appointments (1 day before & 1 hour before).
  for (final appt in appointments) {
    if (appt.status != AppointmentStatus.approved) continue;
    if (!appt.end.isAfter(now)) continue;

    final docName = doctorName(appt.doctorId);
    final noteSuffix = appt.approvalNote.trim().isEmpty
        ? ''
        : ' - ${appt.approvalNote.trim()}';

    final dayBefore = appt.start.subtract(const Duration(days: 1));
    if (dayBefore.isAfter(now) && dayBefore.isBefore(endWindow)) {
      reminders.add(
        PlannedReminder(
          time: dayBefore,
          title: 'Appointment tomorrow',
          body: 'With $docName$noteSuffix',
        ),
      );
    }

    final hourBefore = appt.start.subtract(const Duration(hours: 1));
    if (hourBefore.isAfter(now) && hourBefore.isBefore(endWindow)) {
      reminders.add(
        PlannedReminder(
          time: hourBefore,
          title: 'Appointment in 1 hour',
          body: 'With $docName$noteSuffix',
        ),
      );
    }
  }

  // Keep all reminders in chronological order.
  reminders.sort((a, b) => a.time.compareTo(b.time));
  return reminders;
}

// Plans a second notification for every dose that is not recorded yet, sent once the
// dose has been due for [kDoseGracePeriod] (the point where it counts as missed).
// If the person marks the dose as taken first, the next planning run leaves it out.
// [prescribedAt] keeps doses that were due before a medicine was prescribed out.
List<PlannedReminder> planMissedDoseChecks({
  required DateTime now,
  required List<Medication> medications,
  Map<int, List<int>>? customTimesByFrequency,
  Map<String, Set<DateTime>> loggedSlots = const {},
  Map<String, DateTime> prescribedAt = const {},
}) {
  final endWindow = now.add(const Duration(days: kReminderDaysAhead));
  final Map<DateTime, List<String>> labelsBySlot = {};
  final Map<DateTime, List<String>> idsBySlot = {};

  for (final med in medications) {
    if (med.remainingDoses <= 0) continue;

    final times = _timesForFrequency(
      med.timesPerDay,
      customTimesByFrequency: customTimesByFrequency,
    );
    final doneSlots = loggedSlots[med.id] ?? const <DateTime>{};
    final prescribed = prescribedAt[med.id];

    int dosesPlanned = 0;
    for (int dayOffset = 0; dayOffset < kReminderDaysAhead; dayOffset++) {
      if (dosesPlanned >= med.remainingDoses) break;

      final day = DateTime(now.year, now.month, now.day + dayOffset);
      for (final minutes in times) {
        if (dosesPlanned >= med.remainingDoses) break;

        final slot = DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);
        if (doneSlots.contains(slot)) continue;
        if (prescribed != null && slot.isBefore(prescribed)) continue;
        // Only doses whose grace period has not ended yet can still be checked.
        if (!slot.add(kDoseGracePeriod).isAfter(now)) continue;
        if (!slot.isBefore(endWindow)) continue;

        labelsBySlot.putIfAbsent(slot, () => <String>[]).add(_medicineLabel(med));
        idsBySlot.putIfAbsent(slot, () => <String>[]).add(med.id);
        dosesPlanned++;
      }
    }
  }

  final checks = <PlannedReminder>[
    for (final entry in labelsBySlot.entries)
      PlannedReminder(
        time: entry.key.add(kDoseGracePeriod),
        title: 'You may have missed a dose',
        body: '${entry.value.join(', ')} was due at '
            '${formatMinutesOfDay(entry.key.hour * 60 + entry.key.minute)}. '
            'Tap Taken if you took it.',
        medicationIds: idsBySlot[entry.key] ?? const <String>[],
        doseTime: entry.key,
      ),
  ];
  checks.sort((a, b) => a.time.compareTo(b.time));
  return checks;
}
