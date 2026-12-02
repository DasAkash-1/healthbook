////
// [auth_service.dart] authentication service — FirebaseAuthService ar demo FakeAuthService (register, login, persistent restoreSession, profile update, logout)
//
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../models/app_models.dart';
import '../models/medical_history.dart';
import '../utils/formatters.dart';
import 'clinic_store.dart';
import 'clinical_sync_service.dart';
import 'location_store.dart';
import 'medical_history_store.dart';

// true thakle demo mode (local memory) e cholbe - Firebase ready hole false kore diba!
const bool kUseDemoMode = false;

// debug build er demo credentials
const String kDemoPassword = 'Demo1234';
const String kDemoPatientEmail = 'demo.patient@healthbook.test';
const String kDemoDoctorEmail = 'demo.doctor@healthbook.test';

// registration ar edit profile er somoy form theke pathano sob user/doctor field ek sathe rakhe
class UserProfile {
  final String name;
  final String phone;
  final DateTime dateOfBirth;
  final String? specialty;
  final String? licenseNumber;
  final MedicalHistory? medicalHistory;
  final String? profilePhotoPath;
  final String? gender;
  final String? homeAddress;
  final double? homeLat;
  final double? homeLng;
  final String? biography;
  final List<String>? qualifications;
  final int? yearsOfExperience;
  final String? hospitalAffiliation;
  final String? chamberAddress;
  final double? chamberLat;
  final double? chamberLng;
  final String? assistantPhone;

  const UserProfile({
    required this.name,
    required this.phone,
    required this.dateOfBirth,
    this.specialty,
    this.licenseNumber,
    this.medicalHistory,
    this.profilePhotoPath,
    this.gender,
    this.homeAddress,
    this.homeLat,
    this.homeLng,
    this.biography,
    this.qualifications,
    this.yearsOfExperience,
    this.hospitalAffiliation,
    this.chamberAddress,
    this.chamberLat,
    this.chamberLng,
    this.assistantPhone,
  });
}

class AuthException implements Exception {
  final String message;
  AuthException(this.message);
  @override
  String toString() => message;
}

// email OTP verify kora na thakle login screen e ei error dhore OTP screen khulbe
class EmailNotVerifiedException extends AuthException {
  final String uid;
  final String email;
  final String name;

  EmailNotVerifiedException({
    required this.uid,
    required this.email,
    required this.name,
  }) : super('Please verify your email with the 6-digit OTP code first.');
}

// common interface — live FirebaseAuthService ar offline FakeAuthService duitai eta implement kore
abstract class AuthService {
  AppUser? get currentUser;

  // app bondho kore abar open korle saved session restore kore
  Future<AppUser?> restoreSession();

  Future<void> register({
    required String email,
    required String password,
    required UserRole role,
    required UserProfile profile,
  });

  Future<AppUser> login({required String email, required String password});

  // current password re-authenticate kore tarpor notun password update kore
  Future<void> changePassword({
    required String email,
    required String currentPassword,
    required String newPassword,
  });

  // forgot password flow: demo mode e OTP verify kore newPassword set korbe, live e Firebase email pathabe
  // Firebase Auth password reset email link pathay
  Future<void> resetPassword({
    required String email,
    String? newPassword,
  });

  ////
  // users/{uid}, doctors/{uid} (doctor hole) ar patient_records/appointments (patient hole) ek sathe sync kore
  //
  Future<void> updateProfile({
    required String email,
    required UserProfile profile,
  });

  void logout();
}

class _Account {
  final String password;
  final AppUser user;
  _Account({required this.password, required this.user});
}

// ---------------- DEMO / TEST AUTH SERVICE (IN-MEMORY) ----------------

// kUseDemoMode = true hole ba unit test e local memory te login/register handle kore
class FakeAuthService implements AuthService {
  final Map<String, _Account> _accounts = {};
  AppUser? _current;

  FakeAuthService() {
    if (kDebugMode) _seedDemoAccounts();
  }

