import '../utils/reminder_planner.dart';

// Stores custom daily reminder times per medication frequency (1 to 4 times/day).
// Times are minutes after midnight (09:30 is 570). Falls back to
// [kDefaultDoseTimesByFrequency] whenever a user has not customized a frequency
// or resets back to defaults.
class ReminderScheduleException implements Exception {
  final String message;
  ReminderScheduleException(this.message);

  @override
  String toString() => message;
}

class ReminderScheduleStore {
  // Maps frequency (1..4) -> sorted list of unique times (minutes after midnight).
  final Map<int, List<int>> _customTimes = {};

  // Returns the active times for [timesPerDay] (custom if set, otherwise default).
  List<int> timesFor(int timesPerDay) {
    _validateFrequency(timesPerDay);
    final custom = _customTimes[timesPerDay];
    if (custom != null && custom.length == timesPerDay) {
      return List.unmodifiable(custom);
    }
    return List.unmodifiable(kDefaultDoseTimesByFrequency[timesPerDay]!);
  }

  // Returns true if [timesPerDay] has a user-customized schedule.
  bool isCustomized(int timesPerDay) {
    _validateFrequency(timesPerDay);
    return _customTimes.containsKey(timesPerDay);
  }

  // Returns a map of only the customized frequencies for passing into planReminders().
  Map<int, List<int>> get customTimesMap {
    return {
      for (final entry in _customTimes.entries)
        entry.key: List<int>.from(entry.value),
    };
  }

  // Saves a custom list of times for [timesPerDay].
  // Every time must be 00:00 to 23:59, the count must match [timesPerDay],
  // and duplicates are rejected.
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
  }

  // Clears custom times for [timesPerDay] (or all frequencies if null).
  void resetToDefault({int? timesPerDay}) {
    if (timesPerDay == null) {
      _customTimes.clear();
      return;
    }
    _validateFrequency(timesPerDay);
    _customTimes.remove(timesPerDay);
  }

  void _validateFrequency(int timesPerDay) {
    if (timesPerDay < 1 || timesPerDay > 4) {
      throw ReminderScheduleException('Times per day must be between 1 and 4.');
    }
  }
}

// App-wide singleton for custom medicine reminder times.
final ReminderScheduleStore reminderScheduleStore = ReminderScheduleStore();
