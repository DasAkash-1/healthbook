import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/payment_models.dart';
import '../services/payment_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_ui.dart';

// Dark Indigo - White payment receipts & doctor earnings screen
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
      body: Column(
        children: [
          Container(
            padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 10, 20, 24),
            decoration: const BoxDecoration(
              gradient: AppTheme.indigoHeader,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IosCircleButton(
                      icon: CupertinoIcons.chevron_back,
                      bgColor: Colors.white.withValues(alpha: 0.14),
                      borderColor: Colors.white.withValues(alpha: 0.2),
                      iconColor: Colors.white,
                      size: 38,
                      onTap: () => Navigator.pop(context),
                    ),
                    Expanded(
                      child: Text(
                        widget.isDoctor ? 'Earnings & Payouts' : 'Payment Receipts',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(width: 38),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  widget.isDoctor ? 'Total Settled Earnings' : 'Total Healthcare Spend',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 13),
                ),
                const SizedBox(height: 4),
                Text(
                  formatBdt(total),
                  style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900),
                ),
                Text(
                  '${list.length} transaction${list.length == 1 ? '' : 's'}',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 12.5),
                ),
              ],
            ),
          ),

          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _sync,
                    child: list.isEmpty
                        ? const EmptyStateBox(
                            icon: CupertinoIcons.creditcard,
                            title: 'No payments yet',
                            subtitle: 'Completed appointment receipts will appear here.',
                            accentColor: kIndigoDark,
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(20),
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
                                          Expanded(
                                            child: Text(
                                              widget.isDoctor ? r.patientName : r.doctorName,
                                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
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
                                      const SizedBox(height: 4),
                                      Text(
                                        '${r.method.label} • ${r.accountMasked} • ${r.transactionId}',
                                        style: const TextStyle(fontSize: 12.5, color: kTextMuted),
                                      ),
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          Text(formatDateTime(r.paidAt),
                                              style: const TextStyle(fontSize: 12.5, color: kTextSub)),
                                          const Spacer(),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                                            decoration: BoxDecoration(
                                              color: kIndigoDark,
                                              borderRadius: BorderRadius.circular(14),
                                            ),
                                            child: Text(
                                              formatBdt(widget.isDoctor ? r.consultationFee : r.totalAmount),
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (r.status == PaymentStatus.refunded && r.refundReason.isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text('Refund: ${r.refundReason}',
                                            style: const TextStyle(fontSize: 12.5, color: kOrange)),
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
    );
  }
}
