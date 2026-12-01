import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/app_models.dart';
import '../models/payment_models.dart';
import '../services/payment_service.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../utils/validators.dart';
import '../widgets/app_ui.dart';

// 3-step Orange-White Checkout: 1. Booking Ticket -> 2. Payment -> 3. Finish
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

  int _step = 0; // 0 = Booking Ticket, 1 = Payment, 2 = Finish
  PaymentMethod _method = PaymentMethod.bkash;
  bool _processing = false;
  PaymentRecord? _receipt;

  // 15 minute slot hold timer (reference screen er moto)
  Timer? _holdTimer;
  int _holdSeconds = 15 * 60;

  double get _platformFee =>
      paymentService.calculatePlatformFee(widget.consultationFee);
  double get _total => widget.consultationFee + _platformFee;
  DateTime get _slotEnd => widget.slotStart.add(kSlotLength);

  @override
  void initState() {
    super.initState();
    _holderCtrl.text = widget.patientName;
    _holdTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      if (_holdSeconds > 0 && _step < 2) {
        setState(() => _holdSeconds -= 1);
      } else {
        t.cancel();
      }
    });
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _walletCtrl.dispose();
    _pinCtrl.dispose();
    _cardCtrl.dispose();
    _holderCtrl.dispose();
    _expCtrl.dispose();
    _cvvCtrl.dispose();
    super.dispose();
  }

  String _formatAmPm(DateTime dt) {
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final period = dt.hour >= 12 ? 'pm' : 'am';
    return '${two(hour12)}:${two(dt.minute)} $period';
  }

  String _formatDateLine(DateTime dt) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${two(dt.day)}-${months[dt.month - 1]}-${dt.year}';
  }

  void _handleBack() {
    if (_step == 1) {
      setState(() => _step = 0);
      return;
    }
    if (_step == 2 && _receipt != null) {
      Navigator.pop(context, PaymentCheckoutResult(receipt: _receipt!, goHome: false));
      return;
    }
    Navigator.pop(context);
  }

  // top-right info button e tap korle fee ar auto-refund policy dekhabe
  void _showPolicySheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: kCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: kBorder,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Booking & Refund Policy',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kTextDark),
            ),
            const SizedBox(height: 10),
            const Text(
              '• Your selected 20-minute slot is reserved for 15 minutes during checkout.\n'
              '• A 2.5% digital booking fee covers instant confirmation and digital receipt storage.\n'
              '• If the doctor declines your request or you cancel before the visit starts, 100% of your payment is refunded automatically.',
              style: TextStyle(fontSize: 13.5, color: kTextSub, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submitPayment() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _processing = true);
    try {
      // TODO(otp): Next step e ekhane payment Email OTP verify add korbo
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
      if (!mounted) return;
      _holdTimer?.cancel();
      setState(() {
        _receipt = rec;
        _step = 2;
      });
    } on PaymentException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = ['Booking Ticket', 'Payment', 'Finish'][_step];

    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        backgroundColor: kWarmCanvas,
        body: SafeArea(
          child: Column(
            children: [
              // 1. Clean iOS Top Bar (<   Title   (!))
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
                child: Row(
                  children: [
                    IosCircleButton(
                      icon: CupertinoIcons.chevron_back,
                      onTap: _handleBack,
                    ),
                    Expanded(
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 17.5,
                          fontWeight: FontWeight.w800,
                          color: kTextDark,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    IosCircleButton(
                      icon: CupertinoIcons.exclamationmark,
                      onTap: _showPolicySheet,
                    ),
                  ],
                ),
              ),

              // 2. 3-Step Orange Progress Stepper
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 10, 24, 14),
                child: _CheckoutStepper(currentStep: _step),
              ),

              // 3. Active Step Content
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: switch (_step) {
                    0 => _buildBookingStep(),
                    1 => _buildPaymentStep(),
                    _ => _buildFinishStep(),
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------- STEP 1: BOOKING TICKET ----------------

  Widget _buildBookingStep() {
    final doc = widget.doctor;
    final badgeText = widget.visitType.isNotEmpty ? widget.visitType : doc.specialty;

    return Column(
      key: const ValueKey('step_booking'),
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
            children: [
              // Signature perforated white ticket card (matching left reference screen!)
              _PerforatedTicketCard(
                top: Column(
                  children: [
                    Text(
                      widget.patientName.isEmpty ? 'Patient' : widget.patientName,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: kTextDark,
                      ),
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      'Patient (Appointment Holder)',
                      style: TextStyle(fontSize: 12.5, color: kTextMuted),
                    ),
                  ],
                ),
                bottom: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Doctor name + Visit type pill
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            doc.name,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: kTextDark,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusPill(
                          label: badgeText,
                          bg: kWarmCanvas,
                          fg: kTextSub,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Inner slot duration box (Start ··· 20 min ··· End)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      decoration: BoxDecoration(
                        color: kWarmCanvas,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('START', style: TextStyle(fontSize: 10.5, color: kTextMuted, fontWeight: FontWeight.w600)),
                                const SizedBox(height: 3),
                                Text(
                                  _formatAmPm(widget.slotStart),
                                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: kTextDark),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _formatDateLine(widget.slotStart),
                                  style: const TextStyle(fontSize: 11, color: kTextMuted),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Column(
                              children: [
                                const Text('Duration', style: TextStyle(fontSize: 10.5, color: kTextMuted)),
                                const SizedBox(height: 2),
                                Text(
                                  '${kSlotLength.inMinutes} min',
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: kTextDark),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                const Text('END', style: TextStyle(fontSize: 10.5, color: kTextMuted, fontWeight: FontWeight.w600)),
                                const SizedBox(height: 3),
                                Text(
                                  _formatAmPm(_slotEnd),
                                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: kTextDark),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _formatDateLine(_slotEnd),
                                  style: const TextStyle(fontSize: 11, color: kTextMuted),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Ticket footer: chamber + fee
                    Row(
                      children: [
                        const Icon(CupertinoIcons.location, size: 15, color: kTextMuted),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            doc.hospitalAffiliation.isNotEmpty
                                ? doc.hospitalAffiliation
                                : (doc.chamberAddress.isNotEmpty ? doc.chamberAddress : doc.specialty),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5, color: kTextSub),
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Icon(CupertinoIcons.tag, size: 15, color: kOrange),
                        const SizedBox(width: 4),
                        Text(
                          formatBdt(_total),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: kTextDark,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

              // Doctor & Fee Breakdown card (matching "Other Passenger's" clean section below)
              const Text(
                'Specialist & Fee Breakdown',
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: kTextDark),
              ),
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          ProfileAvatar(
                            name: doc.name,
                            photoPath: doc.profilePhotoPath,
                            radius: 21,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(doc.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                                Text(doc.specialty, style: const TextStyle(fontSize: 12.5, color: kTextSub)),
                              ],
                            ),
                          ),
                          const Icon(CupertinoIcons.checkmark_seal_fill, size: 18, color: kOrange),
                        ],
                      ),
                      const Divider(height: 24, color: kBorder),
                      _feeRow('Consultation Fee', formatBdt(widget.consultationFee)),
                      const SizedBox(height: 8),
                      _feeRow('Platform Service Fee (2.5%)', formatBdt(_platformFee)),
                      const SizedBox(height: 10),
                      _feeRow('Total Payable', formatBdt(_total), bold: true),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        // Bottom Orange CTA
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => setState(() => _step = 1),
              style: ElevatedButton.styleFrom(backgroundColor: kOrange),
              child: const Text('Proceed to payment'),
            ),
          ),
        ),
      ],
    );
  }

  // ---------------- STEP 2: PAYMENT ----------------

  Widget _buildPaymentStep() {
    final minsLeft = (_holdSeconds / 60).ceil().clamp(1, 15);

    return Column(
      key: const ValueKey('step_payment'),
      children: [
        Expanded(
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
              children: [
                // Timer Notice Card (exact match to middle reference screen!)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  decoration: BoxDecoration(
                    color: kCard,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: kBorder),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: const BoxDecoration(
                          color: kOrangeSoft,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          CupertinoIcons.exclamationmark_circle,
                          color: kOrange,
                          size: 19,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Please complete payment within $minsLeft min (${formatCountdown(_holdSeconds)}), or else your slot will be released.',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: kTextSub,
                            height: 1.35,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // 3-column crisp white square-rounded brand logo grid (5 real logos!)
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: kCheckoutPaymentMethods.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 1.08,
                  ),
                  itemBuilder: (_, i) {
                    final m = kCheckoutPaymentMethods[i];
                    final sel = _method == m;
                    return GestureDetector(
                      onTap: () => setState(() => _method = m),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 170),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: kCard,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: sel ? kOrange : kBorder,
                            width: sel ? 1.8 : 1.0,
                          ),
                          boxShadow: [
                            if (sel)
                              BoxShadow(
                                color: kOrange.withValues(alpha: 0.14),
                                blurRadius: 14,
                                offset: const Offset(0, 5),
                              ),
                          ],
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Center(
                                child: m.logoAsset != null
                                    ? Image.asset(
                                        m.logoAsset!,
                                        fit: BoxFit.contain,
                                      )
                                    : Icon(CupertinoIcons.creditcard_fill, color: sel ? kOrange : kInkBlack),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              m.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                                color: sel ? kOrange : kTextSub,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 18),

                // Selected Payment Method Inputs
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              '${_method.label} Details',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: kTextDark,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              formatBdt(_total),
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w900,
                                color: kOrange,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (_method.isMobileWallet) ...[
                          TextFormField(
                            controller: _walletCtrl,
                            keyboardType: TextInputType.phone,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(11),
                            ],
                            decoration: InputDecoration(
                              labelText: '${_method.label} Account Number',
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
                              hintText: 'Enter any 4–5 digits for demo',
                              prefixIcon: Icon(CupertinoIcons.lock, size: 19),
                            ),
                            validator: (v) =>
                                (v ?? '').trim().length < 4 ? 'Enter 4–5 digit PIN' : null,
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
                            decoration: InputDecoration(
                              labelText: '${_method.label} Card Number',
                              hintText: '4242424242424242',
                              prefixIcon: const Icon(CupertinoIcons.creditcard, size: 19),
                            ),
                            validator: Validators.cardNumber,
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: _expCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'Expiry',
                                    hintText: '12/28',
                                  ),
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
                                  decoration: const InputDecoration(
                                    labelText: 'CVV',
                                    hintText: '123',
                                  ),
                                  validator: Validators.cardCvv,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // Legal microcopy above button (matching middle reference screen!)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14),
                  child: Text(
                    'By clicking Make payment, you agree to Healthbook\'s Terms & Conditions and 100% auto-refund policy.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: kTextMuted, height: 1.45),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Bottom Orange CTA
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _processing ? null : _submitPayment,
              style: ElevatedButton.styleFrom(backgroundColor: kOrange),
              child: _processing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                    )
                  : Text('Make payment • ${formatBdt(_total)}'),
            ),
          ),
        ),
      ],
    );
  }

  // ---------------- STEP 3: FINISH ----------------

  Widget _buildFinishStep() {
    final rec = _receipt!;
    return Padding(
      key: const ValueKey('step_finish'),
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),

          // Green check + subtle minimal confetti (matching right reference screen!)
          Center(
            child: SizedBox(
              width: 170,
              height: 130,
              child: CustomPaint(
                painter: _ConfettiPainter(),
                child: Center(
                  child: Container(
                    width: 82,
                    height: 82,
                    decoration: const BoxDecoration(
                      color: Color(0xFF39A949),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      CupertinoIcons.checkmark_alt,
                      color: Colors.white,
                      size: 46,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          const Text(
            'Congratulations!',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w900,
              color: kTextDark,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Thank you for your booking. Your receipt ID is\n${rec.transactionId}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13.5, color: kTextSub, height: 1.5),
          ),
          const SizedBox(height: 20),

          // Compact digital receipt card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _feeRow('Doctor', widget.doctor.name),
                  const SizedBox(height: 8),
                  _feeRow('Schedule', '${formatDay(widget.slotStart)} • ${_formatAmPm(widget.slotStart)}'),
                  const SizedBox(height: 8),
                  _feeRow('Paid via', '${rec.method.label} (${rec.accountMasked})'),
                  const Divider(height: 20, color: kBorder),
                  _feeRow('Amount Paid', formatBdt(rec.totalAmount), bold: true),
                ],
              ),
            ),
          ),
          const Spacer(),

          // Primary Orange Button -> View Ticket / Appointment
          ElevatedButton(
            onPressed: () => Navigator.pop(
              context,
              PaymentCheckoutResult(receipt: rec, goHome: false),
            ),
            style: ElevatedButton.styleFrom(backgroundColor: kOrange),
            child: const Text('View Appointment'),
          ),
          const SizedBox(height: 10),

          // Secondary White Bordered Button -> Back to Home
          OutlinedButton(
            onPressed: () => Navigator.pop(
              context,
              PaymentCheckoutResult(receipt: rec, goHome: true),
            ),
            child: const Text('Back to home'),
          ),
        ],
      ),
    );
  }

  Widget _feeRow(String label, String val, {bool bold = false}) => Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: bold ? 14.5 : 13,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
              color: bold ? kTextDark : kTextSub,
            ),
          ),
          const Spacer(),
          Flexible(
            child: Text(
              val,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: bold ? 16 : 13.5,
                fontWeight: FontWeight.w800,
                color: bold ? kOrange : kTextDark,
              ),
            ),
          ),
        ],
      );
}

