import 'package:flutter_test/flutter_test.dart';
import 'package:healthbook_test/models/payment_models.dart';
import 'package:healthbook_test/services/payment_service.dart';

void main() {
  group('PaymentService', () {
    late DateTime now;
    late PaymentService service;

    setUp(() {
      now = DateTime(2026, 11, 30, 11, 0);
      service = PaymentService(
        persistToFirestore: false,
        simulatedLatency: Duration.zero,
        clock: () => now,
      );
    });

    test('calculates 2.5% fee and records bKash payment', () async {
      final rec = await service.processPayment(
        appointmentId: 'tmp-1',
        patientId: 'p1',
        patientName: 'Akash',
        doctorId: 'd1',
        doctorName: 'Dr. Sarah Ahmed',
        consultationFee: 800,
        method: PaymentMethod.bkash,
        accountInput: '01712345678',
      );

      expect(rec.platformFee, 20.0);
      expect(rec.totalAmount, 820.0);
      expect(rec.status, PaymentStatus.paid);
      expect(rec.accountMasked, '017****5678');
      expect(rec.transactionId, startsWith('HBK-BKS-'));
      expect(service.totalEarningsForDoctor('d1'), 800.0);
    });

    test('binds temporary ref to final appointment ID and refunds cleanly', () async {
      await service.processPayment(
        appointmentId: 'tmp-9',
        patientId: 'p1',
        patientName: 'Akash',
        doctorId: 'd1',
        doctorName: 'Dr. Sarah Ahmed',
        consultationFee: 1000,
        method: PaymentMethod.card,
        accountInput: '4242424242424242',
      );

      await service.bindAppointmentId('tmp-9', 'appt-1');
      expect(service.paymentForAppointment('appt-1')?.accountMasked, '•••• •••• •••• 4242');

      final refunded = await service.refundForAppointment('appt-1', reason: 'Cancelled');
      expect(refunded?.status, PaymentStatus.refunded);
      expect(service.totalEarningsForDoctor('d1'), 0.0);
    });
  });
}