  // demo patient ar demo doctor age thekei ready kore rakhlam
  // demo mode er jonno ready-made patient, doctor, appointment ar prescription data preload kore
  void _seedDemoAccounts() {
    const patientId = kDemoPatientEmail;
    const doctorId = kDemoDoctorEmail;

    _accounts[patientId] = _Account(
      password: kDemoPassword,
      user: const AppUser(
        id: patientId,
        email: patientId,
        name: 'Demo Patient',
        role: UserRole.patient,
        phone: '+880 1711-223344',
        gender: 'Male',
        homeAddress: 'Zindabazar, Sylhet',
      ),
    );
    _accounts[doctorId] = _Account(
      password: kDemoPassword,
      user: const AppUser(
        id: doctorId,
        email: doctorId,
        name: 'Dr. Demo Doctor',
        role: UserRole.doctor,
        phone: '+880 1700-000104',
        profilePhotoPath: 'assets/doctors/doc_demo.jpg',
      ),
    );

    clinicStore.addDoctor(const Doctor(
      id: doctorId,
      name: 'Dr. Demo Doctor',
      specialty: 'General Practice',
      profilePhotoPath: 'assets/doctors/doc_demo.jpg',
      qualifications: ['MBBS', 'BCS (Health)'],
      licenseNumber: 'DEMO-0001',
      yearsOfExperience: 8,
      hospitalAffiliation: 'Sylhet City Medical Center',
      chamberAddress: 'Sunrise Diagnostic Complex, Ambarkhana, Sylhet',
      chamberLat: 24.9045,
      chamberLng: 91.8707,
      assistantPhone: '+880 1700-000104',
    ));
    clinicStore.verifyDoctor(doctorId);

    final now = DateTime.now();
    final tomorrowNine = DateTime(now.year, now.month, now.day + 1, 9);
    clinicStore.setHourOpen(doctorId, tomorrowNine, true, fee: 800.0);
    final appt = clinicStore.requestAppointment(
      patientId: patientId,
      doctorId: doctorId,
      start: tomorrowNine,
      patientName: 'Demo Patient',
      visitType: 'Checkup',
      paymentStatus: 'paid',
      paymentMethod: 'bKash',
      transactionId: 'HBK-BKS-DEMO101',
    );
    clinicStore.approveAppointment(appt.id, doctorId);

    medicalHistoryStore.save(
      patientId: patientId,
      editorId: patientId,
      history: MedicalHistory(
        allergies: 'None known',
        conditions: 'None',
        surgeries: 'None',
        currentMedicines: 'None',
        updatedAt: DateTime.now(),
        bloodGroup: 'O+',
        emergencyContactName: 'Rahim Uddin',
        emergencyContactRelationship: 'Brother',
        emergencyContactPhone: '+880 1711-000000',
        heightCm: 170,
        weightKg: 70,
      ),
    );
  }

  @override
  AppUser? get currentUser => _current;

  @override
  Future<AppUser?> restoreSession() async => _current;

