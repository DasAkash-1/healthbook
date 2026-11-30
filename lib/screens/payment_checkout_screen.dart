import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/app_models.dart';
import '../models/payment_models.dart';
import '../services/payment_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../utils/validators.dart';
import '../widgets/app_ui.dart';

// Dark Indigo - White Payment Checkout (bKash / Nagad / Rocket / Card)
class PaymentCheckoutScreen extends StatefulWidget {
  final Doctor doctor;
  final DateTime slotStart;
  final String visitType;
  final double consultationFee;
  final String patientId;
  final String patientName;
  final String appointmentRef;

  const PaymentCheckoutScreen({
    super.key,
    required this.doctor,
    required this.slotStart,
    required this.visitType,
    required this.consultationFee,
    required this.patientId,
    required this.patientName,
    required this.appointmentRef,
  });

  @override
  State<PaymentCheckoutScreen> createState() => _PaymentCheckoutScreenState();
}

class _PaymentCheckoutScreenState extends State<PaymentCheckoutScreen> {
  final _formKey = GlobalKey<FormState>();
  final _walletCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  final _cardCtrl = TextEditingController();
  final _holderCtrl = TextEditingController();
  final _expCtrl = TextEditingController();
  final _cvvCtrl = TextEditingController();

  PaymentMethod _method = PaymentMethod.bkash;
  bool _processing = false;
  PaymentRecord? _receipt;

  double get _platformFee => paymentService.calculatePlatformFee(widget.consultationFee);
  double get _total => widget.consultationFee + _platformFee;

  @override
  void initState() {
    super.initState();
    _holderCtrl.text = widget.patientName;
  }

  @override
  void dispose() {
    _walletCtrl.dispose();
    _pinCtrl.dispose();
    _cardCtrl.dispose();
    _holderCtrl.dispose();
    _expCtrl.dispose();
    _cvvCtrl.dispose();
    super.dispose();
  }

  Color _brandColor(PaymentMethod m) => switch (m) {
        PaymentMethod.bkash => kBkashPink,
        PaymentMethod.nagad => kNagadOrange,
        PaymentMethod.rocket => kRocketPurple,
        PaymentMethod.card => kIndigoDark,
      };

