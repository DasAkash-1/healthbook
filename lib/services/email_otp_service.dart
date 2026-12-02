////
// [email_otp_service.dart] 6-digit Email OTP engine — Random.secure code, salted SHA-256 hash Firestore `email_otps` e save, ar EmailJS REST API diye email pathay
//
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'auth_service.dart' show kUseDemoMode;

class OtpException implements Exception {
  final String message;
  OtpException(this.message);
  @override
  String toString() => message;
}

class OtpSendResult {
  final DateTime expiresAt;
  final int resendAfterSeconds;
  final String? debugCode; // EmailJS set na thakle debug mode e ei code dekhabe

  const OtpSendResult({
    required this.expiresAt,
    required this.resendAfterSeconds,
    this.debugCode,
  });
}

class OtpRecord {
  final String storageKey; // Firestore doc ID (registration e email, payment e email__payment)
  final String email;
  final String purpose;
  final String salt;
  final String codeHash;
  final int attempts;
  final bool verified;
  final DateTime sentAt;
  final DateTime expiresAt;

  const OtpRecord({
    String? storageKey,
    required this.email,
    required this.purpose,
    required this.salt,
    required this.codeHash,
    required this.attempts,
    required this.verified,
    required this.sentAt,
    required this.expiresAt,
  }) : storageKey = storageKey ?? email;

  OtpRecord copyWith({int? attempts, bool? verified}) => OtpRecord(
        storageKey: storageKey,
        email: email,
        purpose: purpose,
        salt: salt,
        codeHash: codeHash,
        attempts: attempts ?? this.attempts,
        verified: verified ?? this.verified,
        sentAt: sentAt,
        expiresAt: expiresAt,
      );
}

// OTP store korar interface (demo/test e memory, live e Firestore `email_otps`)
abstract class OtpStorage {
  Future<OtpRecord?> read(String key);
  Future<void> write(OtpRecord record);
  Future<void> incrementAttempts(String key, int newAttempts);
  Future<void> markVerified(String key, {String? uid});
}

class InMemoryOtpStorage implements OtpStorage {
  final Map<String, OtpRecord> _records = {};

  @override
  Future<OtpRecord?> read(String key) async => _records[key];

  @override
  Future<void> write(OtpRecord record) async => _records[record.storageKey] = record;

  @override
  Future<void> incrementAttempts(String key, int newAttempts) async {
    final cur = _records[key];
    if (cur != null) _records[key] = cur.copyWith(attempts: newAttempts);
  }

  @override
  Future<void> markVerified(String key, {String? uid}) async {
    final cur = _records[key];
    if (cur != null) _records[key] = cur.copyWith(verified: true);
  }
}

// live Firebase mode e `email_otps/{docKey}` collection e hashed OTP read/write/verify kore
class FirestoreOtpStorage implements OtpStorage {
  final FirebaseFirestore? _firestoreOverride;
  final InMemoryOtpStorage _fallback = InMemoryOtpStorage();

  FirestoreOtpStorage({FirebaseFirestore? firestore})
      : _firestoreOverride = firestore;

  FirebaseFirestore get _db => _firestoreOverride ?? FirebaseFirestore.instance;