  @override
  Future<void> register({
    required String email,
    required String password,
    required UserRole role,
    required UserProfile profile,
  }) async {
    await Future.delayed(const Duration(milliseconds: 500));

    final key = email.trim().toLowerCase();
    if (_accounts.containsKey(key)) {
      throw AuthException('An account already exists for this email.');
    }
    if (role == UserRole.doctor &&
        (profile.specialty == null || profile.specialty!.trim().isEmpty)) {
      throw AuthException('Please choose your specialty.');
    }
    if (role == UserRole.doctor &&
        (profile.licenseNumber == null || profile.licenseNumber!.trim().isEmpty)) {
      throw AuthException('Please enter your medical license number.');
    }
    if (role == UserRole.patient) {
      final history = profile.medicalHistory;
      if (history == null || history.allergies.trim().isEmpty) {
        throw AuthException('Please enter your allergies, or write "None".');
      }
    }

    ////
    // new doctor er name e auto "Dr." prefix add kore
    //
    final savedName = role == UserRole.doctor ? formatDoctorName(profile.name) : profile.name.trim();
    //
    final user = AppUser(
      id: key,
      email: key,
      name: savedName,
      role: role,
      phone: profile.phone,
      dateOfBirth: profile.dateOfBirth,
      profilePhotoPath: profile.profilePhotoPath,
      gender: profile.gender,
      homeAddress: profile.homeAddress,
      homeLat: profile.homeLat,
      homeLng: profile.homeLng,
    );
    _accounts[key] = _Account(password: password, user: user);

    if (role == UserRole.patient) {
      clinicalSyncService.cachePatientMeta(
        key,
        name: profile.name,
        photoPath: profile.profilePhotoPath,
      );
      medicalHistoryStore.save(
        patientId: key,
        editorId: key,
        history: profile.medicalHistory!,
      );
    }
    if (role == UserRole.doctor) {
      clinicStore.addDoctor(Doctor(
        id: key,
        name: savedName,
        specialty: profile.specialty!,
        licenseNumber: profile.licenseNumber!.trim(),
        chamberAddress: profile.chamberAddress ?? 'Main Chamber, Sylhet',
        assistantPhone: profile.assistantPhone ?? '+880 1700-000100',
        biography: profile.biography ?? '',
        qualifications: profile.qualifications ?? [],
        yearsOfExperience: profile.yearsOfExperience ?? 0,
        hospitalAffiliation: profile.hospitalAffiliation ?? '',
        profilePhotoPath: profile.profilePhotoPath ?? '',
        gender: profile.gender ?? '',
        homeAddress: profile.homeAddress ?? '',
        dateOfBirth: profile.dateOfBirth,
        phone: profile.phone,
        createdAt: DateTime.now(),
      ));
    }
  }

  @override
  Future<AppUser> login({
    required String email,
    required String password,
  }) async {
    await Future.delayed(const Duration(milliseconds: 500));
    final key = email.trim().toLowerCase();
    final account = _accounts[key];
    if (account == null || account.password != password) {
      throw AuthException('Incorrect email or password.');
    }
    _current = account.user;
    locationStore.syncFromUser(account.user);
    if (account.user.role == UserRole.patient) {
      clinicalSyncService.cachePatientMeta(
        account.user.id,
        name: account.user.name,
        photoPath: account.user.profilePhotoPath,
      );
    }
    return account.user;
  }

  @override
  Future<void> changePassword({
    required String email,
    required String currentPassword,
    required String newPassword,
  }) async {
    await Future.delayed(const Duration(milliseconds: 300));
    final key = email.trim().toLowerCase();
    final account = _accounts[key];
    if (account == null || account.password != currentPassword) {
      throw AuthException('Incorrect current password.');
    }
    if (newPassword.trim().length < 6) {
      throw AuthException('New password must be at least 6 characters.');
    }
    _accounts[key] = _Account(password: newPassword, user: account.user);
  }

  @override
  Future<void> resetPassword({
    required String email,
    String? newPassword,
  }) async {
    await Future.delayed(const Duration(milliseconds: 300));
    final key = email.trim().toLowerCase();
    final account = _accounts[key];
    if (account == null) {
      throw AuthException('No account found for this email.');
    }
    if (newPassword == null || newPassword.trim().length < 6) {
      throw AuthException('New password must be at least 6 characters.');
    }
    _accounts[key] = _Account(password: newPassword, user: account.user);
  }

