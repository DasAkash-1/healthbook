////
// [clinic_store.dart] doctor catalog, verification, 7-day open slots & fees, appointment booking conflict rules (20-min slot, 1-hr gap) ar Firestore sync
//
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../models/app_models.dart';
import '../utils/formatters.dart';
import 'auth_service.dart' show kUseDemoMode;

// Longest note a doctor can add when approving a request.
const int kMaxApprovalNoteLength = 300;

// booking conflict, unverified doctor ba invalid slot hole ei custom exception throw kore
class BookingException implements Exception {
  final String message;
  BookingException(this.message);

  @override
  String toString() => message;
}

// Doctors can open hours up to this many days ahead.
const int kBookingWindowDays = 7;

// Patients must leave this much time between appointments with different doctors.
const Duration kBookingGap = Duration(hours: 1);

DateTime _dayStart(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime _hourStart(DateTime d) => DateTime(d.year, d.month, d.day, d.hour);

// Clinic data store with live Firestore persistence for doctors, open hours, fees & appointments.
// Keeps synchronous API & BookingException rules intact for UI and unit tests.
class ClinicStore {
  final List<Doctor> _doctors = [];
  // doctorId -> hours the doctor has opened (exact hour marks)
  final Map<String, Set<DateTime>> _openHours = {};
  // doctorId -> (hour -> consultation fee)
  final Map<String, Map<DateTime, double>> _slotFees = {};
  final Set<String> _verified = {};
  final List<Appointment> _appointments = [];
  int _nextId = 1;
  final DateTime Function() _clock;

  // [clock] lets tests move time forward. The app uses the real clock.
  ClinicStore({DateTime Function()? clock}) : _clock = clock ?? DateTime.now {
    _seedDoctors();
  }

  DateTime _now() => _clock();

  // Demo mode ba unit test e Firebase initialized na thakle Firestore call skip korbe
  bool get _canUseFirestore => !kUseDemoMode && Firebase.apps.isNotEmpty;

  // Sample doctors so patients can try the flow before real doctors sign up.
  // app khali na dekhanor jonno 3 jon Sylhet demo doctor + kal er 9am-4pm slot seed kore
  void _seedDoctors() {
    final seeds = [
      const Doctor(
        id: 'seed-1',
        name: 'Dr. Sarah Ahmed',
        specialty: 'Cardiology',
        profilePhotoPath: 'assets/doctors/doc_sarah.jpg',
        qualifications: ['MBBS', 'FCPS (Cardiology)'],
        yearsOfExperience: 10,
        hospitalAffiliation: 'Mount Adora Hospital',
        chamberAddress: 'HealthPoint Diagnostic Center, 2nd Floor, Zindabazar, Sylhet, Bangladesh',
        chamberLat: 24.8949,
        chamberLng: 91.8687,
        assistantPhone: '+880 1700-000101',
      ),
      const Doctor(
        id: 'seed-2',
        name: 'Dr. Karim Hossain',
        specialty: 'General Practice',
        profilePhotoPath: 'assets/doctors/doc_karim.jpg',
        qualifications: ['MBBS', 'MD (Medicine)'],
        yearsOfExperience: 7,
        hospitalAffiliation: 'Sylhet City Care Clinic',
        chamberAddress: 'City Care Medical Complex, 3rd Floor, Kajolshah, Sylhet, Bangladesh',
        chamberLat: 24.8989,
        chamberLng: 91.8558,
        assistantPhone: '+880 1700-000102',
      ),
      const Doctor(
        id: 'seed-3',
        name: 'Dr. Nusrat Jahan',
        specialty: 'Dermatology',
        profilePhotoPath: 'assets/doctors/doc_nusrat.jpg',
        qualifications: ['MBBS', 'DDV (Skin)'],
        yearsOfExperience: 9,
        hospitalAffiliation: 'Green Life Skin Center',
        chamberAddress: 'Green Life Consultation Center, 4th Floor, Subhanighat, Sylhet, Bangladesh',
        chamberLat: 24.8914,
        chamberLng: 91.8781,
        assistantPhone: '+880 1700-000103',
      ),
    ];
    _doctors.addAll(seeds);
    _verified.addAll(seeds.map((d) => d.id));

    // Open 9:00 to 16:00 tomorrow for each seeded doctor.
    final tomorrow = _dayStart(_now()).add(const Duration(days: 1));
    for (final doctor in seeds) {
      final hours = _openHours.putIfAbsent(doctor.id, () => <DateTime>{});
      final fees = _slotFees.putIfAbsent(doctor.id, () => {});
      for (var h = 9; h < 17; h++) {
        final slotTime = DateTime(tomorrow.year, tomorrow.month, tomorrow.day, h);
        hours.add(slotTime);
        fees[slotTime] = 800.0;
      }
    }
  }

  // ---------- Doctors ----------

  List<Doctor> get doctors => List.unmodifiable(_doctors);

  List<String> get specialties {
    final list = _doctors.map((d) => d.specialty).toSet().toList()..sort();
    return list;
  }

  Doctor? doctorById(String id) {
    for (final d in _doctors) {
      if (d.id == id) return d;
    }
    return null;
  }

  void addDoctor(Doctor doctor) {
    final idx = _doctors.indexWhere((d) => d.id == doctor.id);
    if (idx != -1) {
      _doctors[idx] = doctor;
    } else {
      _doctors.add(doctor);
    }
  }

  // firestore theke sob doctor ane, sathe verified, open hours ar slot fees o
  Future<void> loadDoctors() async {
    if (!_canUseFirestore) return;
    final snap = await FirebaseFirestore.instance.collection('doctors').get();

    for (final doc in snap.docs) {
      final data = doc.data();

      ////
      // firestore doctor load (auto "Dr." prefix + createdAt newest sort er jonno)
      //
      addDoctor(Doctor(
        id: doc.id,
        name: formatDoctorName(data['name'] as String? ?? ''),
        specialty: data['specialty'] as String? ?? '',
        licenseNumber: data['licenseNumber'] as String? ?? '',
        profilePhotoPath: data['profilePhotoPath'] as String? ?? '',
        chamberAddress: data['chamberAddress'] as String? ?? '',
        chamberLat: (data['chamberLat'] as num?)?.toDouble(),
        chamberLng: (data['chamberLng'] as num?)?.toDouble(),
        assistantPhone: data['assistantPhone'] as String? ?? '',
        hospitalAffiliation: data['hospitalAffiliation'] as String? ?? '',
        biography: data['biography'] as String? ?? '',
        yearsOfExperience: (data['yearsOfExperience'] as num?)?.toInt() ?? 0,
        qualifications: (data['qualifications'] as List<dynamic>? ?? [])
            .map((e) => '$e')
            .toList(),
        createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
      ));
      //

      if (data['verified'] == true) {
        _verified.add(doc.id);
      } else {
        _verified.remove(doc.id);
      }

      final hours = (data['openHours'] as List<dynamic>? ?? [])
          .whereType<Timestamp>()
          .map((t) => _hourStart(t.toDate()))
          .toSet();
      _openHours[doc.id] = hours;

      final rawFees = data['slotFees'] as Map<String, dynamic>?;
      if (rawFees != null) {
        final feeMap = _slotFees.putIfAbsent(doc.id, () => {});
        for (final entry in rawFees.entries) {
          final ms = int.tryParse(entry.key);
          final val = (entry.value as num?)?.toDouble();
          if (ms != null && val != null) {
            feeMap[_hourStart(DateTime.fromMillisecondsSinceEpoch(ms))] = val;
          }
        }
      }
    }
  }

  // ---------- Firestore Appointment Sync ----------

  AppointmentStatus _parseStatus(String? raw) {
    switch (raw) {
      case 'approved':
        return AppointmentStatus.approved;
      case 'rejected':
        return AppointmentStatus.rejected;
      case 'cancelled':
        return AppointmentStatus.cancelled;
      default:
        return AppointmentStatus.pending;
    }
  }

  Map<String, dynamic> _appointmentToMap(Appointment a) => {
        'id': a.id,
        'patientId': a.patientId,
        'patientName': a.patientName,
        'patientPhotoPath': a.patientPhotoPath,
        'doctorId': a.doctorId,
        'start': Timestamp.fromDate(a.start),
        'visitType': a.visitType,
        'note': a.note,
        'status': a.status.name,
        'reason': a.reason,
        'approvalNote': a.approvalNote,
        'consultationFee': a.consultationFee,
        'paymentStatus': a.paymentStatus,
        'paymentMethod': a.paymentMethod,
        'transactionId': a.transactionId,
        'updatedAt': FieldValue.serverTimestamp(),
      };

  Appointment? _appointmentFromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    if (data == null) return null;
    final startTs = data['start'];
    DateTime? start;
    if (startTs is Timestamp) {
      start = startTs.toDate();
    } else if (startTs is String) {
      start = DateTime.tryParse(startTs);
    }
    if (start == null) return null;

    return Appointment(
      id: doc.id,
      patientId: data['patientId'] as String? ?? '',
      patientName: data['patientName'] as String? ?? '',
      patientPhotoPath: data['patientPhotoPath'] as String? ?? '',
      doctorId: data['doctorId'] as String? ?? '',
      start: _hourStart(start),
      visitType: data['visitType'] as String? ?? '',
      note: data['note'] as String? ?? '',
      status: _parseStatus(data['status'] as String?),
      reason: data['reason'] as String? ?? '',
      approvalNote: data['approvalNote'] as String? ?? '',
      consultationFee: (data['consultationFee'] as num?)?.toDouble() ?? 0.0,
      paymentStatus: data['paymentStatus'] as String? ?? 'unpaid',
      paymentMethod: data['paymentMethod'] as String? ?? '',
      transactionId: data['transactionId'] as String? ?? '',
    );
  }

  Future<void> _saveAppointmentToFirestore(Appointment a, {bool isNew = false}) async {
    if (!_canUseFirestore) return;
    try {
      final data = _appointmentToMap(a);
      if (isNew) {
        data['createdAt'] = FieldValue.serverTimestamp();
      }
      await FirebaseFirestore.instance
          .collection('appointments')
          .doc(a.id)
          .set(data, SetOptions(merge: true));
    } catch (e) {
      debugPrint('appointment save hoyni (${a.id}): $e');
    }
  }

  // Logged-in patient ba doctor er sob appointments Firestore theke load kore
  Future<void> loadAppointmentsForUser(
    String userId, {
    required bool isDoctor,
  }) async {
    if (!_canUseFirestore || userId.isEmpty) return;
    try {
      final field = isDoctor ? 'doctorId' : 'patientId';
      final snap = await FirebaseFirestore.instance
          .collection('appointments')
          .where(field, isEqualTo: userId)
          .get();

      for (final doc in snap.docs) {
        final loaded = _appointmentFromDoc(doc);
        if (loaded == null) continue;
        final idx = _appointments.indexWhere((a) => a.id == loaded.id);
        if (idx != -1) {
          _appointments[idx] = loaded;
        } else {
          _appointments.add(loaded);
        }
      }
    } catch (e) {
      debugPrint('appointments load hoyni: $e');
    }
  }

  // patient photo ba name update korle tar cached + Firestore appointments e o mirror kore
  Future<void> syncPatientPhotoOnAppointments(
    String patientId, {
    String? name,
    String? photoPath,
  }) async {
    if (patientId.isEmpty) return;
    final cleanName = name?.trim() ?? '';
    final cleanPhoto = photoPath?.trim() ?? '';
    for (int i = 0; i < _appointments.length; i++) {
      final a = _appointments[i];
      if (a.patientId != patientId) continue;
      _appointments[i] = Appointment(
        id: a.id,
        patientId: a.patientId,
        patientName: cleanName.isNotEmpty ? cleanName : a.patientName,
        patientPhotoPath: cleanPhoto.isNotEmpty ? cleanPhoto : a.patientPhotoPath,
        doctorId: a.doctorId,
        start: a.start,
        visitType: a.visitType,
        note: a.note,
        status: a.status,
        reason: a.reason,
        approvalNote: a.approvalNote,
        consultationFee: a.consultationFee,
        paymentStatus: a.paymentStatus,
        paymentMethod: a.paymentMethod,
        transactionId: a.transactionId,
      );
    }
    if (!_canUseFirestore || (cleanName.isEmpty && cleanPhoto.isEmpty)) return;
    try {
      final snap = await FirebaseFirestore.instance
          .collection('appointments')
          .where('patientId', isEqualTo: patientId)
          .get();
      if (snap.docs.isEmpty) return;
      final batch = FirebaseFirestore.instance.batch();
      for (final doc in snap.docs) {
        batch.set(doc.reference, {
          if (cleanName.isNotEmpty) 'patientName': cleanName,
          if (cleanPhoto.isNotEmpty) 'patientPhotoPath': cleanPhoto,
        }, SetOptions(merge: true));
      }
      await batch.commit();
    } catch (e) {
      debugPrint('appointment photo sync hoyni ($patientId): $e');
    }
  }

  // Logout korle cached live appointments clear kore jate onno account e leak na hoy
  void clearLiveAppointments() {
    if (kUseDemoMode) return;
    _appointments.clear();
  }

  // Payment status / method / transactionId update kore Firestore e sync kore
  Future<void> updateAppointmentPayment(
    String appointmentId, {
    required String paymentStatus,
    String? paymentMethod,
    String? transactionId,
  }) async {
    final a = _findAppointment(appointmentId);
    if (a != null) {
      a.paymentStatus = paymentStatus;
      if (paymentMethod != null) a.paymentMethod = paymentMethod;
      if (transactionId != null) a.transactionId = transactionId;
    }
    if (!_canUseFirestore) return;
    try {
      await FirebaseFirestore.instance
          .collection('appointments')
          .doc(appointmentId)
          .set({
        'paymentStatus': paymentStatus,
        if (paymentMethod != null) 'paymentMethod': paymentMethod,
        if (transactionId != null) 'transactionId': transactionId,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('appointment payment sync hoyni ($appointmentId): $e');
    }
  }

  bool isVerified(String doctorId) => _verified.contains(doctorId);

  void verifyDoctor(String doctorId) {
    _verified.add(doctorId);
    if (_canUseFirestore && !doctorId.startsWith('seed-')) {
      FirebaseFirestore.instance
          .collection('doctors')
          .doc(doctorId)
          .set({'verified': true}, SetOptions(merge: true))
          .catchError((e) => debugPrint('verify save hoyni: $e'));
    }
  }

  void unverifyDoctor(String doctorId) {
    _verified.remove(doctorId);
  }

  // name, specialty ba chamber address diye doctor filter kore (availableOnly check soho)
  List<Doctor> searchDoctors({
    String query = '',
    String? specialty,
    bool availableOnly = false,
  }) {
    final q = query.trim().toLowerCase();
    return _doctors.where((d) {
      if (specialty != null && d.specialty != specialty) return false;
      if (q.isNotEmpty &&
          !d.name.toLowerCase().contains(q) &&
          !d.specialty.toLowerCase().contains(q) &&
          !d.chamberAddress.toLowerCase().contains(q)) {
        return false;
      }
      if (availableOnly && !hasAvailability(d.id)) return false;
      return true;
    }).toList();
  }

  // ---------- Time and availability ----------

  bool _inBookingWindow(DateTime hour) {
    final now = _now();
    return hour.isAfter(now) &&
        hour.isBefore(now.add(const Duration(days: kBookingWindowDays)));
  }

  bool _isBooked(String doctorId, DateTime hour) {
    final normalized = _hourStart(hour);
    return _appointments.any(
      (a) => a.doctorId == doctorId && a.isActive && a.start == normalized,
    );
  }

  bool isHourBooked(String doctorId, DateTime hour) {
    return _isBooked(doctorId, hour);
  }

  bool isHourOpen(String doctorId, DateTime hour) {
    return _openHours[doctorId]?.contains(_hourStart(hour)) ?? false;
  }

  // Open hours on the given day that are still free to book.
  List<DateTime> availableSlotsOn(String doctorId, DateTime day) {
    if (!isVerified(doctorId)) return [];

    final open = _openHours[doctorId] ?? <DateTime>{};
    final slots = open
        .where((h) =>
            _dayStart(h) == _dayStart(day) &&
            _inBookingWindow(h) &&
            !_isBooked(doctorId, h))
        .toList()
      ..sort();
    return slots;
  }

  bool hasAvailability(String doctorId) {
    final today = _dayStart(_now());
    for (var i = 0; i < kBookingWindowDays; i++) {
      final day = today.add(Duration(days: i));
      if (availableSlotsOn(doctorId, day).isNotEmpty) return true;
    }
    return false;
  }

  // ---------- Doctor schedule & Consultation Fees ----------

  void setSlotFee(String doctorId, DateTime hour, double fee) {
    final normalized = _hourStart(hour);
    if (fee < 0) {
      throw BookingException('Consultation fee cannot be negative.');
    }
    _slotFees.putIfAbsent(doctorId, () => {})[normalized] = fee;
    _saveSlotFee(doctorId, normalized, fee);
  }

  double? feeForSlot(String doctorId, DateTime hour) {
    final normalized = _hourStart(hour);
    return _slotFees[doctorId]?[normalized] ?? 800.0;
  }

  Future<void> _saveSlotFee(String doctorId, DateTime hour, double fee) async {
    if (!_canUseFirestore || doctorId.startsWith('seed-')) return;
    try {
      await FirebaseFirestore.instance.collection('doctors').doc(doctorId).set({
        'slotFees': {'${hour.millisecondsSinceEpoch}': fee},
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('slot fee save hoyni: $e');
    }
  }

  // doctor er 7-day schedule e specific hour open/close kore (booked slot close korte dey na)
  void setHourOpen(String doctorId, DateTime hour, bool open, {double? fee}) {
    final normalized = _hourStart(hour);
    final hours = _openHours.putIfAbsent(doctorId, () => <DateTime>{});
    if (open) {
      if (!_inBookingWindow(normalized)) {
        throw BookingException(
          'Hours can only be set up to $kBookingWindowDays days ahead.',
        );
      }
      hours.add(normalized);
      if (fee != null) {
        setSlotFee(doctorId, normalized, fee);
      }
    } else {
      if (_isBooked(doctorId, normalized)) {
        throw BookingException(
          'This hour has booked appointments and cannot be freed.',
        );
      }
      hours.remove(normalized);
      _slotFees[doctorId]?.remove(normalized);
    }
    _saveHour(doctorId, normalized, open);
  }

  Future<void> _saveHour(String doctorId, DateTime hour, bool open) async {
    if (!_canUseFirestore || doctorId.startsWith('seed-')) return;
    try {
      final stamp = Timestamp.fromDate(hour);
      await FirebaseFirestore.instance.collection('doctors').doc(doctorId).set({
        'openHours': open
            ? FieldValue.arrayUnion([stamp])
            : FieldValue.arrayRemove([stamp]),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('hour save hoyni: $e');
    }
  }

  // ---------- Booking (patient) ----------

  // patient er onno doctor er appointment er sathe kompokkhe 1 ghonta gap ache kina check kore
  bool _respectsGap(String patientId, String doctorId, DateTime start) {
    final end = start.add(kSlotLength);
    for (final a in _appointments) {
      if (a.patientId != patientId || a.doctorId == doctorId || !a.isActive) {
        continue;
      }
      final startsAfterGap = !start.isBefore(a.end.add(kBookingGap));
      final endsBeforeGap = !a.start.isBefore(end.add(kBookingGap));
      if (!startsAfterGap && !endsBeforeGap) return false;
    }
    return true;
  }

  bool _hasUpcomingBookingWith(String patientId, String doctorId) {
    final now = _now();
    return _appointments.any(
      (a) =>
          a.patientId == patientId &&
          a.doctorId == doctorId &&
          a.isUpcomingAt(now),
    );
  }

  bool _hasBookingWithOnDay(String patientId, String doctorId, DateTime day) {
    return _appointments.any(
      (a) =>
          a.patientId == patientId &&
          a.doctorId == doctorId &&
          a.isActive &&
          _dayStart(a.start) == _dayStart(day),
    );
  }

  ////
  // booking er 5 ta core rule check kore (verified, 7-day window, free slot, same-day duplicate, 1-hr gap) tarpor Firestore e save kore
  //
  Appointment requestAppointment({
    required String patientId,
    required String doctorId,
    required DateTime start,
    String visitType = '',
    String note = '',
    String patientName = '',
    String patientPhotoPath = '',
    String paymentStatus = 'unpaid',
    String paymentMethod = '',
    String transactionId = '',
  }) {
    final normalizedStart = _hourStart(start);
    if (doctorById(doctorId) == null) {
      throw BookingException('Doctor not found.');
    }
    if (!isVerified(doctorId)) {
      throw BookingException(
        'This doctor is waiting for verification and cannot take bookings yet.',
      );
    }
    if (visitType.isNotEmpty && !kVisitTypes.contains(visitType)) {
      throw BookingException('Choose a visit type from the list.');
    }
    if (!_inBookingWindow(normalizedStart)) {
      throw BookingException('This time is outside the booking window.');
    }
    if (!isHourOpen(doctorId, normalizedStart)) {
      throw BookingException('This time is no longer available.');
    }
    if (_isBooked(doctorId, normalizedStart)) {
      throw BookingException('This slot has already been booked.');
    }

    final fee = feeForSlot(doctorId, normalizedStart) ?? 800.0;

    if (_hasUpcomingBookingWith(patientId, doctorId)) {
      throw BookingException(
        'You already have an appointment with this doctor. You can book again after it has passed or been cancelled.',
      );
    }
    if (_hasBookingWithOnDay(patientId, doctorId, normalizedStart)) {
      throw BookingException('You already have a visit with this doctor on that day.');
    }
    if (!_respectsGap(patientId, doctorId, normalizedStart)) {
      throw BookingException(
        'You can book with another doctor one hour after your current appointment ends.',
      );
    }

    final uniqueId = 'appt_${DateTime.now().microsecondsSinceEpoch}_${_nextId++}';
    final appointment = Appointment(
      id: uniqueId,
      patientId: patientId,
      patientName: patientName,
      patientPhotoPath: patientPhotoPath,
      doctorId: doctorId,
      start: normalizedStart,
      visitType: visitType,
      note: note,
      consultationFee: fee,
      paymentStatus: paymentStatus,
      paymentMethod: paymentMethod,
      transactionId: transactionId,
    );
    _appointments.add(appointment);
    _saveAppointmentToFirestore(appointment, isNew: true);
    return appointment;
  }

  List<Appointment> appointmentsForPatient(String patientId) {
    final list = _appointments.where((a) => a.patientId == patientId).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    return list;
  }

  // patient upcoming appointment cancel korle slot free kore (approved hole reason mandatory)
  void cancelAppointment(
    String appointmentId,
    String patientId, {
    String reason = '',
  }) {
    final a = _findAppointment(appointmentId);
    if (a == null || a.patientId != patientId) {
      throw BookingException('Appointment not found.');
    }
    if (!a.isActive) {
      throw BookingException('This appointment is already ${a.status.name}.');
    }
    if (!a.start.isAfter(_now())) {
      throw BookingException('This appointment has already started and cannot be cancelled.');
    }
    final cleaned = reason.trim();
    if (a.status == AppointmentStatus.approved && cleaned.isEmpty) {
      throw BookingException('Please give a reason for cancelling an approved appointment.');
    }
    a.status = AppointmentStatus.cancelled;
    a.reason = cleaned;
    _saveAppointmentToFirestore(a);
  }

  // ---------- Requests (doctor) ----------

  List<Appointment> appointmentsForDoctor(String doctorId) {
    final list = _appointments.where((a) => a.doctorId == doctorId).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    return list;
  }

  // doctor pending request approve kore + patient er jonno optional arrival note save kore
  void approveAppointment(
    String appointmentId,
    String doctorId, {
    String note = '',
  }) {
    final a = _findAppointment(appointmentId);
    if (a == null || a.doctorId != doctorId) {
      throw BookingException('Appointment not found.');
    }
    if (a.status != AppointmentStatus.pending) {
      throw BookingException('Only pending requests can be approved.');
    }
    final cleaned = note.trim();
    if (cleaned.length > kMaxApprovalNoteLength) {
      throw BookingException(
        'The note can be at most $kMaxApprovalNoteLength characters.',
      );
    }
    a.status = AppointmentStatus.approved;
    a.approvalNote = cleaned;
    _saveAppointmentToFirestore(a);
  }

  // doctor pending request decline korle reason mandatory rakhe ar Firestore update kore
  void rejectAppointment(
    String appointmentId,
    String doctorId, {
    required String reason,
  }) {
    final a = _findAppointment(appointmentId);
    if (a == null || a.doctorId != doctorId) {
      throw BookingException('Appointment not found.');
    }
    if (a.status == AppointmentStatus.approved) {
      throw BookingException('Approved appointments cannot be cancelled by the doctor.');
    }
    if (a.status != AppointmentStatus.pending) {
      throw BookingException('Only pending requests can be rejected.');
    }
    final cleaned = reason.trim();
    if (cleaned.isEmpty) {
      throw BookingException('Please give a reason for rejecting this request.');
    }
    a.status = AppointmentStatus.rejected;
    a.reason = cleaned;
    _saveAppointmentToFirestore(a);
  }

  // ---------- Summaries ----------

  Appointment? nextApprovedAppointmentFor(String patientId) {
    final now = _now();
    Appointment? next;
    for (final a in _appointments) {
      if (a.patientId != patientId ||
          a.status != AppointmentStatus.approved ||
          !a.end.isAfter(now)) {
        continue;
      }
      if (next == null || a.start.isBefore(next.start)) next = a;
    }
    return next;
  }

  DoctorSummary summaryForDoctor(String doctorId) {
    final now = _now();
    final today = _dayStart(now);
    final mine = _appointments.where((a) => a.doctorId == doctorId).toList();

    final approvedToday = mine
        .where((a) =>
            a.status == AppointmentStatus.approved && _dayStart(a.start) == today)
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));

    Appointment? next;
    for (final a in approvedToday) {
      if (a.end.isAfter(now)) {
        next = a;
        break;
      }
    }

    final pending = mine
        .where((a) => a.status == AppointmentStatus.pending && a.end.isAfter(now))
        .length;

    return DoctorSummary(
      visitsToday: approvedToday.length,
      pendingRequests: pending,
      nextVisit: next,
    );
  }

  Appointment? _findAppointment(String id) {
    for (final a in _appointments) {
      if (a.id == id) return a;
    }
    return null;
  }
}

// The app-wide store.
final ClinicStore clinicStore = ClinicStore();
