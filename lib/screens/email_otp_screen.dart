import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/auth_layout.dart';
import '../widgets/email_otp_widget.dart';

// Signup, Login ar Forgot Password er jonno standalone Email OTP screen (uses shared EmailOtpWidget)
class EmailOtpScreen extends StatelessWidget {
  final String email;
  final String recipientName;
  final String? uid;
  final String purpose;
  final String actionSummary;

  const EmailOtpScreen({
    super.key,
    required this.email,
    this.recipientName = '',
    this.uid,
    this.purpose = 'registration',
    this.actionSummary = '',
  });

  @override
  Widget build(BuildContext context) {
    return AuthShell(
      onBack: () => Navigator.pop(context, false),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(
            child: Icon(CupertinoIcons.mail_solid, color: kAuthBrand, size: 38),
          ),
          const SizedBox(height: 12),
          const AuthHeading('Verify Your Email'),
          const SizedBox(height: 6),
          Text(
            'Enter the 6-digit code sent to ${maskEmail(email)}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: kTextMuted, fontSize: 13.5, height: 1.4),
          ),
          const SizedBox(height: 22),
          EmailOtpWidget(
            email: email,
            recipientName: recipientName,
            uid: uid,
            purpose: purpose,
            actionSummary: actionSummary,
            accentColor: kAuthBrand,
            softBgColor: kIndigoSoft,
            fieldFillColor: kAuthFieldFill,
            buttonLabel: 'Verify & Continue',
            onVerified: () => Navigator.pop(context, true),
          ),
        ],
      ),
    );
  }
}