  @override
  Future<void> updateProfile({
    required String email,
    required UserProfile profile,
  }) async {
    await Future.delayed(const Duration(milliseconds: 300));
    final key = email.trim().toLowerCase();
    final account = _accounts[key];
    if (account == null) throw AuthException('Account not found.');

    final savedName = account.user.role == UserRole.doctor
        ? formatDoctorName(profile.name)
        : profile.name.trim();
    final updatedUser = account.user.copyWith(
      name: savedName,
      phone: profile.phone,
      dateOfBirth: profile.dateOfBirth,
      profilePhotoPath: profile.profilePhotoPath ?? account.user.profilePhotoPath,
      gender: profile.gender ?? account.user.gender,
      homeAddress: profile.homeAddress ?? account.user.homeAddress,
      homeLat: profile.homeLat ?? account.user.homeLat,
      homeLng: profile.homeLng ?? account.user.homeLng,
    );
    _accounts[key] = _Account(password: account.password, user: updatedUser);
    if (_current?.id == key) {
      _current = updatedUser;
      locationStore.syncFromUser(updatedUser);
    }

    if (account.user.role == UserRole.patient) {
      await clinicalSyncService.syncPatientMeta(
        key,
        name: updatedUser.name,
        photoPath: updatedUser.profilePhotoPath,
      );
      await clinicStore.syncPatientPhotoOnAppointments(
        key,
        name: updatedUser.name,
        photoPath: updatedUser.profilePhotoPath,
      );
    }

    if (account.user.role == UserRole.doctor) {
      final existing = clinicStore.doctorById(key);
      clinicStore.addDoctor(
        (existing ??
                Doctor(
                  id: key,
                  name: savedName,
                  specialty: profile.specialty ?? 'General Practice',
                ))
            .copyWith(
          name: savedName,
          specialty: profile.specialty,
          licenseNumber: profile.licenseNumber,
          chamberAddress: profile.chamberAddress,
          chamberLat: profile.chamberLat,
          chamberLng: profile.chamberLng,
          assistantPhone: profile.assistantPhone,
          biography: profile.biography,
          qualifications: profile.qualifications,
          yearsOfExperience: profile.yearsOfExperience,
          hospitalAffiliation: profile.hospitalAffiliation,
          profilePhotoPath: profile.profilePhotoPath,
          gender: profile.gender,
          homeAddress: profile.homeAddress,
          dateOfBirth: profile.dateOfBirth,
          phone: profile.phone,
        ),
      );
    }
  }

  @override
  void logout() {
    locationStore.reset();
    _current = null;
  }
}

// ---------------- LIVE FIREBASE + FIRESTORE AUTH SERVICE ----------------

////
// live Firebase Auth + Firestore implementation — real user accounts & persistent login handle kore
//
class FirebaseAuthService implements AuthService {
  fb.FirebaseAuth get _auth => fb.FirebaseAuth.instance;
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  AppUser? _current;

  @override
  AppUser? get currentUser => _current;