// ---------------- 3-STEP ORANGE STEPPER ----------------

class _CheckoutStepper extends StatelessWidget {
  final int currentStep; // 0, 1, 2
  const _CheckoutStepper({required this.currentStep});

  @override
  Widget build(BuildContext context) {
    const labels = ['Booking', 'Payment', 'Finish'];

    Widget node(int idx) {
      final done = idx < currentStep || (currentStep == 2 && idx == 2);
      final active = idx == currentStep && !done;
      return Column(
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done ? kOrange : kCard,
              border: Border.all(
                color: (done || active) ? kOrange : const Color(0xFFD6DAE3),
                width: active ? 4.5 : 2,
              ),
            ),
            child: done
                ? const Icon(CupertinoIcons.checkmark_alt, size: 14, color: Colors.white)
                : null,
          ),
          const SizedBox(height: 6),
          Text(
            labels[idx],
            style: TextStyle(
              fontSize: 12,
              fontWeight: (done || active) ? FontWeight.w700 : FontWeight.w500,
              color: (done || active) ? kTextDark : kTextMuted,
            ),
          ),
        ],
      );
    }

    Widget line(bool filled) => Expanded(
          child: Container(
            height: 2,
            margin: const EdgeInsets.only(bottom: 22),
            color: filled ? kOrange.withValues(alpha: 0.75) : const Color(0xFFE0E3EB),
          ),
        );

    return Row(
      children: [
        node(0),
        line(currentStep >= 1),
        node(1),
        line(currentStep >= 2),
        node(2),
      ],
    );
  }
}

