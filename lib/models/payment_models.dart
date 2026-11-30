import 'package:cloud_firestore/cloud_firestore.dart';

// supported payment methods (BD mobile wallets + card)
enum PaymentMethod { bkash, nagad, rocket, card }

enum PaymentStatus { pending, paid, failed, refunded }

extension PaymentMethodX on PaymentMethod {
  String get label => switch (this) {
        PaymentMethod.bkash => 'bKash',
        PaymentMethod.nagad => 'Nagad',
        PaymentMethod.rocket => 'Rocket',
        PaymentMethod.card => 'Debit / Credit Card',
      };

  bool get isMobileWallet => this != PaymentMethod.card;
}

// ekta appointment payment receipt (Firestore `payments/{id}` te save hoy)
class PaymentRecord {
  final String id;
  final String appointmentId;
  final String patientId;
  final String patientName;
  final String doctorId;
  final String doctorName;
  final double consultationFee;
  final double platformFee;
  final double totalAmount;
  final PaymentMethod method;
  final String accountMasked;
  final String transactionId;
  final PaymentStatus status;
  final DateTime paidAt;
  final DateTime? refundedAt;
  final String refundReason;

  const PaymentRecord({
    required this.id,
    required this.appointmentId,
    required this.patientId,
    required this.patientName,
    required this.doctorId,
    required this.doctorName,
    required this.consultationFee,
    required this.platformFee,
    required this.totalAmount,
    required this.method,
    required this.accountMasked,
    required this.transactionId,
    required this.status,
    required this.paidAt,
    this.refundedAt,
    this.refundReason = '',
  });

  PaymentRecord copyWith({
    String? appointmentId,
    PaymentStatus? status,
    DateTime? refundedAt,
    String? refundReason,
  }) {
    return PaymentRecord(
      id: id,
      appointmentId: appointmentId ?? this.appointmentId,
      patientId: patientId,
      patientName: patientName,
      doctorId: doctorId,
      doctorName: doctorName,
      consultationFee: consultationFee,
      platformFee: platformFee,
      totalAmount: totalAmount,
      method: method,
      accountMasked: accountMasked,
      transactionId: transactionId,
      status: status ?? this.status,
      paidAt: paidAt,
      refundedAt: refundedAt ?? this.refundedAt,
      refundReason: refundReason ?? this.refundReason,
    );
  }

  Map<String, dynamic> toFirestore() => {
        'appointmentId': appointmentId,
        'patientId': patientId,
        'patientName': patientName,
        'doctorId': doctorId,
        'doctorName': doctorName,
        'consultationFee': consultationFee,
        'platformFee': platformFee,
        'totalAmount': totalAmount,
        'method': method.name,
        'accountMasked': accountMasked,
        'transactionId': transactionId,
        'status': status.name,
        'paidAt': Timestamp.fromDate(paidAt),
        if (refundedAt != null) 'refundedAt': Timestamp.fromDate(refundedAt!),
        'refundReason': refundReason,
      };

  factory PaymentRecord.fromFirestore(String id, Map<String, dynamic> data) {
    return PaymentRecord(
      id: id,
      appointmentId: data['appointmentId'] as String? ?? '',
      patientId: data['patientId'] as String? ?? '',
      patientName: data['patientName'] as String? ?? '',
      doctorId: data['doctorId'] as String? ?? '',
      doctorName: data['doctorName'] as String? ?? '',
      consultationFee: (data['consultationFee'] as num?)?.toDouble() ?? 0,
      platformFee: (data['platformFee'] as num?)?.toDouble() ?? 0,
      totalAmount: (data['totalAmount'] as num?)?.toDouble() ?? 0,
      method: PaymentMethod.values.firstWhere(
        (m) => m.name == data['method'],
        orElse: () => PaymentMethod.bkash,
      ),
      accountMasked: data['accountMasked'] as String? ?? '',
      transactionId: data['transactionId'] as String? ?? '',
      status: PaymentStatus.values.firstWhere(
        (s) => s.name == data['status'],
        orElse: () => PaymentStatus.paid,
      ),
      paidAt: (data['paidAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      refundedAt: (data['refundedAt'] as Timestamp?)?.toDate(),
      refundReason: data['refundReason'] as String? ?? '',
    );
  }
}
