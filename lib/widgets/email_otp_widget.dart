////
// [email_otp_widget.dart] reusable Pinput 6-digit OTP input box — resend timer, attempt error ar debug auto-fill banner soho
//
import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pinput/pinput.dart';

import '../services/email_otp_service.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';

// Reusable 6-digit Pinput Email OTP widget — Signup, Login, Forgot Password ar Payment sob jaigay use hoy
class EmailOtpWidget extends StatefulWidget {
  final String email;
  final String recipientName;
  final String? uid;
  final String purpose;
  final String actionSummary;
  final Color accentColor;
  final Color softBgColor;
  final Color fieldFillColor;
  final String buttonLabel;
  final FutureOr<void> Function() onVerified;

  const EmailOtpWidget({
    super.key,
    required this.email,
    this.recipientName = '',
    this.uid,
    this.purpose = 'registration',
    this.actionSummary = '',
    this.accentColor = kIndigoAccent,
    this.softBgColor = kIndigoSoft,
    this.fieldFillColor = kCanvas,
    this.buttonLabel = 'Verify & Continue',
    required this.onVerified,
  });

  @override
  State<EmailOtpWidget> createState() => _EmailOtpWidgetState();
}

class _EmailOtpWidgetState extends State<EmailOtpWidget> {
  final _pinCtrl = TextEditingController();
  final _focusNode = FocusNode();

  Timer? _timer;
  int _secLeft = 0;
  bool _sending = false;
  bool _verifying = false;
  String? _error;
  String? _debugCode;

  @override
  void initState() {
    super.initState();
    _sendCode(initial: true);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pinCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _startTimer(int sec) {
    _timer?.cancel();
    setState(() => _secLeft = sec);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      if (_secLeft <= 1) {
        t.cancel();
        setState(() => _secLeft = 0);
      } else {
        setState(() => _secLeft -= 1);
      }
    });
  }

  // EmailOtpService diye 6-digit OTP pathay ar 60-second resend countdown start kore
  Future<void> _sendCode({bool initial = false}) async {
    if (_sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final res = await emailOtpService.sendOtp(
        email: widget.email,
        recipientName: widget.recipientName,
        purpose: widget.purpose,
        actionSummary: widget.actionSummary,
      );
      if (!mounted) return;
      setState(() => _debugCode = res.debugCode);
      _startTimer(res.resendAfterSeconds);
      if (!initial) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('New 6-digit code sent to your email.')),
        );
      }
    } on OtpException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not send OTP. Check your internet.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  // user er 6-digit Pinput code verify kore success hole parent screen er callback call kore
  Future<void> _verify([String? completedPin]) async {
    final code = (completedPin ?? _pinCtrl.text).trim();
    if (code.length != 6) {
      setState(() => _error = 'Enter all 6 digits.');
      return;
    }
    if (_verifying) return;

    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      await emailOtpService.verifyOtp(
        email: widget.email,
        code: code,
        uid: widget.uid,
        purpose: widget.purpose,
      );
      if (!mounted) return;
      await widget.onVerified();
    } on OtpException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Verification failed. Please try again.');
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final defaultTheme = PinTheme(
      width: 46,
      height: 54,
      textStyle: const TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w800,
        color: kTextDark,
      ),
      decoration: BoxDecoration(
        color: widget.fieldFillColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kBorder, width: 1.2),
      ),
    );

    final focusedTheme = defaultTheme.copyWith(
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: widget.accentColor, width: 1.8),
        boxShadow: [
          BoxShadow(
            color: widget.accentColor.withValues(alpha: 0.14),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
    );

    final submittedTheme = defaultTheme.copyWith(
      decoration: BoxDecoration(
        color: widget.softBgColor.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: widget.accentColor.withValues(alpha: 0.45), width: 1.3),
      ),
    );

    final errorTheme = defaultTheme.copyWith(
      decoration: BoxDecoration(
        color: kBgDanger,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kTextDanger, width: 1.5),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // debug mode e EmailJS key na thakle 1-tap auto-fill banner
        if (kDebugMode && _debugCode != null)
          GestureDetector(
            onTap: () {
              _pinCtrl.text = _debugCode!;
              setState(() => _error = null);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              margin: const EdgeInsets.only(bottom: 18),
              decoration: BoxDecoration(
                color: widget.softBgColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: widget.accentColor.withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  Icon(CupertinoIcons.bolt_fill, color: widget.accentColor, size: 17),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Debug OTP: $_debugCode (Tap to auto-fill)',
                      style: const TextStyle(
                        color: kTextDark,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

        // Flutter Pinput 6-box OTP field (supports paste, keyboard navigation & smooth focus)
        Center(
          child: Pinput(
            length: 6,
            controller: _pinCtrl,
            focusNode: _focusNode,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            hapticFeedbackType: HapticFeedbackType.lightImpact,
            defaultPinTheme: defaultTheme,
            focusedPinTheme: focusedTheme,
            submittedPinTheme: submittedTheme,
            errorPinTheme: errorTheme,
            forceErrorState: _error != null,
            separatorBuilder: (_) => const SizedBox(width: 7),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onCompleted: _verify,
          ),
        ),
        const SizedBox(height: 16),

        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: kTextDanger,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),

        ElevatedButton(
          onPressed: _verifying ? null : () => _verify(),
          style: ElevatedButton.styleFrom(backgroundColor: widget.accentColor),
          child: _verifying
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                )
              : Text(widget.buttonLabel),
        ),
        const SizedBox(height: 14),

        Center(
          child: _secLeft > 0
              ? Text(
                  'Resend code in ${formatCountdown(_secLeft)}',
                  style: const TextStyle(color: kTextMuted, fontSize: 13.5),
                )
              : TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: widget.accentColor),
                  onPressed: _sending ? null : () => _sendCode(),
                  icon: const Icon(CupertinoIcons.refresh, size: 17),
                  label: const Text('Resend Code'),
                ),
        ),
        const SizedBox(height: 2),
        Text(
          'Sent to ${maskEmail(widget.email)} • Expires in ${EmailOtpService.kOtpExpiryMinutes} min',
          textAlign: TextAlign.center,
          style: const TextStyle(color: kTextMuted, fontSize: 12),
        ),
      ],
    );
  }
}
