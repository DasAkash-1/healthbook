////
// [reminder_schedule_store.dart] patient er daily medicine reminder time schedule (1x, 2x, 3x, 4x/day) store kore
//
import '../utils/reminder_planner.dart';

class ReminderScheduleException implements Exception {
  final String message;
  ReminderScheduleException(this.message);

  @override
  String toString() => message;
}

// Stores custom daily reminder times per medication frequency (1 to 4 times/day).
// Syncs automatically to Firestore when [onChanged] is wired by ClinicalSyncService.
class ReminderScheduleStore {
  final Map<int, List<int>> _customTimes = {};

  void Function()? onChanged;

  void hydrate(Map<int, List<int>> customTimes) {
    _customTimes
      ..clear()
      ..addEntries(
        customTimes.entries
            .where((e) => e.key >= 1 && e.key <= 4 && e.value.length == e.key)
            .map((e) => MapEntry(e.key, List<int>.from(e.value)..sort())),
      );
  }

  void clearAll() => _customTimes.clear();

  List<int> timesFor(int timesPerDay) {
    _validateFrequency(timesPerDay);
    final custom = _customTimes[timesPerDay];
    if (custom != null && custom.length == timesPerDay) {
      return List.unmodifiable(custom);
    }
    return List.unmodifiable(kDefaultDoseTimesByFrequency[timesPerDay]!);
  }

  bool isCustomized(int timesPerDay) {
    _validateFrequency(timesPerDay);
    return _customTimes.containsKey(timesPerDay);
  }

  Map<int, List<int>> get customTimesMap {
    return {
      for (final entry in _customTimes.entries)
        entry.key: List<int>.from(entry.value),
    };
  }

  // patient er custom daily reminder time gula validate kore ascending order e save kore
  void setTimesFor(int timesPerDay, List<int> times) {
    _validateFrequency(timesPerDay);
    if (times.length != timesPerDay) {
      throw ReminderScheduleException(
        'Choose exactly $timesPerDay time(s) for a $timesPerDay-times-a-day medicine.',
      );
    }
    for (final t in times) {
      if (t < 0 || t >= kMinutesPerDay) {
        throw ReminderScheduleException('Time must be between 00:00 and 23:59.');
      }
    }
    final uniqueSorted = times.toSet().toList()..sort();
    if (uniqueSorted.length != timesPerDay) {
      throw ReminderScheduleException(
        'Each reminder time for the same day must be different.',
      );
    }
    _customTimes[timesPerDay] = uniqueSorted;
    onChanged?.call();
  }

  void resetToDefault({int? timesPerDay}) {
    if (timesPerDay == null) {
      _customTimes.clear();
      onChanged?.call();
      return;
    }
    _validateFrequency(timesPerDay);
    _customTimes.remove(timesPerDay);
    onChanged?.call();
  }

  void _validateFrequency(int timesPerDay) {
    if (timesPerDay < 1 || timesPerDay > 4) {
      throw ReminderScheduleException('Times per day must be between 1 and 4.');
    }
  }
}

final ReminderScheduleStore reminderScheduleStore = ReminderScheduleStore();