  @override
  Future<void> register({
    required String email,
    required String password,
    required UserRole role,
    required UserProfile profile,
  }) async {
    final key = email.trim().toLowerCase();
    if (role == UserRole.doctor && profile.specialty == null) {
      throw AuthException('Please choose your specialty.');
    }
    if (role == UserRole.doctor &&
        (profile.licenseNumber == null || profile.licenseNumber!.trim().isEmpty)) {
      throw AuthException('Please enter your medical license number.');
    }
    final history = profile.medicalHistory;
    if (role == UserRole.patient &&
        (history == null || history.allergies.trim().isEmpty)) {
      throw AuthException('Please enter your allergies, or write "None".');
    }

    fb.UserCredential cred;
    try {
      cred = await _auth.createUserWithEmailAndPassword(
        email: key,
        password: password,
      );
    } on fb.FirebaseAuthException catch (e) {
      throw AuthException(_message(e));
    }

    // batch write diye users ar doctors collection ek sathe save korchi
    try {
      final uid = cred.user!.uid;
      final batch = _db.batch();
      ////
      // new doctor register hole name e auto "Dr." prefix + createdAt timestamp save kore
      //
      final savedName = role == UserRole.doctor ? formatDoctorName(profile.name) : profile.name.trim();
      //

      batch.set(_db.collection('users').doc(uid), {
        'email': key,
        'emailVerified': true,
        'emailVerifiedAt': Timestamp.fromDate(DateTime.now()),
        'name': savedName,
        'role': role.name,
        'phone': profile.phone,
        'dateOfBirth': Timestamp.fromDate(profile.dateOfBirth),
        'profilePhotoPath': profile.profilePhotoPath ?? '',
        'gender': profile.gender ?? '',
        'homeAddress': profile.homeAddress ?? '',
        if (profile.homeLat != null) 'homeLat': profile.homeLat,
        if (profile.homeLng != null) 'homeLng': profile.homeLng,
        'specialty': profile.specialty,
        'licenseNumber': profile.licenseNumber?.trim(),
        if (history != null)
          'medicalHistory': ClinicalSyncService.medicalHistoryToMap(history),
      });

      if (role == UserRole.patient) {
        batch.set(_db.collection('patient_records').doc(uid), {
          'patientId': uid,
          'patientName': profile.name,
          'patientPhotoPath': profile.profilePhotoPath ?? '',
          'authorizedDoctors': <String>[],
          if (history != null)
            'medicalHistory': ClinicalSyncService.medicalHistoryToMap(history),
          'prescriptions': <Map<String, dynamic>>[],
          'prescriptionHistory': <Map<String, dynamic>>[],
          'doseLogs': <Map<String, dynamic>>[],
          'checkupReports': <Map<String, dynamic>>[],
          'reminderTimes': <String, dynamic>{},
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      if (role == UserRole.doctor) {
        batch.set(_db.collection('doctors').doc(uid), {
          'name': savedName,
          'createdAt': FieldValue.serverTimestamp(),
          'specialty': profile.specialty,
          'licenseNumber': profile.licenseNumber?.trim(),
          'profilePhotoPath': profile.profilePhotoPath ?? '',
          'chamberAddress': profile.chamberAddress ?? '',
          if (profile.chamberLat != null) 'chamberLat': profile.chamberLat,
          if (profile.chamberLng != null) 'chamberLng': profile.chamberLng,
          'assistantPhone': profile.assistantPhone ?? '',
          'hospitalAffiliation': profile.hospitalAffiliation ?? '',
          'yearsOfExperience': profile.yearsOfExperience ?? 0,
          'biography': profile.biography ?? '',
          'qualifications': profile.qualifications ?? [],
          'verified': false,
          'openHours': [],
        });
      }
      await batch.commit();
    } on FirebaseException catch (e) {
      await cred.user!.delete();
      throw AuthException('Could not save your profile (${e.code}). Try again.');
    }

    await _auth.signOut();
  }

  ////
  // persistent session restore (app close kore abar open korle auto login rakhe)
  //
  @override
  Future<AppUser?> restoreSession() async {
    if (Firebase.apps.isEmpty) return null;
    try {
      final fbUser = _auth.currentUser ??
          await _auth
              .authStateChanges()
              .first
              .timeout(const Duration(seconds: 2), onTimeout: () => null);
      if (fbUser == null) return null;
      return await _hydrateSignedInUser(fbUser.uid, fbUser.email ?? '');
    } on AuthException {
      return null;
    } catch (e) {
      debugPrint('session restore hoyni: $e');
      return null;
    }
  }
  //

  @override
  Future<AppUser> login({
    required String email,
    required String password,
  }) async {
    final key = email.trim().toLowerCase();
    fb.UserCredential cred;
    try {
      cred = await _auth.signInWithEmailAndPassword(
        email: key,
        password: password,
      );
    } on fb.FirebaseAuthException catch (e) {
      throw AuthException(_message(e));
    }
    return _hydrateSignedInUser(cred.user!.uid, key);
  }

  ////
  // login ar auto-restore duita tei shared profile + doctors + appointments + clinical sync
  //
  Future<AppUser> _hydrateSignedInUser(String uid, String fallbackEmail) async {
    final snap = await _db.collection('users').doc(uid).get();
    final data = snap.data();
    if (data == null) {
      await _auth.signOut();
      throw AuthException('Account profile not found. Please register again.');
    }
    final email = (data['email'] as String? ?? fallbackEmail).trim().toLowerCase();
    if (data['emailVerified'] == false) {
      await _auth.signOut();
      throw EmailNotVerifiedException(
        uid: uid,
        email: email,
        name: data['name'] as String? ?? '',
      );
    }

    final role = data['role'] == 'doctor' ? UserRole.doctor : UserRole.patient;
    final user = AppUser(
      id: uid,
      email: email,
      name: data['name'] as String? ?? '',
      role: role,
      phone: data['phone'] as String? ?? '',
      dateOfBirth: (data['dateOfBirth'] as Timestamp?)?.toDate(),
      profilePhotoPath: data['profilePhotoPath'] as String?,
      gender: data['gender'] as String?,
      homeAddress: data['homeAddress'] as String?,
      homeLat: (data['homeLat'] as num?)?.toDouble(),
      homeLng: (data['homeLng'] as num?)?.toDouble(),
    );

    // age current user set kore nichi jate ClinicalSyncService user k chinte pare
    _current = user;
    locationStore.syncFromUser(user);
    clinicalSyncService.initHooks();
    clinicStore.clearLiveAppointments();
    clinicalSyncService.clearLiveCache();

    await Future.wait([
      clinicStore.loadDoctors().catchError((e) => debugPrint('doctor load hoyni: $e')),
      clinicStore
          .loadAppointmentsForUser(uid, isDoctor: role == UserRole.doctor)
          .catchError((e) => debugPrint('appointments load hoyni: $e')),
    ]);

    try {
      if (role == UserRole.patient) {
        final fallbackHistory = ClinicalSyncService.medicalHistoryFromMap(
          data['medicalHistory'] as Map<String, dynamic>?,
        );
        await clinicalSyncService.loadForPatient(
          uid,
          patientName: user.name,
          patientPhotoPath: user.profilePhotoPath,
          fallbackUserHistory: fallbackHistory,
        );
      } else {
        await clinicalSyncService.loadForDoctor(uid);
      }
    } catch (e) {
      debugPrint('clinical records load hoyni: $e');
    }

    return user;
  }
  //

  @override
  void logout() {
    clinicStore.clearLiveAppointments();
    clinicalSyncService.clearLiveCache();
    locationStore.reset();
    if (Firebase.apps.isNotEmpty) _auth.signOut();
    _current = null;
  }

  @override
  Future<void> changePassword({
    required String email,
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      final user = _auth.currentUser;
      if (user == null || user.email?.toLowerCase() != email.trim().toLowerCase()) {
        throw AuthException('No user signed in.');
      }
      if (newPassword.trim().length < 6) {
        throw AuthException('New password must be at least 6 characters.');
      }
      final cred = fb.EmailAuthProvider.credential(
        email: email,
        password: currentPassword,
      );
      await user.reauthenticateWithCredential(cred);
      await user.updatePassword(newPassword);
    } on fb.FirebaseAuthException catch (e) {
      throw AuthException(_message(e));
    }
  }

  @override
  Future<void> resetPassword({
    required String email,
    String? newPassword,
  }) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim().toLowerCase());
    } on fb.FirebaseAuthException catch (e) {
      throw AuthException(_message(e));
    }
  }

