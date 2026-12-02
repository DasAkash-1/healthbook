////
// [payment_history_screen.dart] patient ar doctor duijoner jonnoi payment receipt ar refund history screen (total spend / earnings summary soho)
//
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/payment_models.dart';
import '../services/payment_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_ui.dart';

// Unified Cobalt + Mist + Liquid Glass payment receipts & doctor earnings screen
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
    final paidCount = list.where((r) => r.status == PaymentStatus.paid).length;
    final refundCount = list.where((r) => r.status == PaymentStatus.refunded).length;
    final total = widget.isDoctor
        ? paymentService.totalEarningsForDoctor(widget.userId)
        : list
            .where((r) => r.status == PaymentStatus.paid)
            .fold<double>(0.0, (s, r) => s + r.totalAmount);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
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
                        style: AppTheme.display(fontSize: 19, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 42),
                  ],
                ),
              ),

              // Cobalt Blue hero banner with frosted Liquid Glass Paid / Refunded chips
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(26),
                    boxShadow: [
                      BoxShadow(
                        color: kPrimaryBlue.withValues(alpha: 0.20),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(26),
                    child: Container(
                      width: double.infinity,
                      decoration: const BoxDecoration(gradient: AppTheme.electricBlueGradient),
                      child: Stack(
                        children: [
                          Positioned(
                            right: -28,
                            top: -32,
                            child: Container(
                              width: 140,
                              height: 140,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withValues(alpha: 0.14),
                              ),
                            ),
                          ),
                          Positioned(
                            left: -24,
                            bottom: -44,
                            child: Container(
                              width: 110,
                              height: 110,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withValues(alpha: 0.08),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.isDoctor ? 'Total Settled Earnings' : 'Total Healthcare Spend',
                                  style: TextStyle(color: Colors.white.withValues(alpha: 0.88), fontSize: 13, fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  formatBdt(total),
                                  style: AppTheme.display(color: Colors.white, fontSize: 33, fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    _heroChip(dotColor: kMint, label: '$paidCount Paid'),
                                    if (refundCount > 0)
                                      _heroChip(dotColor: kPeach, label: '$refundCount Refunded'),
                                    _heroChip(
                                      dotColor: kSky,
                                      label: '${list.length} Total',
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator(color: kPrimaryBlue))
                    : RefreshIndicator(
                        color: kPrimaryBlue,
                        onRefresh: _sync,
                        child: list.isEmpty
                            ? const EmptyStateBox(
                                icon: CupertinoIcons.creditcard,
                                title: 'No payments yet',
                                subtitle: 'Completed appointment receipts will appear here.',
                                accentColor: kPrimaryBlue,
                              )
                            : ListView.separated(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.fromLTRB(20, 2, 20, 26),
                                itemCount: list.length,
                                separatorBuilder: (_, _) => const SizedBox(height: 12),
                                itemBuilder: (_, i) => _receiptCard(list[i]),
                              ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _heroChip({required Color dotColor, required String label}) => GlassSurface.tinted(
        tintColor: kPrimaryBlue,
        onDark: true,
        borderRadius: 16,
        blur: 12,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 7, height: 7, decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
          ],
        ),
      );

  // ekta payment/refund receipt card — status pill, txn ID, method ar refund reason dekhay
  Widget _receiptCard(PaymentRecord r) {
    final isPaid = r.status == PaymentStatus.paid;
    final isRefunded = r.status == PaymentStatus.refunded;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: kBorder.withValues(alpha: 0.9)),
        boxShadow: [
          BoxShadow(
            color: kInkBlack.withValues(alpha: 0.035),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (r.method.logoAsset != null) ...[
                Container(
                  width: 44,
                  height: 38,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: kWarmCanvas,
                    borderRadius: BorderRadius.circular(12),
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
                      style: AppTheme.display(fontWeight: FontWeight.w700, fontSize: 15.5),
                    ),
                    Text(
                      '${r.method.label} • ${r.accountMasked}',
                      style: const TextStyle(fontSize: 12, color: kTextMuted),
                    ),
                  ],
                ),
              ),
              StatusPill(
                label: isPaid ? 'Paid' : (isRefunded ? 'Refunded' : 'Pending'),
                bg: isPaid ? kMintSoft : (isRefunded ? kPeachSoft : kSkySoft),
                fg: isPaid ? kMintText : (isRefunded ? kPeachText : kSkyText),
              ),
            ],
          ),
          const SizedBox(height: 12),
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
                style: AppTheme.display(
                  color: isPaid ? kPrimaryBlue : kTextDark,
                  fontWeight: FontWeight.w700,
                  fontSize: 16.5,
                ),
              ),
            ],
          ),
          if (isRefunded && r.refundReason.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: kPeachSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(CupertinoIcons.arrow_uturn_left_circle_fill, size: 14, color: kPeachText),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'Refund: ${r.refundReason}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kPeachInk, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
