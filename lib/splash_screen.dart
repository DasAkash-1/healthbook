////
// [splash_screen.dart] app open korle animated Healthbook logo + ECG heartbeat pulse splash screen dekhay, startup load sesh hole next screen e jay
//
import 'dart:async';
import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme/app_theme.dart';
import 'utils/app_colors.dart';

// Modern Healthbook Splash Screen — Brand Logo + Minimalist Animated ECG Pulse Sweep
class SplashScreen extends StatefulWidget {
  final Widget nextScreen;
  // loadTask shesh howar por dynamic screen (HomePage / DoctorHomePage / IntroScreen) pick korar jonno
  final Widget Function()? nextScreenBuilder;
  final Future<void> Function(BuildContext context)? loadTask;
  final Duration minDuration;
  final Duration maxWait;

  const SplashScreen({
    super.key,
    required this.nextScreen,
    this.nextScreenBuilder,
    this.loadTask,
    this.minDuration = const Duration(milliseconds: 2500),
    this.maxWait = const Duration(seconds: 6),
  });

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _introCtrl;
  late final AnimationController _pulseCtrl;
  late final Animation<double> _logoFade;
  late final Animation<Offset> _logoSlide;
  late final Animation<double> _taglineFade;

  bool _navigated = false;

  @override
  void initState() {
    super.initState();

    _introCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    );
    _logoFade = CurvedAnimation(
      parent: _introCtrl,
      curve: const Interval(0.0, 0.72, curve: Curves.easeOut),
    );
    _logoSlide = Tween<Offset>(
      begin: const Offset(0, 0.14),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _introCtrl,
      curve: const Interval(0.0, 0.78, curve: Curves.easeOutCubic),
    ));
    _taglineFade = CurvedAnimation(
      parent: _introCtrl,
      curve: const Interval(0.35, 1.0, curve: Curves.easeOut),
    );

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1550),
    )..repeat();

    _introCtrl.forward();
    WidgetsBinding.instance.addPostFrameCallback((_) => _runStartup());
  }

  ////
  // minDuration (2.5s) ar startup loadTask (session restore + image cache) duita sesh hole next screen e fade hoye jay
  //
  Future<void> _runStartup() async {
    final minDelay = Future<void>.delayed(widget.minDuration);
    final taskFuture = widget.loadTask != null
        ? widget.loadTask!(context)
            .timeout(widget.maxWait, onTimeout: () {})
            .catchError((_) {})
        : Future<void>.value();

    await Future.wait<void>([minDelay, taskFuture]);
    if (!mounted || _navigated) return;
    _navigated = true;

    final target = widget.nextScreenBuilder?.call() ?? widget.nextScreen;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, _, _) => target,
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: child,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _introCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: kCard,
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.12),
              radius: 0.95,
              colors: [
                Color(0xFFEEF3FF),
                Color(0xFFF8FAFF),
                kCard,
              ],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                const Spacer(flex: 5),

                // Centered Healthbook Logo + Subtle Tagline
                FadeTransition(
                  opacity: _logoFade,
                  child: SlideTransition(
                    position: _logoSlide,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 42),
                      child: Image.asset(
                        'assets/logo.png',
                        height: 50,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => Text(
                          'Healthbook',
                          style: AppTheme.display(
                            fontSize: 34,
                            fontWeight: FontWeight.w700,
                            color: kIndigoDark,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                FadeTransition(
                  opacity: _taglineFade,
                  child: const Text(
                    'Smart care, effortlessly connected',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: kTextSub,
                      letterSpacing: 0.1,
                    ),
                  ),
                ),

                const Spacer(flex: 4),

                // Minimalist Animated ECG Heartbeat Pulse Sweep (modern & healthcare-native)
                FadeTransition(
                  opacity: _taglineFade,
                  child: Column(
                    children: [
                      SizedBox(
                        width: 148,
                        height: 36,
                        child: AnimatedBuilder(
                          animation: _pulseCtrl,
                          builder: (_, _) => CustomPaint(
                            painter: _EcgPulsePainter(progress: _pulseCtrl.value),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'PREPARING YOUR CLINIC',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: kTextMuted.withValues(alpha: 0.85),
                          letterSpacing: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 36),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Draws a crisp baseline ECG waveform with a luminous animated cornflower-blue pulse sweep
// custom Canvas painter — medical ECG heartbeat line er upor blue pulse sweep draw kore
class _EcgPulsePainter extends CustomPainter {
  final double progress;
  const _EcgPulsePainter({required this.progress});

  Path _buildWavePath(Size size) {
    final w = size.width;
    final mid = size.height * 0.56;
    final amp = size.height * 0.42;

    return Path()
      ..moveTo(0, mid)
      ..lineTo(w * 0.24, mid)
      // Gentle P wave
      ..quadraticBezierTo(w * 0.28, mid - amp * 0.28, w * 0.32, mid)
      ..lineTo(w * 0.38, mid)
      // Crisp QRS heartbeat spike
      ..lineTo(w * 0.42, mid + amp * 0.30)
      ..lineTo(w * 0.48, mid - amp)
      ..lineTo(w * 0.54, mid + amp * 0.52)
      ..lineTo(w * 0.58, mid)
      ..lineTo(w * 0.64, mid)
      // Soft T wave
      ..quadraticBezierTo(w * 0.70, mid - amp * 0.38, w * 0.76, mid)
      ..lineTo(w, mid);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = _buildWavePath(size);

    // Subtle soft-blue resting track
    final trackPaint = Paint()
      ..color = kPrimaryBlue.withValues(alpha: 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, trackPaint);

    // Animated luminous pulse segment sweeping left -> right
    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final PathMetric metric = metrics.first;
    final total = metric.length;

    const tailFraction = 0.42;
    final head = (progress * (1.0 + tailFraction)).clamp(0.0, 1.0 + tailFraction);
    final startLen = ((head - tailFraction) * total).clamp(0.0, total);
    final endLen = (head * total).clamp(0.0, total);

    if (endLen > startLen) {
      final activeSegment = metric.extractPath(startLen, endLen);
      final activePaint = Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x1A6B96FF), kPrimaryBlue],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(activeSegment, activePaint);

      // Soft glowing leading bead while inside the track
      if (head <= 1.0) {
        final tangent = metric.getTangentForOffset(endLen);
        if (tangent != null) {
          canvas.drawCircle(
            tangent.position,
            5.2,
            Paint()..color = kPrimaryBlue.withValues(alpha: 0.22),
          );
          canvas.drawCircle(
            tangent.position,
            2.6,
            Paint()..color = kPrimaryBlue,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _EcgPulsePainter old) => old.progress != progress;
}
