import 'package:flutter_test/flutter_test.dart';
import 'package:healthbook_test/models/app_models.dart';
import 'package:healthbook_test/models/prescription_models.dart';
import 'package:healthbook_test/services/clinic_store.dart';
import 'package:healthbook_test/services/prescription_store.dart';
import 'package:healthbook_test/utils/dose_schedule.dart';
import 'package:healthbook_test/utils/reminder_planner.dart';

DateTime _tomorrowAt(int hour) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day + 1, hour);
}

void main() {
  group('dose slots', () {
    // Today is 1 Dec 2026. Doses are due at 09:00, 14:05 and 21:00.
    final times = [9 * 60, 14 * 60 + 5, 21 * 60];
    final prescribedAt = DateTime(2026, 11, 30);
    final slot0900 = DateTime(2026, 12, 1, 9, 0);
    final slot1405 = DateTime(2026, 12, 1, 14, 5);
    final slot2100 = DateTime(2026, 12, 1, 21, 0);

    List<DoseSlot> slotsAt(DateTime now, {List<DoseLog> logs = const []}) {
      return todaysDoseSlots(
        now: now,
        timesOfDay: times,
        logs: logs,
        prescribedAt: prescribedAt,
      );
    }

    DoseSlotStatus statusOf(List<DoseSlot> slots, DateTime time) {
      return slots.firstWhere((s) => s.time == time).status;
    }

    test('a dose is upcoming until 30 minutes before its time', () {
      final slots = slotsAt(DateTime(2026, 12, 1, 13, 34));
      expect(statusOf(slots, slot1405), DoseSlotStatus.upcoming);
    });

    test('a dose opens 30 minutes early', () {
      final slots = slotsAt(DateTime(2026, 12, 1, 13, 35));
      expect(statusOf(slots, slot1405), DoseSlotStatus.open);
      expect(openDoseSlot(slots)!.time, slot1405);
    });

    test('a dose stays open for 60 minutes, then counts as missed', () {
      expect(statusOf(slotsAt(DateTime(2026, 12, 1, 15, 5)), slot1405), DoseSlotStatus.open);
      expect(statusOf(slotsAt(DateTime(2026, 12, 1, 15, 6)), slot1405), DoseSlotStatus.missed);
    });

    test('missed doses are counted and nothing is open when none is due', () {
      final slots = slotsAt(DateTime(2026, 12, 1, 12, 0));
      expect(statusOf(slots, slot0900), DoseSlotStatus.missed);
      expect(missedDoseCount(slots), 1);
      expect(openDoseSlot(slots), isNull);
    });

    test('a taken dose shows as taken with the time it was marked', () {
      final markedAt = DateTime(2026, 12, 1, 14, 2);
      final slots = slotsAt(
        DateTime(2026, 12, 1, 14, 3),
        logs: [
          DoseLog(medicationId: 'm1', at: markedAt, taken: true, scheduledFor: slot1405),
        ],
      );

      expect(statusOf(slots, slot1405), DoseSlotStatus.taken);
      expect(openDoseSlot(slots), isNull);
      expect(lastTakenSlot(slots)!.loggedAt, markedAt);
    });

    test('a skipped dose shows as skipped, not missed', () {
      final slots = slotsAt(
        DateTime(2026, 12, 1, 16, 0),
        logs: [
          DoseLog(
            medicationId: 'm1',
            at: DateTime(2026, 12, 1, 14, 10),
            taken: false,
            scheduledFor: slot1405,
          ),
        ],
      );

      expect(statusOf(slots, slot1405), DoseSlotStatus.skipped);
      expect(missedDoseCount(slots), 1); // only the 09:00 dose
    });

    test('doses due before the medicine was prescribed are left out', () {
      final slots = todaysDoseSlots(
        now: DateTime(2026, 12, 1, 15, 0),
        timesOfDay: times,
        logs: const [],
        prescribedAt: DateTime(2026, 12, 1, 13, 0),
      );

      expect(slots.map((s) => s.time), [slot1405, slot2100]);
    });

    test('the next dose is tomorrow morning once today is over', () {
      final now = DateTime(2026, 12, 1, 23, 0);
      final slots = slotsAt(now);

      expect(
        nextDoseTime(now: now, timesOfDay: times, slots: slots),
        DateTime(2026, 12, 2, 9, 0),
      );
    });

    test('the next dose is the first upcoming slot today', () {
      final now = DateTime(2026, 12, 1, 10, 0);
      final slots = slotsAt(now);

      expect(nextDoseTime(now: now, timesOfDay: times, slots: slots), slot1405);
    });

    test('formatTimeUntil rounds up and reads naturally', () {
      expect(formatTimeUntil(const Duration(minutes: 135)), '2 h 15 min');
      expect(formatTimeUntil(const Duration(minutes: 45)), '45 min');
      expect(formatTimeUntil(const Duration(hours: 3)), '3 h');
      expect(formatTimeUntil(const Duration(seconds: 20)), '1 min');
      expect(formatTimeUntil(Duration.zero), 'now');
    });
  });

  group('recording each dose only once', () {
    const patient = 'patient@x.com';
    const doctor = 'dr.verified@x.com';

    late ClinicStore clinic;
    late PrescriptionStore store;
    late DateTime now;
    late Medication med;

    final slotA = DateTime(2026, 12, 1, 9, 0);
    final slotB = DateTime(2026, 12, 1, 21, 0);

    setUp(() {
      now = DateTime(2026, 12, 1, 9, 0);
      clinic = ClinicStore();
      store = PrescriptionStore(clinic, clock: () => now);

      clinic.addDoctor(const Doctor(
        id: doctor,
        name: 'Dr. Verified',
        specialty: 'General Practice',
        licenseNumber: 'LIC-1',
      ));
      clinic.verifyDoctor(doctor);

      clinic.setHourOpen(doctor, _tomorrowAt(9), true);
      final appt = clinic.requestAppointment(
        patientId: patient,
        doctorId: doctor,
        start: _tomorrowAt(9),
      );
      clinic.approveAppointment(appt.id, doctor);
      store.grantAccess(patient, doctor);

      med = store.addMedication(
        patientId: patient,
        doctorId: doctor,
        name: 'Metformin',
        dose: '500 mg',
        timesPerDay: 2,
        remainingDoses: 10,
      );
    });

    int remaining() {
      return store
          .prescribedMedicationsFor(patient)
          .firstWhere((e) => e.medication.id == med.id)
          .medication
          .remainingDoses;
    }

    test('the same dose cannot be taken twice', () {
      store.logDoseForSlot(patientId: patient, medicationId: med.id, slot: slotA, taken: true);

      expect(
        () => store.logDoseForSlot(patientId: patient, medicationId: med.id, slot: slotA, taken: true),
        throwsA(isA<PrescriptionException>()),
      );
      expect(remaining(), 9);
      expect(store.doseLogsFor(patient), hasLength(1));
    });

    test('a skipped dose cannot be recorded again either', () {
      store.logDoseForSlot(patientId: patient, medicationId: med.id, slot: slotA, taken: false);

      expect(
        () => store.logDoseForSlot(patientId: patient, medicationId: med.id, slot: slotA, taken: true),
        throwsA(isA<PrescriptionException>()),
      );
      expect(remaining(), 10);
    });

    test('different doses are recorded separately', () {
      store.logDoseForSlot(patientId: patient, medicationId: med.id, slot: slotA, taken: true);
      now = slotB; // the evening dose is now due
      store.logDoseForSlot(patientId: patient, medicationId: med.id, slot: slotB, taken: true);

      expect(remaining(), 8);
    });

    test('undo gives a taken dose back and frees the dose to be recorded again', () {
      store.logDoseForSlot(patientId: patient, medicationId: med.id, slot: slotA, taken: true);
      expect(remaining(), 9);

      store.undoDoseForSlot(patientId: patient, medicationId: med.id, slot: slotA);
      expect(remaining(), 10);
      expect(store.doseLogsFor(patient), isEmpty);

      store.logDoseForSlot(patientId: patient, medicationId: med.id, slot: slotA, taken: true);
      expect(remaining(), 9);
    });

    test('undoing a skipped dose leaves the doses left as they were', () {
      store.logDoseForSlot(patientId: patient, medicationId: med.id, slot: slotA, taken: false);
      store.undoDoseForSlot(patientId: patient, medicationId: med.id, slot: slotA);

      expect(remaining(), 10);
      expect(store.doseLogsFor(patient), isEmpty);
    });

    test('undo is refused once the undo window has passed', () {
      store.logDoseForSlot(patientId: patient, medicationId: med.id, slot: slotA, taken: true);
      now = now.add(kDoseUndoWindow + const Duration(minutes: 1));

      expect(
        () => store.undoDoseForSlot(patientId: patient, medicationId: med.id, slot: slotA),
        throwsA(isA<PrescriptionException>()),
      );
      expect(remaining(), 9);
    });

    test('undo is refused for a dose that was never recorded', () {
      expect(
        () => store.undoDoseForSlot(patientId: patient, medicationId: med.id, slot: slotA),
        throwsA(isA<PrescriptionException>()),
      );
    });

    test('a dose cannot be recorded long before it is due', () {
      // It is 09:00 and the evening dose is not due until 21:00.
      expect(
        () => store.logDoseForSlot(patientId: patient, medicationId: med.id, slot: slotB, taken: true),
        throwsA(isA<PrescriptionException>()),
      );
      expect(remaining(), 10);
    });

    test('a dose cannot be recorded once its grace period is over', () {
      now = slotA.add(kDoseGracePeriod + const Duration(minutes: 1));

      expect(
        () => store.logDoseForSlot(patientId: patient, medicationId: med.id, slot: slotA, taken: true),
        throwsA(isA<PrescriptionException>()),
      );
      expect(remaining(), 10);
    });

    test('a dose can be recorded from 30 minutes before to 60 minutes after its time', () {
      now = slotA.subtract(kDoseEarlyWindow);
      store.logDoseForSlot(patientId: patient, medicationId: med.id, slot: slotA, taken: true);
      expect(remaining(), 9);

      now = slotB.add(kDoseGracePeriod);
      store.logDoseForSlot(patientId: patient, medicationId: med.id, slot: slotB, taken: true);
      expect(remaining(), 8);
    });

    test('loggedSlotsFor lists taken and skipped doses by medicine', () {
      store.logDoseForSlot(patientId: patient, medicationId: med.id, slot: slotA, taken: true);
      now = slotB;
      store.logDoseForSlot(patientId: patient, medicationId: med.id, slot: slotB, taken: false);

      expect(store.loggedSlotsFor(patient), {
        med.id: {slotA, slotB},
      });
    });
  });

  group('reminders for doses already recorded', () {
    Medication medicine() => Medication(
          id: 'm1',
          name: 'Metformin',
          dose: '500 mg',
          timesPerDay: 2,
          remainingDoses: 3,
        );

    List<DateTime> plannedTimes({Map<String, Set<DateTime>> logged = const {}}) {
      return planReminders(
        now: DateTime(2026, 12, 1, 8, 0),
        medications: [medicine()],
        appointments: const [],
        doctorName: (_) => 'Dr. Test',
        loggedSlots: logged,
      ).map((r) => r.time).toList();
    }

    test('without any recorded doses the first reminder is at 09:00', () {
      expect(plannedTimes().first, DateTime(2026, 12, 1, 9, 0));
    });

    test('a dose that is already taken gets no reminder', () {
      final times = plannedTimes(logged: {
        'm1': {DateTime(2026, 12, 1, 9, 0)},
      });

      expect(times, isNot(contains(DateTime(2026, 12, 1, 9, 0))));
      expect(times.first, DateTime(2026, 12, 1, 21, 0));
      expect(times, hasLength(3));
    });
  });

  group('dose notifications', () {
    test('the notification payload survives a round trip', () {
      final slot = DateTime(2026, 12, 1, 14, 0);
      final payload = DosePayload(
        patientId: 'patient@x.com',
        slot: slot,
        medicationIds: const ['m1', 'm2'],
      );

      final parsed = DosePayload.parse(payload.encode())!;
      expect(parsed.patientId, 'patient@x.com');
      expect(parsed.slot, slot);
      expect(parsed.medicationIds, ['m1', 'm2']);
    });

    test('a payload that is missing or broken is ignored', () {
      expect(DosePayload.parse(null), isNull);
      expect(DosePayload.parse(''), isNull);
      expect(DosePayload.parse('not json'), isNull);
      expect(DosePayload.parse('{"patient": 5}'), isNull);
    });

    Medication medicine({int remainingDoses = 3}) => Medication(
          id: 'm1',
          name: 'Metformin',
          dose: '500 mg',
          timesPerDay: 1,
          remainingDoses: remainingDoses,
        );

    // One dose a day at 14:00.
    final customTimes = {
      1: [14 * 60],
    };

    List<PlannedReminder> checksAt(
      DateTime now, {
      Map<String, Set<DateTime>> logged = const {},
      Map<String, DateTime> prescribedAt = const {},
    }) {
      return planMissedDoseChecks(
        now: now,
        medications: [medicine()],
        customTimesByFrequency: customTimes,
        loggedSlots: logged,
        prescribedAt: prescribedAt,
      );
    }

    test('medicine reminders carry the medicines and the dose time', () {
      final reminders = planReminders(
        now: DateTime(2026, 12, 1, 13, 0),
        medications: [medicine()],
        appointments: const [],
        doctorName: (_) => 'Dr. Test',
        customTimesByFrequency: customTimes,
      );

      expect(reminders.first.medicationIds, ['m1']);
      expect(reminders.first.doseTime, DateTime(2026, 12, 1, 14, 0));
    });

    test('a missed-dose check comes 60 minutes after the dose was due', () {
      final checks = checksAt(DateTime(2026, 12, 1, 13, 0));

      expect(checks.first.time, DateTime(2026, 12, 1, 15, 0));
      expect(checks.first.title, 'You may have missed a dose');
      expect(checks.first.body, contains('Metformin 500 mg'));
      expect(checks.first.body, contains('14:00'));
      expect(checks.first.medicationIds, ['m1']);
      expect(checks.first.doseTime, DateTime(2026, 12, 1, 14, 0));
    });

    test('a dose that is due but not recorded still gets its check', () {
      // It is 14:20: the reminder has gone, the check is still to come at 15:00.
      final checks = checksAt(DateTime(2026, 12, 1, 14, 20));

      expect(checks.first.time, DateTime(2026, 12, 1, 15, 0));
    });

    test('after the grace period the check moves to the next dose', () {
      final checks = checksAt(DateTime(2026, 12, 1, 15, 30));

      expect(checks.first.time, DateTime(2026, 12, 2, 15, 0));
    });

    test('a dose that is already recorded gets no check', () {
      final checks = checksAt(
        DateTime(2026, 12, 1, 14, 20),
        logged: {
          'm1': {DateTime(2026, 12, 1, 14, 0)},
        },
      );

      expect(checks.first.time, DateTime(2026, 12, 2, 15, 0));
    });

    test('a dose that was due before the medicine was prescribed gets no check', () {
      final checks = checksAt(
        DateTime(2026, 12, 1, 14, 20),
        prescribedAt: {'m1': DateTime(2026, 12, 1, 14, 10)},
      );

      expect(checks.first.time, DateTime(2026, 12, 2, 15, 0));
    });
  });
}
