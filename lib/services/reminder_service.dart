////
// [reminder_service.dart] flutter_local_notifications + timezone diye phone e local medicine alarm schedule kore (notification thekei Taken mark kora jay)
//
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../utils/dose_schedule.dart';
import '../utils/reminder_planner.dart';
import 'clinic_store.dart';
import 'prescription_store.dart';
import 'reminder_schedule_store.dart';

// Puts a patient's medicine and appointment reminders on the phone as notifications.
// What to remind about is decided in planReminders and planMissedDoseChecks
// (lib/utils/reminder_planner.dart).
//
// Medicine notifications have a "Taken" button. A second notification follows an hour
// after a dose was due if it has not been recorded.
//
// TODO(backend): when the data comes from a server, call refreshFor after every sync.
// Doses are kept inside the running app for now, so the "Taken" button only works while
// the app is still running in the background. Once doses are saved on a server, record
// them from the notification even when the app was closed. Messages that start on the
// server, such as "your appointment was approved" or "a new request is waiting" for the
// doctor, need server push notifications, not this class.
class ReminderService {
  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  // The exact-alarm screen in Settings is only opened once per app run, so the
  // person is not sent there again every time reminders are planned.
  bool _askedForExactAlarms = false;

  static const _takenActionId = 'dose_taken';

  // Appointment reminders: a plain notification.
  static const _plainDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'healthbook_reminders',
      'Reminders',
      channelDescription: 'Medicine and appointment reminders',
      importance: Importance.high,
      priority: Priority.high,
      // Tints the small caduceus icon in the notification shade (the status bar itself
      // always shows it in white).
      color: Color(0xFF1F1A61),
    ),
  );

  // Medicine reminders: the same, plus a "Taken" button. The button opens the app,
  // because the doses are kept inside the running app.
  static const _doseDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'healthbook_reminders',
      'Reminders',
      channelDescription: 'Medicine and appointment reminders',
      importance: Importance.high,
      priority: Priority.high,
      color: Color(0xFF1F1A61),
      actions: [
        AndroidNotificationAction(_takenActionId, 'Taken', showsUserInterface: true),
      ],
    ),
  );

  // Initializes the local notification plugin once per app lifecycle.
  Future<void> _init() async {
    if (_initialized) return;
    // Small status-bar icon: a white caduceus on transparent (res/drawable-*/ic_stat_caduceus.png).
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('ic_stat_caduceus'),
    );
    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: _onNotificationResponse,
    );
    _initialized = true;
  }

  // Runs when a notification or one of its buttons is tapped.
  void _onNotificationResponse(NotificationResponse response) {
    // A plain tap just opens the app.
    if (response.actionId != _takenActionId) return;

    final dose = DosePayload.parse(response.payload);
    if (dose == null) return;

    for (final medicationId in dose.medicationIds) {
      try {
        prescriptionStore.logDoseForSlot(
          patientId: dose.patientId,
          medicationId: medicationId,
          slot: dose.slot,
          taken: true,
        );
      } on PrescriptionException catch (e) {
        // Already recorded, or no longer due: there is nothing more to do.
        debugPrint('Dose not recorded from the notification: ${e.message}');
      }
    }
    refreshFor(dose.patientId);
  }

  // Exact alarms ring on the minute. Android 14 and newer only allow them once the
  // person switches on "Alarms & reminders" for the app in Settings. Without that
  // we fall back to inexact timing, which can be many minutes late.
  Future<AndroidScheduleMode> _chooseScheduleMode(
    AndroidFlutterLocalNotificationsPlugin? android,
  ) async {
    var canUseExact = await android?.canScheduleExactNotifications() ?? false;
    if (!canUseExact && !_askedForExactAlarms) {
      _askedForExactAlarms = true;
      canUseExact = await android?.requestExactAlarmsPermission() ?? false;
    }
    return canUseExact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
  }

  // Plans the patient's reminders again from what the stores hold now, replacing the
  // old ones. Safe to call as often as needed. It never throws, because a problem with
  // reminders must not break the app.
  ////
  // patient er active medicine gula theke sob upcoming local notification re-schedule kore
  //
  Future<void> refreshFor(String patientId) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;

    try {
      await _init();

      final now = DateTime.now();
      final entries = prescriptionStore.prescribedMedicationsFor(patientId);
      final medications = [for (final e in entries) e.medication];
      final customTimes = reminderScheduleStore.customTimesMap;
      final logged = prescriptionStore.loggedSlotsFor(patientId);

      final plan = [
        ...planReminders(
          now: now,
          medications: medications,
          appointments: clinicStore.appointmentsForPatient(patientId),
          doctorName: (id) => clinicStore.doctorById(id)?.name ?? 'Your doctor',
          customTimesByFrequency: customTimes,
          loggedSlots: logged,
        ),
        ...planMissedDoseChecks(
          now: now,
          medications: medications,
          customTimesByFrequency: customTimes,
          loggedSlots: logged,
          prescribedAt: {for (final e in entries) e.medication.id: e.prescribedDate},
        ),
      ]..sort((a, b) => a.time.compareTo(b.time));

      // Clear previously scheduled local notifications before writing the fresh plan.
      await _plugin.cancelAllPendingNotifications();
      if (plan.isEmpty) return;

      // Android 13 and newer ask the person before an app may show notifications.
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      var allowed = await android?.areNotificationsEnabled() ?? false;
      if (!allowed) {
        allowed = await android?.requestNotificationsPermission() ?? false;
      }
      if (!allowed) return;

      final scheduleMode = await _chooseScheduleMode(android);
      debugPrint(
        'Planning ${plan.length} notifications (${scheduleMode.name}), first at ${plan.first.time}',
      );

      var id = 1;
      for (final reminder in plan) {
        final doseTime = reminder.doseTime;
        await _plugin.zonedSchedule(
          id: id++,
          title: reminder.title,
          body: reminder.body,
          // Only the moment in time matters here, so UTC is used.
          scheduledDate: tz.TZDateTime.from(reminder.time, tz.UTC),
          notificationDetails: doseTime == null ? _plainDetails : _doseDetails,
          androidScheduleMode: scheduleMode,
          payload: doseTime == null
              ? null
              : DosePayload(
                  patientId: patientId,
                  slot: doseTime,
                  medicationIds: reminder.medicationIds,
                ).encode(),
        );
      }
    } catch (e) {
      debugPrint('Could not plan reminders: $e');
    }
  }
}

// App-wide singleton notification scheduler.
final ReminderService reminderService = ReminderService();