  Future<void> _pay() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _processing = true);
    try {
      final rec = await paymentService.processPayment(
        appointmentId: widget.appointmentRef,
        patientId: widget.patientId,
        patientName: widget.patientName,
        doctorId: widget.doctor.id,
        doctorName: widget.doctor.name,
        consultationFee: widget.consultationFee,
        method: _method,
        accountInput: _method.isMobileWallet ? _walletCtrl.text : _cardCtrl.text,
      );
      if (mounted) setState(() => _receipt = rec);
    } on PaymentException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_receipt != null) return _ReceiptView(receipt: _receipt!, doctor: widget.doctor, slot: widget.slotStart);

    return Scaffold(
      body: Column(
        children: [
          Container(
            padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 10, 20, 22),
            decoration: const BoxDecoration(
              gradient: AppTheme.indigoHeader,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            child: Column(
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
                    const Expanded(
                      child: Text(
                        'Checkout',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(width: 38),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    ProfileAvatar(name: widget.doctor.name, photoPath: widget.doctor.profilePhotoPath, radius: 26),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.doctor.name,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                          Text(
                            '${formatDay(widget.slotStart)} • ${formatSlot(widget.slotStart)}',
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                    StatusPill(label: formatBdt(_total), bg: Colors.white, fg: kIndigoDark),
                  ],
                ),
              ],
            ),
          ),

          Expanded(
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const Text('Payment Method', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  GridView.count(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 2.5,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    children: PaymentMethod.values.map((m) {
                      final sel = _method == m;
                      final c = _brandColor(m);
                      return InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => setState(() => _method = m),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: kCard,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: sel ? c : kBorder, width: sel ? 1.8 : 1),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                m.isMobileWallet ? CupertinoIcons.device_phone_portrait : CupertinoIcons.creditcard_fill,
                                color: c,
                                size: 19,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  m == PaymentMethod.card ? 'Card' : m.label,
                                  style: TextStyle(fontWeight: FontWeight.w700, color: sel ? c : kTextDark),
                                ),
                              ),
                              if (sel) Icon(CupertinoIcons.checkmark_circle_fill, color: c, size: 17),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),

                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_method.isMobileWallet) ...[
                            TextFormField(
                              controller: _walletCtrl,
                              keyboardType: TextInputType.phone,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(11),
                              ],
                              decoration: InputDecoration(
                                labelText: '${_method.label} Mobile Number',
                                hintText: '017XXXXXXXX',
                                prefixIcon: const Icon(CupertinoIcons.phone, size: 19),
                              ),
                              validator: Validators.bdWalletNumber,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _pinCtrl,
                              obscureText: true,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(5),
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Sandbox PIN',
                                hintText: 'Any 4–5 digits for lab demo',
                                prefixIcon: Icon(CupertinoIcons.lock, size: 19),
                              ),
                              validator: (v) => (v ?? '').trim().length < 4 ? 'Enter 4–5 digit PIN' : null,
                            ),
                          ] else ...[
                            TextFormField(
                              controller: _holderCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Cardholder Name',
                                prefixIcon: Icon(CupertinoIcons.person, size: 19),
                              ),
                              validator: Validators.name,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _cardCtrl,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(16),
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Card Number',
                                hintText: '4242424242424242',
                                prefixIcon: Icon(CupertinoIcons.creditcard, size: 19),
                              ),
                              validator: Validators.cardNumber,
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: _expCtrl,
                                    decoration: const InputDecoration(labelText: 'Expiry', hintText: '12/28'),
                                    validator: Validators.cardExpiry,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: TextFormField(
                                    controller: _cvvCtrl,
                                    obscureText: true,
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.digitsOnly,
                                      LengthLimitingTextInputFormatter(4),
                                    ],
                                    decoration: const InputDecoration(labelText: 'CVV', hintText: '123'),
                                    validator: Validators.cardCvv,
                                  ),
                                ),
                              ],
                            ),
                          ],
                          const Divider(height: 26, color: kBorder),
                          _row('Consultation Fee', formatBdt(widget.consultationFee)),
                          const SizedBox(height: 6),
                          _row('Service Fee (2.5%)', formatBdt(_platformFee)),
                          const SizedBox(height: 10),
                          _row('Total Payable', formatBdt(_total), bold: true),
                          const SizedBox(height: 8),
                          const Text(
                            'Automatic 100% refund if declined or cancelled before the visit.',
                            style: TextStyle(fontSize: 12, color: kTextMuted),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  ElevatedButton(
                    onPressed: _processing ? null : _pay,
                    style: ElevatedButton.styleFrom(backgroundColor: kIndigoDark),
                    child: _processing
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                          )
                        : Text('Pay ${formatBdt(_total)} & Confirm'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String l, String v, {bool bold = false}) => Row(
        children: [
          Text(l, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500, color: bold ? kTextDark : kTextSub)),
          const Spacer(),
          Text(v, style: TextStyle(fontSize: bold ? 17 : 14, fontWeight: FontWeight.w800, color: bold ? kIndigoDark : kTextDark)),
        ],
      );
}

class _ReceiptView extends StatelessWidget {
  final PaymentRecord receipt;
  final Doctor doctor;
  final DateTime slot;

  const _ReceiptView({required this.receipt, required this.doctor, required this.slot});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kIndigoDark,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              const Center(
                child: Icon(CupertinoIcons.checkmark_seal_fill, color: Colors.white, size: 64),
              ),
              const SizedBox(height: 14),
              const Text(
                'Payment Confirmed',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Colors.white),
              ),
              const SizedBox(height: 6),
              Text(
                'Your booking request and digital receipt have been saved.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.78)),
              ),
              const SizedBox(height: 22),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      _info('Amount Paid', formatBdt(receipt.totalAmount), highlight: true),
                      const Divider(height: 22, color: kBorder),
                      _info('Transaction ID', receipt.transactionId),
                      _info('Method', '${receipt.method.label} (${receipt.accountMasked})'),
                      _info('Doctor', doctor.name),
                      _info('Slot', '${formatDay(slot)} • ${formatSlot(slot)}'),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, receipt),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: kIndigoDark),
                child: const Text('Done'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _info(String k, String v, {bool highlight = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            Text(k, style: const TextStyle(color: kTextSub, fontSize: 13.5)),
            const Spacer(),
            Text(
              v,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: highlight ? 17 : 13.5,
                color: highlight ? kIndigoDark : kTextDark,
              ),
            ),
          ],
        ),
      );
}
