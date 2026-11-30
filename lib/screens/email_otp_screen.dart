import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/email_otp_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import '../utils/formatters.dart';
import '../widgets/app_ui.dart';

// Dark Indigo - White 6-digit Email OTP verification screen
class EmailOtpScreen extends StatefulWidget {
  final String email;
  final String recipientName;
  final String? uid;
  final String purpose;

  const EmailOtpScreen({
    super.key,
    required this.email,
    this.recipientName = '',
    this.uid,
    this.purpose = 'registration',
  });

  @override
  State<EmailOtpScreen> createState() => _EmailOtpScreenState();
}

class _EmailOtpScreenState extends State<EmailOtpScreen> {
  final _ctrls = List.generate(6, (_) => TextEditingController());
  final _nodes = List.generate(6, (_) => FocusNode());

  Timer? _timer;
  int _secLeft = 0;
  bool _sending = false;
  bool _verifying = false;
  String? _error;
  String? _debugCode;

  String get _code => _ctrls.map((c) => c.text.trim()).join();

  @override
  void initState() {
    super.initState();
    _sendCode(initial: true);
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in _ctrls) {
      c.dispose();
    }
    for (final n in _nodes) {
      n.dispose();
    }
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
      );
      if (!mounted) return;
      setState(() => _debugCode = res.debugCode);
      _startTimer(res.resendAfterSeconds);
      if (!initial) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('New 6-digit code sent.')),
        );
      }
    } on OtpException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not send OTP. Check internet.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _fillCode(String digits) {
    final clean = digits.replaceAll(RegExp(r'\D'), '');
    for (int i = 0; i < 6; i++) {
      _ctrls[i].text = i < clean.length ? clean[i] : '';
    }
    if (clean.length >= 6) {
      _nodes.last.unfocus();
      _verify();
    }
    setState(() => _error = null);
  }

  void _onBoxChanged(int i, String val) {
    if (_error != null) setState(() => _error = null);
    final d = val.replaceAll(RegExp(r'\D'), '');
    if (d.length > 1) return _fillCode(d);
    if (d.isNotEmpty) {
      _ctrls[i].text = d;
      _ctrls[i].selection = const TextSelection.collapsed(offset: 1);
      if (i < 5) {
        _nodes[i + 1].requestFocus();
      } else {
        _nodes[i].unfocus();
        _verify();
      }
    } else if (i > 0) {
      _nodes[i - 1].requestFocus();
    }
  }

  Future<void> _verify() async {
    if (_code.length != 6) {
      setState(() => _error = 'Enter all 6 digits.');
      return;
    }
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      await emailOtpService.verifyOtp(email: widget.email, code: _code, uid: widget.uid);
      if (!mounted) return;
      Navigator.pop(context, true);
    } on OtpException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Verification failed. Try again.');
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 12, 20, 26),
            decoration: const BoxDecoration(
              gradient: AppTheme.indigoHeader,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IosCircleButton(
                  icon: CupertinoIcons.chevron_back,
                  bgColor: Colors.white.withValues(alpha: 0.14),
                  borderColor: Colors.white.withValues(alpha: 0.2),
                  iconColor: Colors.white,
                  size: 38,
                  onTap: () => Navigator.pop(context, false),
                ),
                const SizedBox(height: 16),
                const Icon(CupertinoIcons.mail_solid, color: Colors.white, size: 32),
                const SizedBox(height: 10),
                const Text(
                  'Verify Your Email',
                  style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 4),
                Text(
                  'Enter the 6-digit code sent to ${maskEmail(widget.email)}',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: 14),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (kDebugMode && _debugCode != null)
                  GestureDetector(
                    onTap: () => _fillCode(_debugCode!),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: kCard,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: kIndigoDark, width: 1.4),
                      ),
                      child: Row(
                        children: [
                          const Icon(CupertinoIcons.bolt_fill, color: kIndigoDark, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Debug OTP: $_debugCode (Tap to auto-fill)',
                              style: const TextStyle(color: kIndigoDark, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: List.generate(6, (i) {
                            return SizedBox(
                              width: 44,
                              height: 54,
                              child: TextField(
                                controller: _ctrls[i],
                                focusNode: _nodes[i],
                                textAlign: TextAlign.center,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                decoration: const InputDecoration(
                                  contentPadding: EdgeInsets.zero,
                                  fillColor: kCanvas,
                                ),
                                onChanged: (v) => _onBoxChanged(i, v),
                              ),
                            );
                          }),
                        ),
                        const SizedBox(height: 16),
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: kTextDanger, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ElevatedButton(
                          onPressed: _verifying ? null : _verify,
                          style: ElevatedButton.styleFrom(backgroundColor: kIndigoDark),
                          child: _verifying
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                                )
                              : const Text('Verify & Continue'),
                        ),
                        const SizedBox(height: 12),
                        Center(
                          child: _secLeft > 0
                              ? Text(
                                  'Resend code in ${formatCountdown(_secLeft)}',
                                  style: const TextStyle(color: kTextMuted, fontSize: 13.5),
                                )
                              : TextButton.icon(
                                  onPressed: _sending ? null : () => _sendCode(),
                                  icon: const Icon(CupertinoIcons.refresh, size: 17),
                                  label: const Text('Resend Code'),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