// ---------------- PERFORATED TICKET CARD ----------------

class _PerforatedTicketCard extends StatelessWidget {
  final Widget top;
  final Widget bottom;

  const _PerforatedTicketCard({required this.top, required this.bottom});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kBorder),
        boxShadow: [
          BoxShadow(
            color: kInkBlack.withValues(alpha: 0.03),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
            child: top,
          ),
          // Perforated notch divider (semicircular cutouts + dashed line)
          SizedBox(
            height: 22,
            child: Row(
              children: [
                Container(
                  width: 11,
                  height: 22,
                  decoration: const BoxDecoration(
                    color: kWarmCanvas,
                    borderRadius: BorderRadius.horizontal(right: Radius.circular(12)),
                  ),
                ),
                Expanded(
                  child: CustomPaint(
                    size: const Size(double.infinity, 1),
                    painter: _DashedLinePainter(),
                  ),
                ),
                Container(
                  width: 11,
                  height: 22,
                  decoration: const BoxDecoration(
                    color: kWarmCanvas,
                    borderRadius: BorderRadius.horizontal(left: Radius.circular(12)),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            child: bottom,
          ),
        ],
      ),
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = kBorder
      ..strokeWidth = 1.3;
    const dashW = 5.0;
    const gap = 4.0;
    double x = 6;
    while (x < size.width - 6) {
      canvas.drawLine(Offset(x, 0), Offset(x + dashW, 0), paint);
      x += dashW + gap;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ConfettiPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final dots = [
      (Offset(cx - 56, cy - 30), kOrange, 4.5),
      (Offset(cx + 58, cy - 26), const Color(0xFFDC2626), 5.0),
      (Offset(cx - 64, cy + 16), const Color(0xFF39A949), 3.8),
      (Offset(cx + 62, cy + 20), kOrange, 3.8),
      (Offset(cx - 26, cy - 52), const Color(0xFFCBD5E1), 3.5),
      (Offset(cx + 28, cy - 48), kPrimaryBlue, 3.5),
      (Offset(cx + 46, cy + 44), const Color(0xFFCBD5E1), 3.2),
      (Offset(cx - 42, cy + 42), kOrange.withValues(alpha: 0.6), 3.2),
    ];
    for (final (pos, color, r) in dots) {
      canvas.drawCircle(pos, r, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