  @override
  Future<OtpRecord?> read(String key) async {
    try {
      final snap = await _db.collection('email_otps').doc(key).get();
      final d = snap.data();
      if (!snap.exists || d == null) return _fallback.read(key);
      return OtpRecord(
        storageKey: key,
        email: d['email'] as String? ?? key,
        purpose: d['purpose'] as String? ?? 'registration',
        salt: d['salt'] as String? ?? '',
        codeHash: d['codeHash'] as String? ?? '',
        attempts: (d['attempts'] as num?)?.toInt() ?? 0,
        verified: d['verified'] == true,
        sentAt: (d['sentAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
        expiresAt: (d['expiresAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      );
    } catch (_) {
      return _fallback.read(key);
    }
  }

  @override
  Future<void> write(OtpRecord record) async {
    await _fallback.write(record);
    try {
      await _db.collection('email_otps').doc(record.storageKey).set({
        'email': record.email,
        'purpose': record.purpose,
        'salt': record.salt,
        'codeHash': record.codeHash,
        'attempts': record.attempts,
        'verified': record.verified,
        'sentAt': Timestamp.fromDate(record.sentAt),
        'expiresAt': Timestamp.fromDate(record.expiresAt),
      });
    } catch (e) {
      debugPrint('OTP Firestore write fallback: $e');
    }
  }

  @override
  Future<void> incrementAttempts(String key, int newAttempts) async {
    await _fallback.incrementAttempts(key, newAttempts);
    try {
      await _db.collection('email_otps').doc(key).update({
        'attempts': newAttempts,
      });
    } catch (_) {}
  }

  @override
  Future<void> markVerified(String key, {String? uid}) async {
    await _fallback.markVerified(key, uid: uid);
    try {
      final batch = _db.batch();
      batch.set(
        _db.collection('email_otps').doc(key),
        {'verified': true, 'verifiedAt': Timestamp.fromDate(DateTime.now())},
        SetOptions(merge: true),
      );
      if (uid != null && uid.isNotEmpty) {
        batch.set(
          _db.collection('users').doc(uid),
          {'emailVerified': true, 'emailVerifiedAt': Timestamp.fromDate(DateTime.now())},
          SetOptions(merge: true),
        );
      }
      await batch.commit();
    } catch (_) {}
  }
}

// base email transport (existing unit test mock er sathe 100% compatible)
abstract class OtpEmailTransport {
  Future<void> sendOtpEmail({
    required String toEmail,
    required String recipientName,
    required String code,
    required int expiryMinutes,
  });
}

// EmailJS ar DebugConsole er jonno optional context (purpose + actionSummary)
abstract class ContextualOtpTransport implements OtpEmailTransport {
  Future<void> sendContextualOtpEmail({
    required String toEmail,
    required String recipientName,
    required String code,
    required int expiryMinutes,
    required String purpose,
    required String actionSummary,
  });
}

// EmailJS REST API diye free plan ei real OTP email pathabe (signup + payment + reset sob kaje!)
////
// Firebase Spark plan e Cloud Functions charai direct EmailJS REST API diye 6-digit OTP email pathay
//
class EmailJsOtpTransport implements ContextualOtpTransport {
  final String serviceId;
  final String templateId;
  final String publicKey;
  final http.Client _client;

  EmailJsOtpTransport({
    required this.serviceId,
    required this.templateId,
    required this.publicKey,
    http.Client? client,
  }) : _client = client ?? http.Client();

  bool get isConfigured =>
      serviceId.isNotEmpty &&
      templateId.isNotEmpty &&
      publicKey.isNotEmpty &&
      !serviceId.startsWith('YOUR_');

  String _purposeTitle(String purpose) => switch (purpose) {
        'payment' => 'Payment Confirmation',
        'password_reset' => 'Password Reset',
        'login_verification' => 'Login Verification',
        _ => 'Account Verification',
      };

  @override
  Future<void> sendOtpEmail({
    required String toEmail,
    required String recipientName,
    required String code,
    required int expiryMinutes,
  }) =>
      sendContextualOtpEmail(
        toEmail: toEmail,
        recipientName: recipientName,
        code: code,
        expiryMinutes: expiryMinutes,
        purpose: 'registration',
        actionSummary: '',
      );

  @override
  Future<void> sendContextualOtpEmail({
    required String toEmail,
    required String recipientName,
    required String code,
    required int expiryMinutes,
    required String purpose,
    required String actionSummary,
  }) async {
    final res = await _client.post(
      Uri.parse('https://api.emailjs.com/api/v1.0/email/send'),
      headers: {'Content-Type': 'application/json', 'origin': 'http://localhost'},
      body: jsonEncode({
        'service_id': serviceId,
        'template_id': templateId,
        'user_id': publicKey,
        'template_params': {
          'to_email': toEmail,
          'to_name': recipientName.isEmpty ? 'Healthbook User' : recipientName,
          'otp_code': code,
          'expiry_minutes': '$expiryMinutes',
          'app_name': 'Healthbook',
          'purpose_title': _purposeTitle(purpose),
          'action_summary': actionSummary.isNotEmpty
              ? actionSummary
              : _purposeTitle(purpose),
        },
      }),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw OtpException('Could not send verification email (${res.statusCode}).');
    }
  }
}

class DebugConsoleOtpTransport implements ContextualOtpTransport {
  @override
  Future<void> sendOtpEmail({
    required String toEmail,
    required String recipientName,
    required String code,
    required int expiryMinutes,
  }) =>
      sendContextualOtpEmail(
        toEmail: toEmail,
        recipientName: recipientName,
        code: code,
        expiryMinutes: expiryMinutes,
        purpose: 'registration',
        actionSummary: '',
      );

  @override
  Future<void> sendContextualOtpEmail({
    required String toEmail,
    required String recipientName,
    required String code,
    required int expiryMinutes,
    required String purpose,
    required String actionSummary,
  }) async {
    final extra = actionSummary.isNotEmpty ? ' | $actionSummary' : '';
    debugPrint('HEALTHBOOK OTP [$purpose] -> $toEmail : $code (valid $expiryMinutes min$extra)');
  }
}

// single unified OTP module: Signup, Login, Forgot Password ar Payment sob jaigay use hoy
class EmailOtpService {
  static const int kOtpExpiryMinutes = 5;
  static const int kResendCooldownSeconds = 60;
  static const int kMaxAttempts = 5;

  final OtpStorage _storage;
  final OtpEmailTransport _transport;
  final DateTime Function() _clock;
  final Random _random = Random.secure();

  EmailOtpService({
    OtpStorage? storage,
    OtpEmailTransport? transport,
    DateTime Function()? clock,
  })  : _storage = storage ?? (kUseDemoMode ? InMemoryOtpStorage() : FirestoreOtpStorage()),
        _transport = transport ?? _defaultTransport(),
        _clock = clock ?? DateTime.now;


  ///////////////////////////////////
  //
  // EmailJS serviceID, TemplateID, publicKey
  //
  //////////////////////////////////
  static OtpEmailTransport _defaultTransport() {
    // EmailJS dashboard theke ei 3 ta ID boshaile live email inbox e OTP jabe
    final emailJs = EmailJsOtpTransport(
      serviceId: 'service_32eqns4',
      templateId: 'template_nrrosxo',
      publicKey: '2KBYr97TMlIErpqq3',
    );
    return emailJs.isConfigured ? emailJs : DebugConsoleOtpTransport();
  }
  //
  //////////////////////////////////
  //
  //////////////////////////////////
  String _norm(String email) => email.trim().toLowerCase();

  // purpose alada hole doc key alada hoy jate signup OTP ar payment OTP clash na kore
  String _docKey(String email, String purpose) {
    final cleanEmail = _norm(email);
    final cleanPurpose = purpose.trim().toLowerCase();
    if (cleanPurpose.isEmpty || cleanPurpose == 'registration') {
      return cleanEmail;
    }
    return '${cleanEmail}__$cleanPurpose';
  }

  String _newCode() => (100000 + _random.nextInt(900000)).toString();
  String _newSalt() =>
      base64UrlEncode(List<int>.generate(16, (_) => _random.nextInt(256)));
  // raw OTP kokhono Firestore e rakhe na — email + purpose + random salt + code er SHA-256 hash banay
  String _hash(String email, String purpose, String code, String salt) =>
      sha256.convert(utf8.encode('${_norm(email)}:$purpose:$salt:$code')).toString();

  // 6-digit OTP generate kore SHA-256 hash save kore ar email pathay
  ////
  // 60s resend cooldown check kore, secure 6-digit code + salt hash save kore ar EmailJS diye inbox e pathay
  //
  Future<OtpSendResult> sendOtp({
    required String email,
    String recipientName = '',
    String purpose = 'registration',
    String actionSummary = '',
  }) async {
    final cleanEmail = _norm(email);
    final key = _docKey(cleanEmail, purpose);
    final now = _clock();

    final existing = await _storage.read(key);
    if (existing != null) {
      final elapsed = now.difference(existing.sentAt).inSeconds;
      if (elapsed >= 0 && elapsed < kResendCooldownSeconds) {
        throw OtpException(
          'Please wait ${kResendCooldownSeconds - elapsed}s before requesting a new code.',
        );
      }
    }

    final code = _newCode();
    final salt = _newSalt();
    final expiresAt = now.add(const Duration(minutes: kOtpExpiryMinutes));

    await _storage.write(OtpRecord(
      storageKey: key,
      email: cleanEmail,
      purpose: purpose,
      salt: salt,
      codeHash: _hash(cleanEmail, purpose, code, salt),
      attempts: 0,
      verified: false,
      sentAt: now,
      expiresAt: expiresAt,
    ));

    if (_transport is ContextualOtpTransport) {
      await _transport.sendContextualOtpEmail(
        toEmail: cleanEmail,
        recipientName: recipientName,
        code: code,
        expiryMinutes: kOtpExpiryMinutes,
        purpose: purpose,
        actionSummary: actionSummary,
      );
    } else {
      await _transport.sendOtpEmail(
        toEmail: cleanEmail,
        recipientName: recipientName,
        code: code,
        expiryMinutes: kOtpExpiryMinutes,
      );
    }

    return OtpSendResult(
      expiresAt: expiresAt,
      resendAfterSeconds: kResendCooldownSeconds,
      debugCode: (kDebugMode && _transport is DebugConsoleOtpTransport) ? code : null,
    );
  }

  // user er 6-digit OTP check kore (single-use + expiry + max 5 attempts check)
  ////
  // OTP expiry (5 min), max 5 attempts ar salted SHA-256 hash match check kore verify kore
  //
  Future<void> verifyOtp({
    required String email,
    required String code,
    String? uid,
    String purpose = 'registration',
  }) async {
    final cleanEmail = _norm(email);
    final key = _docKey(cleanEmail, purpose);
    final cleaned = code.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(cleaned)) {
      throw OtpException('Please enter the 6-digit verification code.');
    }

    final record = await _storage.read(key);
    if (record == null) {
      throw OtpException('No verification code found. Request a new code.');
    }
    if (record.verified) {
      throw OtpException('This code was already used. Request a new code.');
    }
    if (record.attempts >= kMaxAttempts) {
      throw OtpException('Too many incorrect attempts. Request a new code.');
    }
    if (_clock().isAfter(record.expiresAt)) {
      throw OtpException('This code has expired. Please request a new code.');
    }

    if (_hash(cleanEmail, purpose, cleaned, record.salt) != record.codeHash) {
      final next = record.attempts + 1;
      await _storage.incrementAttempts(key, next);
      final left = kMaxAttempts - next;
      throw OtpException(
        left > 0
            ? 'Incorrect code. $left attempt${left == 1 ? '' : 's'} remaining.'
            : 'Too many incorrect attempts. Request a new code.',
      );
    }

    await _storage.markVerified(key, uid: uid);
  }
}

final EmailOtpService emailOtpService = EmailOtpService();
