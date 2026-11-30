import 'package:flutter_test/flutter_test.dart';
import 'package:healthbook_test/services/email_otp_service.dart';

class _MockOtpTransport implements OtpEmailTransport {
  String? lastEmail;
  String? lastCode;
  int sendCount = 0;

  @override
  Future<void> sendOtpEmail({
    required String toEmail,
    required String recipientName,
    required String code,
    required int expiryMinutes,
  }) async {
    lastEmail = toEmail;
    lastCode = code;
    sendCount++;
  }
}

void main() {
  group('EmailOtpService', () {
    late DateTime now;
    late InMemoryOtpStorage storage;
    late _MockOtpTransport transport;
    late EmailOtpService service;

    setUp(() {
      now = DateTime(2026, 11, 30, 10, 0);
      storage = InMemoryOtpStorage();
      transport = _MockOtpTransport();
      service = EmailOtpService(
        storage: storage,
        transport: transport,
        clock: () => now,
      );
    });

    test('sends 6-digit OTP and verifies hash cleanly', () async {
      await service.sendOtp(email: 'Akash@Example.com', recipientName: 'Akash');

      expect(transport.sendCount, 1);
      expect(transport.lastEmail, 'akash@example.com');
      expect(transport.lastCode, matches(RegExp(r'^\d{6}$')));

      await service.verifyOtp(email: 'akash@example.com', code: transport.lastCode!);

      final rec = await storage.read('akash@example.com');
      expect(rec?.verified, isTrue);
      expect(rec?.codeHash, isNot(transport.lastCode));
    });

    test('enforces 60-second resend cooldown', () async {
      await service.sendOtp(email: 'user@example.com');
      now = now.add(const Duration(seconds: 20));

      await expectLater(
        service.sendOtp(email: 'user@example.com'),
        throwsA(isA<OtpException>()),
      );

      now = now.add(const Duration(seconds: 41));
      await service.sendOtp(email: 'user@example.com');
      expect(transport.sendCount, 2);
    });

    test('rejects expired OTP codes after 5 minutes', () async {
      await service.sendOtp(email: 'user@example.com');
      final code = transport.lastCode!;
      now = now.add(const Duration(minutes: 6));

      await expectLater(
        service.verifyOtp(email: 'user@example.com', code: code),
        throwsA(isA<OtpException>().having((e) => e.message, 'message', contains('expired'))),
      );
    });

    test('locks out after 5 wrong attempts', () async {
      await service.sendOtp(email: 'user@example.com');
      final realCode = transport.lastCode!;
      final wrongCode = realCode == '000000' ? '111111' : '000000';

      for (var i = 0; i < 5; i++) {
        await expectLater(
          service.verifyOtp(email: 'user@example.com', code: wrongCode),
          throwsA(isA<OtpException>()),
        );
      }

      await expectLater(
        service.verifyOtp(email: 'user@example.com', code: realCode),
        throwsA(isA<OtpException>().having((e) => e.message, 'message', contains('Too many'))),
      );
    });
  });
}
