import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/payment_models.dart';
import '../services/payment_service.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_ui.dart';

// Orange-White payment receipts & doctor earnings screen (shows real brand logos)
class PaymentHistoryScreen extends StatefulWidget {
  final String userId;
  final bool isDoctor;

  const PaymentHistoryScreen({
    super.key,
    required this.userId,
    required this.isDoctor,
  });

  @override
  State<PaymentHistoryScreen> createState() => _PaymentHistoryScreenState();
}

class _PaymentHistoryScreenState extends State<PaymentHistoryScreen> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  Future<void> _sync() async {
    await paymentService.loadPaymentsForUser(userId: widget.userId, isDoctor: widget.isDoctor);
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.isDoctor
        ? paymentService.paymentsForDoctor(widget.userId)
        : paymentService.paymentsForPatient(widget.userId);
    final total = widget.isDoctor
        ? paymentService.totalEarningsForDoctor(widget.userId)
        : list
            .where((r) => r.status == PaymentStatus.paid)
            .fold<double>(0.0, (s, r) => s + r.totalAmount);

    return Scaffold(
      backgroundColor: kWarmCanvas,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
              child: Row(
                children: [
                  IosCircleButton(
                    icon: CupertinoIcons.chevron_back,
                    onTap: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: Text(
                      widget.isDoctor ? 'Earnings & Payouts' : 'Payment Receipts',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800, color: kTextDark),
                    ),
                  ),
                  const SizedBox(width: 42),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: kOrange,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.isDoctor ? 'Total Settled Earnings' : 'Total Healthcare Spend',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatBdt(total),
                      style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900),
                    ),
                    Text(
                      '${list.length} transaction${list.length == 1 ? '' : 's'}',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ),

            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator(color: kOrange))
                  : RefreshIndicator(
                      onRefresh: _sync,
                      child: list.isEmpty
                          ? const EmptyStateBox(
                              icon: CupertinoIcons.creditcard,
                              title: 'No payments yet',
                              subtitle: 'Completed appointment receipts will appear here.',
                              accentColor: kOrange,
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                              itemCount: list.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 12),
                              itemBuilder: (_, i) {
                                final r = list[i];
                                return Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            if (r.method.logoAsset != null) ...[
                                              Container(
                                                width: 42,
                                                height: 36,
                                                padding: const EdgeInsets.all(5),
                                                decoration: BoxDecoration(
                                                  color: kWarmCanvas,
                                                  borderRadius: BorderRadius.circular(10),
                                                  border: Border.all(color: kBorder),
                                                ),
                                                child: Image.asset(r.method.logoAsset!, fit: BoxFit.contain),
                                              ),
                                              const SizedBox(width: 12),
                                            ],
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    widget.isDoctor ? r.patientName : r.doctorName,
                                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                                                  ),
                                                  Text(
                                                    '${r.method.label} • ${r.accountMasked}',
                                                    style: const TextStyle(fontSize: 12, color: kTextMuted),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            StatusPill(
                                              label: r.status == PaymentStatus.paid
                                                  ? 'Paid'
                                                  : (r.status == PaymentStatus.refunded ? 'Refunded' : 'Pending'),
                                              bg: r.status == PaymentStatus.paid ? kBgSuccess : kOrangeSoft,
                                              fg: r.status == PaymentStatus.paid ? kTextSuccess : kOrange,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                '${r.transactionId} • ${formatDateTime(r.paidAt)}',
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(fontSize: 12, color: kTextSub),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              formatBdt(widget.isDoctor ? r.consultationFee : r.totalAmount),
                                              style: const TextStyle(
                                                color: kTextDark,
                                                fontWeight: FontWeight.w900,
                                                fontSize: 15.5,
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (r.status == PaymentStatus.refunded && r.refundReason.isNotEmpty) ...[
                                          const SizedBox(height: 6),
                                          Text(
                                            'Refund: ${r.refundReason}',
                                            style: const TextStyle(fontSize: 12.5, color: kOrange),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
