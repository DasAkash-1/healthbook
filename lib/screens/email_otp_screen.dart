////
// [email_otp_screen.dart] standalone full-screen wrapper ja EmailOtpWidget k modal/push route hishebe dekhay
//
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/auth_layout.dart';
import '../widgets/email_otp_widget.dart';

// Signup, Login ar Forgot Password er jonno standalone Email OTP screen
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
          AuthGreeting(
            title: 'Verify your email',
            subtitle: 'Enter the 6-digit code sent to ${maskEmail(email)}',
            centered: true,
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
