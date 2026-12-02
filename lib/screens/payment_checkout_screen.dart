////
// [payment_checkout_screen.dart] 4-step consultation checkout — Booking Ticket -> Payment Method (bKash/Nagad/Card) -> Email OTP -> Digital Receipt
//
import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/app_models.dart';
import '../models/payment_models.dart';
import '../services/auth_service.dart';
import '../services/payment_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../utils/validators.dart';
import '../widgets/app_ui.dart';
import '../widgets/email_otp_widget.dart';

// 4-step Orange-White Checkout: 1. Booking -> 2. Payment -> 3. Verify (Email OTP) -> 4. Finish
class PaymentCheckoutScreen extends StatefulWidget {
  final Doctor doctor;
  final DateTime slotStart;
  final String visitType;
  final double consultationFee;
  final String patientId;
  final String patientName;
  final String patientEmail;
  final String appointmentRef;

  const PaymentCheckoutScreen({
    super.key,
    required this.doctor,
    required this.slotStart,
    required this.visitType,
    required this.consultationFee,
    required this.patientId,
    required this.patientName,
    this.patientEmail = '',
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

  int _step = 0; // 0 = Booking Ticket, 1 = Payment, 2 = Verify OTP, 3 = Finish
  PaymentMethod _method = PaymentMethod.bkash;
  PaymentRecord? _receipt;

  // 15 minute slot hold timer
  Timer? _holdTimer;
  int _holdSeconds = 15 * 60;

  double get _platformFee =>
      paymentService.calculatePlatformFee(widget.consultationFee);
  double get _total => widget.consultationFee + _platformFee;
  DateTime get _slotEnd => widget.slotStart.add(kSlotLength);

  // OTP pathanor email resolve kore (explicit email -> currentUser.email -> patientId)
  String get _otpEmail {
    if (widget.patientEmail.trim().isNotEmpty) return widget.patientEmail.trim();
    final cur = authService.currentUser;
    if (cur != null && cur.email.trim().isNotEmpty) return cur.email.trim();
    return widget.patientId;
  }

  String get _accountMaskedPreview {
    final raw = (_method.isMobileWallet ? _walletCtrl.text : _cardCtrl.text)
        .replaceAll(RegExp(r'[\s-]'), '');
    if (raw.length < 4) return '••••';
    final last4 = raw.substring(raw.length - 4);
    return _method.isMobileWallet && raw.length >= 7
        ? '${raw.substring(0, 3)}****$last4'
        : '•••• $last4';
  }

  @override
  void initState() {
    super.initState();
    _holderCtrl.text = widget.patientName;
    _holdTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      if (_holdSeconds > 0 && _step < 3) {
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
    final h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    return '${two(h12)}:${two(dt.minute)} ${dt.hour >= 12 ? 'pm' : 'am'}';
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
    if (_step == 2) {
      setState(() => _step = 1);
      return;
    }
    if (_step == 3 && _receipt != null) {
      Navigator.pop(context, PaymentCheckoutResult(receipt: _receipt!, goHome: false));
      return;
    }
    Navigator.pop(context);
  }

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
                decoration: BoxDecoration(color: kBorder, borderRadius: BorderRadius.circular(4)),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Booking, OTP & Refund Policy',
              style: AppTheme.display(fontSize: 19, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            const Text(
              '• Every payment is protected by a 6-digit Email OTP sent to your registered email.\n'
              '• Your selected 20-minute slot is held for 15 minutes during checkout.\n'
              '• If the doctor declines your request or you cancel before the visit starts, 100% of your payment is refunded automatically.',
              style: TextStyle(fontSize: 13.5, color: kTextSub, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  // Step 2 -> Step 3: wallet/card validate kore Email OTP step e pathay
  void _goToOtpStep() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() => _step = 2);
  }

  // Step 3 -> Step 4: Email OTP verify howar sathe sathe payment process kore receipt dekhay
  Future<void> _completeAfterOtp() async {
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
      if (!mounted) return;
      _holdTimer?.cancel();
      setState(() {
        _receipt = rec;
        _step = 3;
      });
    } on PaymentException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = ['Booking Ticket', 'Payment', 'Verify Payment', 'Finish'][_step];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        backgroundColor: kWarmCanvas,
        body: SafeArea(
          child: Column(
            children: [
              // 1. Clean iOS Top Bar
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
                child: Row(
                  children: [
                    IosCircleButton(icon: CupertinoIcons.chevron_back, onTap: _handleBack),
                    Expanded(
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: AppTheme.display(fontSize: 19, fontWeight: FontWeight.w700),
                      ),
                    ),
                    IosCircleButton(icon: CupertinoIcons.ellipsis, onTap: _showPolicySheet),
                  ],
                ),
              ),

              // 2. 4-Step Cobalt Progress Stepper (Booking -> Payment -> Verify -> Finish)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                child: _CheckoutStepper(currentStep: _step),
              ),

              // 3. Active Step Content
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: switch (_step) {
                    0 => _buildBookingStep(),
                    1 => _buildPaymentStep(),
                    2 => _buildOtpStep(),
                    _ => _buildFinishStep(),
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  // ---------------- STEP 1: BOOKING TICKET ----------------

  // Step 1: Perforated booking ticket + consultation fee & 2.5% platform service fee breakdown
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
              _PerforatedTicketCard(
                top: Column(
                  children: [
                    GlassSurface.tinted(
                      tintColor: kPrimaryBlue,
                      onDark: true,
                      borderRadius: 16,
                      blur: 12,
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                      child: const Text(
                        'Appointment Holder',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.patientName.isEmpty ? 'Patient' : widget.patientName,
                      textAlign: TextAlign.center,
                      style: AppTheme.display(fontSize: 21, fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                  ],
                ),
                bottom: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            doc.name,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: kTextDark),
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusPill(label: badgeText, bg: kPrimaryBlueSoft, fg: kPrimaryBlue),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      decoration: BoxDecoration(
                        color: kSkySoft,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: kSky.withValues(alpha: 0.45)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('START', style: TextStyle(fontSize: 10.5, color: kTextMuted, fontWeight: FontWeight.w600)),
                                const SizedBox(height: 3),
                                Text(_formatAmPm(widget.slotStart),
                                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: kTextDark)),
                                const SizedBox(height: 2),
                                Text(_formatDateLine(widget.slotStart),
                                    style: const TextStyle(fontSize: 11, color: kTextMuted)),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Column(
                              children: [
                                const Text('Duration', style: TextStyle(fontSize: 10.5, color: kTextMuted)),
                                const SizedBox(height: 2),
                                Text('${kSlotLength.inMinutes} min',
                                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: kTextDark)),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                const Text('END', style: TextStyle(fontSize: 10.5, color: kTextMuted, fontWeight: FontWeight.w600)),
                                const SizedBox(height: 3),
                                Text(_formatAmPm(_slotEnd),
                                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: kTextDark)),
                                const SizedBox(height: 2),
                                Text(_formatDateLine(_slotEnd),
                                    style: const TextStyle(fontSize: 11, color: kTextMuted)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        const Icon(CupertinoIcons.location_solid, size: 15, color: kPrimaryBlue),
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
                        const Icon(CupertinoIcons.tag_fill, size: 15, color: kPrimaryBlue),
                        const SizedBox(width: 4),
                        Text(
                          formatBdt(_total),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: kTextDark,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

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
                          ProfileAvatar(name: doc.name, photoPath: doc.profilePhotoPath, radius: 21),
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
                          const Icon(CupertinoIcons.checkmark_seal_fill, size: 18, color: kPrimaryBlue),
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
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => setState(() => _step = 1),
              style: ElevatedButton.styleFrom(backgroundColor: kPrimaryBlue),
              child: const Text('Proceed to payment'),
            ),
          ),
        ),
      ],
    );
  }

  // ---------------- STEP 2: PAYMENT METHOD & DETAILS ----------------

  // Step 2: bKash, Nagad, Rocket, Visa, Mastercard selection + masked wallet/card input validation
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
                // Timer Notice Card
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  decoration: BoxDecoration(
                    color: kPeachSoft,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: kPeach.withValues(alpha: 0.7)),
                  ),
                  child: Row(
                    children: [
                      const PastelIconCircle(
                        icon: CupertinoIcons.clock_fill,
                        bg: kPeach,
                        iconColor: kInkBlack,
                        size: 34,
                        iconSize: 17,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Please complete payment within $minsLeft min (${formatCountdown(_holdSeconds)}), or else your slot will be released.',
                          style: const TextStyle(fontSize: 12.5, color: kTextSub, height: 1.35, fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // 3-column real brand logos grid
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
                          color: sel ? kPrimaryBlueSoft : kCard,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: sel ? kPrimaryBlue : kBorder,
                            width: sel ? 1.8 : 1.0,
                          ),
                          boxShadow: [
                            if (sel)
                              BoxShadow(
                                color: kPrimaryBlue.withValues(alpha: 0.16),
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
                                    ? Image.asset(m.logoAsset!, fit: BoxFit.contain)
                                    : Icon(CupertinoIcons.creditcard_fill, color: sel ? kPrimaryBlue : kInkBlack),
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
                                color: sel ? kPrimaryBlue : kTextSub,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 18),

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
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: kTextDark),
                            ),
                            const Spacer(),
                            Text(
                              formatBdt(_total),
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w900,
                                color: kPrimaryBlue,
                                fontFeatures: [FontFeature.tabularFigures()],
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
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14),
                  child: Text(
                    'Next, we will send a 6-digit Email OTP to confirm your payment safely.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: kTextMuted, height: 1.45),
                  ),
                ),
              ],
            ),
          ),
        ),

        Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _goToOtpStep,
              style: ElevatedButton.styleFrom(backgroundColor: kPrimaryBlue),
              child: Text('Continue to verify • ${formatBdt(_total)}'),
            ),
          ),
        ),
      ],
    );
  }

  // ---------------- STEP 3: EMAIL OTP PAYMENT VERIFICATION (SHARED PINPUT MODULE) ----------------

  // Step 3: EmailJS 6-digit OTP verification (payment security confirm korar jonno)
  Widget _buildOtpStep() {
    final summary =
        'Payment of ${formatBdt(_total)} via ${_method.label} for ${widget.doctor.name}';

    return ListView(
      key: const ValueKey('step_verify_otp'),
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
      children: [
        // Compact Cobalt-accented authorization strip showing method logo + amount
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: kCard,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: kBorder),
          ),
          child: Row(
            children: [
              if (_method.logoAsset != null)
                Container(
                  width: 46,
                  height: 38,
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: kWarmCanvas,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: kBorder),
                  ),
                  child: Image.asset(_method.logoAsset!, fit: BoxFit.contain),
                )
              else
                const Icon(CupertinoIcons.creditcard_fill, color: kPrimaryBlue, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Authorizing ${_method.label} ($_accountMaskedPreview)',
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: kTextDark),
                    ),
                    Text(
                      widget.doctor.name,
                      style: const TextStyle(fontSize: 12, color: kTextSub),
                    ),
                  ],
                ),
              ),
              Text(
                formatBdt(_total),
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w900,
                  color: kPrimaryBlue,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // White rounded card embedding our single shared EmailOtpWidget (with Pinput!)
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(
                  child: PastelIconCircle(icon: CupertinoIcons.shield_lefthalf_fill, bg: kPrimaryBlueSoft, iconColor: kPrimaryBlue, size: 54, iconSize: 28),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Confirm Payment with OTP',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: kTextDark),
                ),
                const SizedBox(height: 6),
                Text(
                  'Enter the 6-digit verification code sent to ${maskEmail(_otpEmail)}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: kTextSub, height: 1.4),
                ),
                const SizedBox(height: 20),
                EmailOtpWidget(
                  email: _otpEmail,
                  recipientName: widget.patientName,
                  purpose: 'payment',
                  actionSummary: summary,
                  accentColor: kPrimaryBlue,
                  softBgColor: kPrimaryBlueSoft,
                  fieldFillColor: kWarmCanvas,
                  buttonLabel: 'Verify & Pay ${formatBdt(_total)}',
                  onVerified: _completeAfterOtp,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ---------------- STEP 4: FINISH ----------------

  // Step 4: Confetti + digital payment receipt (HB-XX txn ID) ar Home/Appointments navigation
  Widget _buildFinishStep() {
    final rec = _receipt!;
    return Padding(
      key: const ValueKey('step_finish'),
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          Center(
            child: SizedBox(
              width: 170,
              height: 126,
              child: CustomPaint(
                painter: _ConfettiPainter(),
                child: Center(
                  child: Container(
                    width: 82,
                    height: 82,
                    decoration: BoxDecoration(
                      color: const Color(0xFF16A34A),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(color: kMint.withValues(alpha: 0.75), blurRadius: 20, spreadRadius: 6),
                      ],
                    ),
                    child: const Icon(CupertinoIcons.checkmark_alt, color: Colors.white, size: 46),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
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
          const SizedBox(height: 18),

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
                  const SizedBox(height: 8),
                  _feeRow('Verification', 'Email OTP Verified'),
                  const Divider(height: 20, color: kBorder),
                  _feeRow('Amount Paid', formatBdt(rec.totalAmount), bold: true),
                ],
              ),
            ),
          ),
          const Spacer(),

          ElevatedButton(
            onPressed: () => Navigator.pop(
              context,
              PaymentCheckoutResult(receipt: rec, goHome: false),
            ),
            style: ElevatedButton.styleFrom(backgroundColor: kPrimaryBlue),
            child: const Text('View Appointment'),
          ),
          const SizedBox(height: 10),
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

  // FIXED ALIGNMENT: Expanded on label + non-flex right-aligned tabular value
  Widget _feeRow(String label, String val, {bool bold = false}) => Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: bold ? 14.5 : 13.5,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
                color: bold ? kTextDark : kTextSub,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Text(
            val,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: bold ? 16 : 14,
              fontWeight: FontWeight.w800,
              color: bold ? kPrimaryBlue : kTextDark,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      );
}

// ---------------- 4-STEP COBALT STEPPER ----------------

class _CheckoutStepper extends StatelessWidget {
  final int currentStep; // 0, 1, 2, 3
  const _CheckoutStepper({required this.currentStep});

  @override
  Widget build(BuildContext context) {
    const labels = ['Booking', 'Payment', 'Verify', 'Finish'];

    Widget node(int idx) {
      final done = idx < currentStep || (currentStep == 3 && idx == 3);
      final active = idx == currentStep && !done;
      return Column(
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done ? kPrimaryBlue : kCard,
              border: Border.all(
                color: (done || active) ? kPrimaryBlue : const Color(0xFFD6DAE3),
                width: active ? 4.5 : 2,
              ),
              boxShadow: [
                if (active)
                  BoxShadow(color: kPrimaryBlue.withValues(alpha: 0.22), blurRadius: 8, spreadRadius: 2),
              ],
            ),
            child: done
                ? const Icon(CupertinoIcons.checkmark_alt, size: 14, color: Colors.white)
                : null,
          ),
          const SizedBox(height: 6),
          Text(
            labels[idx],
            style: TextStyle(
              fontSize: 11.5,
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
            color: filled ? kPrimaryBlue.withValues(alpha: 0.8) : const Color(0xFFDDE2EE),
          ),
        );

    return Row(
      children: [
        node(0),
        line(currentStep >= 1),
        node(1),
        line(currentStep >= 2),
        node(2),
        line(currentStep >= 3),
        node(3),
      ],
    );
  }
}

// ---------------- PERFORATED TICKET CARD ----------------

// Apple Wallet style boarding-pass card: Cobalt gradient header stub + crisp white ticket body
class _PerforatedTicketCard extends StatelessWidget {
  final Widget top;
  final Widget bottom;

  const _PerforatedTicketCard({required this.top, required this.bottom});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: kPrimaryBlue.withValues(alpha: 0.10),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: Container(
          decoration: BoxDecoration(
            color: kCard,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: kBorder),
          ),
          child: Column(
            children: [
              // Cobalt Blue top stub with subtle ambient orb
              Container(
                width: double.infinity,
                decoration: const BoxDecoration(gradient: AppTheme.electricBlueGradient),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned(
                      right: -28,
                      top: -34,
                      child: Container(
                        width: 110,
                        height: 110,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                      child: top,
                    ),
                  ],
                ),
              ),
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
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: bottom,
              ),
            ],
          ),
        ),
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
      (Offset(cx - 56, cy - 30), kPrimaryBlue, 4.5),
      (Offset(cx + 58, cy - 26), kLavenderAccent, 5.0),
      (Offset(cx - 64, cy + 16), kMintText, 4.0),
      (Offset(cx + 62, cy + 20), kPeach, 4.5),
      (Offset(cx - 26, cy - 52), kSky, 4.0),
      (Offset(cx + 28, cy - 48), kPrimaryBlue, 3.5),
      (Offset(cx + 46, cy + 44), kMint, 4.2),
      (Offset(cx - 42, cy + 42), kLavender, 3.8),
    ];
    for (final (pos, color, r) in dots) {
      canvas.drawCircle(pos, r, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
