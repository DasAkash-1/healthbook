import 'package:flutter_test/flutter_test.dart';
import 'package:healthbook_test/models/prescription_models.dart';
import 'package:healthbook_test/services/reminder_schedule_store.dart';
import 'package:healthbook_test/utils/reminder_planner.dart';

void main() {
  group('ReminderScheduleStore', () {
    late ReminderScheduleStore store;

    setUp(() {
      store = ReminderScheduleStore();
    });

    test('returns default times before customization', () {
      expect(store.timesFor(1), [9 * 60]);
      expect(store.timesFor(2), [9 * 60, 21 * 60]);
      expect(store.timesFor(3), [9 * 60, 14 * 60, 21 * 60]);
      expect(store.timesFor(4), [9 * 60, 13 * 60, 17 * 60, 21 * 60]);
      expect(store.isCustomized(2), isFalse);
    });

    test('saves sorted unique custom times and supports reset', () {
      store.setTimesFor(2, [20 * 60, 8 * 60 + 30]);
      expect(store.isCustomized(2), isTrue);
      expect(store.timesFor(2), [8 * 60 + 30, 20 * 60]);

      store.resetToDefault(timesPerDay: 2);
      expect(store.isCustomized(2), isFalse);
      expect(store.timesFor(2), [9 * 60, 21 * 60]);
    });

    test('allows two doses in the same hour at different minutes', () {
      store.setTimesFor(2, [8 * 60, 8 * 60 + 5]);
      expect(store.timesFor(2), [480, 485]);
    });

    test('rejects duplicate times, wrong count, or out-of-range times', () {
      expect(() => store.setTimesFor(2, [480, 480]), throwsA(isA<ReminderScheduleException>()));
      expect(() => store.setTimesFor(2, [480]), throwsA(isA<ReminderScheduleException>()));
      expect(() => store.setTimesFor(1, [kMinutesPerDay]), throwsA(isA<ReminderScheduleException>()));
      expect(() => store.setTimesFor(1, [-1]), throwsA(isA<ReminderScheduleException>()));
    });
  });

  test('formatMinutesOfDay shows hours and minutes', () {
    expect(formatMinutesOfDay(0), '00:00');
    expect(formatMinutesOfDay(9 * 60 + 5), '09:05');
    expect(formatMinutesOfDay(23 * 60 + 59), '23:59');
  });

  group('planReminders with custom times', () {
    Medication medicine() => Medication(
          id: 'm1',
          name: 'Atorvastatin',
          dose: '20 mg',
          timesPerDay: 1,
          remainingDoses: 1,
        );

    test('uses custom times when supplied', () {
      final reminders = planReminders(
        now: DateTime(2026, 11, 19, 7, 0),
        medications: [medicine()],
        appointments: const [],
        doctorName: (_) => 'Dr. Test',
        customTimesByFrequency: {
          1: [22 * 60],
        },
      );

      expect(reminders, hasLength(1));
      expect(reminders.first.time, DateTime(2026, 11, 19, 22, 0));
    });

    test('a time a few minutes from now is planned for today, not tomorrow', () {
      final reminders = planReminders(
        now: DateTime(2026, 11, 19, 14, 0),
        medications: [medicine()],
        appointments: const [],
        doctorName: (_) => 'Dr. Test',
        customTimesByFrequency: {
          1: [14 * 60 + 5],
        },
      );

      expect(reminders, hasLength(1));
      expect(reminders.single.time, DateTime(2026, 11, 19, 14, 5));
    });
  });
}
