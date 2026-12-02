////
// [payment_service.dart] consultation payment checkout (2.5% platform fee, account masking, txn ID), automatic refund ar Firestore `payments/{id}` sync
//
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/payment_models.dart';
import 'auth_service.dart' show kUseDemoMode;

class PaymentException implements Exception {
  final String message;
  PaymentException(this.message);
  @override
  String toString() => message;
}

// bKash, Nagad, Rocket, Card payment + auto refund manage kore
class PaymentService {
  static const double kPlatformFeeRate = 0.025; // 2.5% booking service fee

  final FirebaseFirestore? _firestoreOverride;
  final bool persistToFirestore;
  final Duration simulatedLatency;
  final DateTime Function() _clock;
  final Map<String, PaymentRecord> _byAppointmentId = {};
  final Random _random = Random.secure();

  PaymentService({
    FirebaseFirestore? firestore,
    bool? persistToFirestore,
    this.simulatedLatency = const Duration(milliseconds: 800),
    DateTime Function()? clock,
  })  : _firestoreOverride = firestore,
        persistToFirestore = persistToFirestore ?? !kUseDemoMode,
        _clock = clock ?? DateTime.now;

  FirebaseFirestore get _db => _firestoreOverride ?? FirebaseFirestore.instance;

  double calculatePlatformFee(double fee) => (fee * kPlatformFeeRate).roundToDouble();

  PaymentRecord? paymentForAppointment(String apptId) => _byAppointmentId[apptId];

  List<PaymentRecord> paymentsForPatient(String patientId) {
    final list = _byAppointmentId.values.where((p) => p.patientId == patientId).toList()
      ..sort((a, b) => b.paidAt.compareTo(a.paidAt));
    return List.unmodifiable(list);
  }

  List<PaymentRecord> paymentsForDoctor(String doctorId) {
    final list = _byAppointmentId.values.where((p) => p.doctorId == doctorId).toList()
      ..sort((a, b) => b.paidAt.compareTo(a.paidAt));
    return List.unmodifiable(list);
  }

  // doctor er total paid income (refunded gula bad diye)
  double totalEarningsForDoctor(String doctorId) {
    return _byAppointmentId.values
        .where((p) => p.doctorId == doctorId && p.status == PaymentStatus.paid)
        .fold<double>(0.0, (sum, p) => sum + p.consultationFee);
  }

  String _txnId(PaymentMethod m) {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final code = List.generate(8, (_) => chars[_random.nextInt(chars.length)]).join();
    final p = switch (m) {
      PaymentMethod.bkash => 'BKS',
      PaymentMethod.nagad => 'NGD',
      PaymentMethod.rocket => 'RKT',
      PaymentMethod.visa => 'VSA',
      PaymentMethod.mastercard => 'MTC',
      PaymentMethod.card => 'CRD',
    };
    return 'HBK-$p-$code';
  }

  // privacy er jonno phone/card er majhkhaner digit mask kore (jemon 017****5678 ba **** 4242)
  String _mask(PaymentMethod m, String raw) {
    final clean = raw.replaceAll(RegExp(r'[\s-]'), '');
    if (clean.length < 4) return '••••';
    final last4 = clean.substring(clean.length - 4);
    return (m.isMobileWallet && clean.length >= 7)
        ? '${clean.substring(0, 3)}****$last4'
        : '•••• •••• •••• $last4';
  }

  // payment process kore receipt return kore (live mode e Firestore `payments` e save hoy)
  ////
  // sandbox checkout run kore — 2.5% platform fee jog kore, HB-XX txn ID banay ar Firestore `payments/{id}` e save kore
  //
  Future<PaymentRecord> processPayment({
    required String appointmentId,
    required String patientId,
    required String patientName,
    required String doctorId,
    required String doctorName,
    required double consultationFee,
    required PaymentMethod method,
    required String accountInput,
  }) async {
    if (consultationFee < 0) throw PaymentException('Invalid consultation fee.');
    if (simulatedLatency > Duration.zero) await Future<void>.delayed(simulatedLatency);

    final now = _clock();
    final platformFee = calculatePlatformFee(consultationFee);
    final docId = 'pay_${appointmentId}_${now.millisecondsSinceEpoch}';

    final record = PaymentRecord(
      id: docId,
      appointmentId: appointmentId,
      patientId: patientId,
      patientName: patientName,
      doctorId: doctorId,
      doctorName: doctorName,
      consultationFee: consultationFee,
      platformFee: platformFee,
      totalAmount: consultationFee + platformFee,
      method: method,
      accountMasked: _mask(method, accountInput),
      transactionId: _txnId(method),
      status: PaymentStatus.paid,
      paidAt: now,
    );
    _byAppointmentId[appointmentId] = record;

    if (persistToFirestore) {
      try {
        await _db.collection('payments').doc(docId).set(record.toFirestore());
      } catch (e) {
        debugPrint('Payment Firestore write failed: $e');
      }
    }
    return record;
  }

  // temp checkout ref ke final Appointment ID er sathe bind kore
  // booking confirm howar por temp pending ref replace kore real appointmentId bind kore
  Future<void> bindAppointmentId(String tempRef, String realApptId) async {
    final record = _byAppointmentId.remove(tempRef);
    if (record == null) return;
    _byAppointmentId[realApptId] = record.copyWith(appointmentId: realApptId);

    if (persistToFirestore) {
      try {
        await _db.collection('payments').doc(record.id).update({
          'appointmentId': realApptId,
        });
      } catch (_) {}
    }
  }

  // appointment cancel ba doctor reject korle automatic refund mark kore
  Future<PaymentRecord?> refundForAppointment(
    String appointmentId, {
    required String reason,
  }) async {
    final existing = _byAppointmentId[appointmentId];
    if (existing == null || existing.status != PaymentStatus.paid) return null;

    final now = _clock();
    final updated = existing.copyWith(
      status: PaymentStatus.refunded,
      refundedAt: now,
      refundReason: reason.trim(),
    );
    _byAppointmentId[appointmentId] = updated;

    if (persistToFirestore) {
      try {
        await _db.collection('payments').doc(existing.id).update({
          'status': PaymentStatus.refunded.name,
          'refundedAt': Timestamp.fromDate(now),
          'refundReason': updated.refundReason,
        });
      } catch (_) {}
    }
    return updated;
  }

  // Firestore theke user/doctor er ager payments load kore
  Future<void> loadPaymentsForUser({
    required String userId,
    required bool isDoctor,
  }) async {
    if (!persistToFirestore) return;
    try {
      final snap = await _db
          .collection('payments')
          .where(isDoctor ? 'doctorId' : 'patientId', isEqualTo: userId)
          .get();
      for (final doc in snap.docs) {
        final rec = PaymentRecord.fromFirestore(doc.id, doc.data());
        _byAppointmentId[rec.appointmentId] = rec;
      }
    } catch (e) {
      debugPrint('Could not load payments: $e');
    }
  }
}

final PaymentService paymentService = PaymentService();
