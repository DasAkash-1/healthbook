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
  final String email;
  final String purpose;
  final String salt;
  final String codeHash;
  final int attempts;
  final bool verified;
  final DateTime sentAt;
  final DateTime expiresAt;

  const OtpRecord({
    required this.email,
    required this.purpose,
    required this.salt,
    required this.codeHash,
    required this.attempts,
    required this.verified,
    required this.sentAt,
    required this.expiresAt,
  });

  OtpRecord copyWith({int? attempts, bool? verified}) => OtpRecord(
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

// OTP store korar interface (demo/test e memory, live e Firestore)
abstract class OtpStorage {
  Future<OtpRecord?> read(String emailKey);
  Future<void> write(OtpRecord record);
  Future<void> incrementAttempts(String emailKey, int newAttempts);
  Future<void> markVerified(String emailKey, {String? uid});
}

class InMemoryOtpStorage implements OtpStorage {
  final Map<String, OtpRecord> _records = {};

  @override
  Future<OtpRecord?> read(String emailKey) async => _records[emailKey];

  @override
  Future<void> write(OtpRecord record) async => _records[record.email] = record;

  @override
  Future<void> incrementAttempts(String emailKey, int newAttempts) async {
    final cur = _records[emailKey];
    if (cur != null) _records[emailKey] = cur.copyWith(attempts: newAttempts);
  }

  @override
  Future<void> markVerified(String emailKey, {String? uid}) async {
    final cur = _records[emailKey];
    if (cur != null) _records[emailKey] = cur.copyWith(verified: true);
  }
}

class FirestoreOtpStorage implements OtpStorage {
  final FirebaseFirestore? _firestoreOverride;
  final InMemoryOtpStorage _fallback = InMemoryOtpStorage();

  FirestoreOtpStorage({FirebaseFirestore? firestore})
      : _firestoreOverride = firestore;

  FirebaseFirestore get _db => _firestoreOverride ?? FirebaseFirestore.instance;

  @override
  Future<OtpRecord?> read(String emailKey) async {
    try {
      final snap = await _db.collection('email_otps').doc(emailKey).get();
      final d = snap.data();
      if (!snap.exists || d == null) return _fallback.read(emailKey);
      return OtpRecord(
        email: emailKey,
        purpose: d['purpose'] as String? ?? 'registration',
        salt: d['salt'] as String? ?? '',
        codeHash: d['codeHash'] as String? ?? '',
        attempts: (d['attempts'] as num?)?.toInt() ?? 0,
        verified: d['verified'] == true,
        sentAt: (d['sentAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
        expiresAt: (d['expiresAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      );
    } catch (_) {
      return _fallback.read(emailKey);
    }
  }

  @override
  Future<void> write(OtpRecord record) async {
    await _fallback.write(record);
    try {
      await _db.collection('email_otps').doc(record.email).set({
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
  Future<void> incrementAttempts(String emailKey, int newAttempts) async {
    await _fallback.incrementAttempts(emailKey, newAttempts);
    try {
      await _db.collection('email_otps').doc(emailKey).update({
        'attempts': newAttempts,
      });
    } catch (_) {}
  }

  @override
  Future<void> markVerified(String emailKey, {String? uid}) async {
    await _fallback.markVerified(emailKey, uid: uid);
    try {
      final batch = _db.batch();
      batch.set(
        _db.collection('email_otps').doc(emailKey),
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

abstract class OtpEmailTransport {
  Future<void> sendOtpEmail({
    required String toEmail,
    required String recipientName,
    required String code,
    required int expiryMinutes,
  });
}

// EmailJS REST API diye free plan ei real OTP email pathabe (200 emails/month free)
class EmailJsOtpTransport implements OtpEmailTransport {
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

  @override
  Future<void> sendOtpEmail({
    required String toEmail,
    required String recipientName,
    required String code,
    required int expiryMinutes,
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
        },
      }),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw OtpException('Could not send verification email (${res.statusCode}).');
    }
  }
}

class DebugConsoleOtpTransport implements OtpEmailTransport {
  @override
  Future<void> sendOtpEmail({
    required String toEmail,
    required String recipientName,
    required String code,
    required int expiryMinutes,
  }) async {
    debugPrint('HEALTHBOOK OTP -> $toEmail : $code (valid $expiryMinutes min)');
  }
}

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

  static OtpEmailTransport _defaultTransport() {
    // EmailJS account khule ei 3 ta ID boshaile live email jabe
    final emailJs = EmailJsOtpTransport(
      serviceId: 'YOUR_EMAILJS_SERVICE_ID',
      templateId: 'YOUR_EMAILJS_TEMPLATE_ID',
      publicKey: 'YOUR_EMAILJS_PUBLIC_KEY',
    );
    return emailJs.isConfigured ? emailJs : DebugConsoleOtpTransport();
  }

  String _norm(String email) => email.trim().toLowerCase();
  String _newCode() => (100000 + _random.nextInt(900000)).toString();
  String _newSalt() =>
      base64UrlEncode(List<int>.generate(16, (_) => _random.nextInt(256)));
  String _hash(String email, String code, String salt) =>
      sha256.convert(utf8.encode('${_norm(email)}:$salt:$code')).toString();

  // 6-digit OTP generate kore SHA-256 hash save kore ar email pathay
  Future<OtpSendResult> sendOtp({
    required String email,
    String recipientName = '',
    String purpose = 'registration',
  }) async {
    final key = _norm(email);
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
      email: key,
      purpose: purpose,
      salt: salt,
      codeHash: _hash(key, code, salt),
      attempts: 0,
      verified: false,
      sentAt: now,
      expiresAt: expiresAt,
    ));

    await _transport.sendOtpEmail(
      toEmail: key,
      recipientName: recipientName,
      code: code,
      expiryMinutes: kOtpExpiryMinutes,
    );

    return OtpSendResult(
      expiresAt: expiresAt,
      resendAfterSeconds: kResendCooldownSeconds,
      debugCode: (kDebugMode && _transport is DebugConsoleOtpTransport) ? code : null,
    );
  }

  // user er 6-digit OTP check kore (expiry + max 5 attempts check kore)
  Future<void> verifyOtp({
    required String email,
    required String code,
    String? uid,
  }) async {
    final key = _norm(email);
    final cleaned = code.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(cleaned)) {
      throw OtpException('Please enter the 6-digit verification code.');
    }

    final record = await _storage.read(key);
    if (record == null) {
      throw OtpException('No verification code found. Request a new code.');
    }
    if (record.attempts >= kMaxAttempts) {
      throw OtpException('Too many incorrect attempts. Request a new code.');
    }
    if (_clock().isAfter(record.expiresAt)) {
      throw OtpException('This code has expired. Please request a new code.');
    }

    if (_hash(key, cleaned, record.salt) != record.codeHash) {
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