  @override
  Future<void> updateProfile({
    required String email,
    required UserProfile profile,
  }) async {
    final fbUser = _auth.currentUser;
    if (fbUser == null) throw AuthException('No user signed in.');
    final uid = fbUser.uid;

    try {
      final docRef = _db.collection('users').doc(uid);
      final snap = await docRef.get();
      final role = (snap.data()?['role'] == 'doctor')
          ? UserRole.doctor
          : UserRole.patient;

      final savedName = role == UserRole.doctor ? formatDoctorName(profile.name) : profile.name.trim();

      await docRef.set({
        'name': savedName,
        'phone': profile.phone,
        'dateOfBirth': Timestamp.fromDate(profile.dateOfBirth),
        if (profile.profilePhotoPath != null)
          'profilePhotoPath': profile.profilePhotoPath,
        if (profile.gender != null) 'gender': profile.gender,
        if (profile.homeAddress != null) 'homeAddress': profile.homeAddress,
        if (profile.homeLat != null) 'homeLat': profile.homeLat,
        if (profile.homeLng != null) 'homeLng': profile.homeLng,
        if (role == UserRole.doctor) ...{
          if (profile.specialty != null) 'specialty': profile.specialty,
          if (profile.licenseNumber != null)
            'licenseNumber': profile.licenseNumber?.trim(),
        },
      }, SetOptions(merge: true));

      if (role == UserRole.doctor) {
        await _db.collection('doctors').doc(uid).set({
          'name': savedName,
          if (profile.specialty != null) 'specialty': profile.specialty,
          if (profile.licenseNumber != null)
            'licenseNumber': profile.licenseNumber?.trim(),
          if (profile.profilePhotoPath != null)
            'profilePhotoPath': profile.profilePhotoPath,
          if (profile.chamberAddress != null)
            'chamberAddress': profile.chamberAddress,
          if (profile.chamberLat != null) 'chamberLat': profile.chamberLat,
          if (profile.chamberLng != null) 'chamberLng': profile.chamberLng,
          if (profile.assistantPhone != null)
            'assistantPhone': profile.assistantPhone,
          if (profile.hospitalAffiliation != null)
            'hospitalAffiliation': profile.hospitalAffiliation,
          if (profile.biography != null) 'biography': profile.biography,
          if (profile.yearsOfExperience != null)
            'yearsOfExperience': profile.yearsOfExperience,
          if (profile.qualifications != null)
            'qualifications': profile.qualifications,
        }, SetOptions(merge: true));

        final existing = clinicStore.doctorById(uid);
        if (existing != null) {
          clinicStore.addDoctor(existing.copyWith(
            name: savedName,
            specialty: profile.specialty,
            licenseNumber: profile.licenseNumber,
            profilePhotoPath: profile.profilePhotoPath,
            chamberAddress: profile.chamberAddress,
            chamberLat: profile.chamberLat,
            chamberLng: profile.chamberLng,
            assistantPhone: profile.assistantPhone,
            hospitalAffiliation: profile.hospitalAffiliation,
            biography: profile.biography,
            yearsOfExperience: profile.yearsOfExperience,
            qualifications: profile.qualifications,
            phone: profile.phone,
          ));
        }
      }

      _current = (_current ??
              AppUser(id: uid, email: email, name: savedName, role: role))
          .copyWith(
        name: savedName,
        phone: profile.phone,
        dateOfBirth: profile.dateOfBirth,
        profilePhotoPath: profile.profilePhotoPath,
        gender: profile.gender,
        homeAddress: profile.homeAddress,
        homeLat: profile.homeLat,
        homeLng: profile.homeLng,
      );
      locationStore.syncFromUser(_current);

      if (role == UserRole.patient) {
        final photo = profile.profilePhotoPath ?? _current?.profilePhotoPath;
        await clinicalSyncService.syncPatientMeta(uid, name: profile.name, photoPath: photo);
        await clinicStore.syncPatientPhotoOnAppointments(uid, name: profile.name, photoPath: photo);
      }
    } on FirebaseException catch (e) {
      throw AuthException('Could not update profile (${e.code}).');
    }
  }

  // Firebase error code gula k user-friendly readable message e convert kore
  String _message(fb.FirebaseAuthException e) {
    switch (e.code) {
      case 'email-already-in-use':
        return 'An account already exists for this email.';
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'weak-password':
        return 'Password is too weak. Use at least 6 characters.';
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
        return 'Incorrect email or password.';
      case 'too-many-requests':
        return 'Too many attempts. Please try again later.';
      case 'network-request-failed':
        return 'No internet connection.';
      default:
        return 'Something went wrong (${e.code}).';
    }
  }
}

// demo mode on thakle local FakeAuthService, Firebase ready hole kUseDemoMode = false korba
final AuthService authService =
    kUseDemoMode ? FakeAuthService() : FirebaseAuthService();
