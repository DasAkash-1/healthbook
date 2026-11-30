import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'utils/app_colors.dart';

// app open korle ei splash screen ta age dekhabe, image load hole nextScreen e jabe
class SplashScreen extends StatefulWidget {
  final Widget nextScreen;
  final Duration minimumDisplayTime;
  final Duration maximumWaitTime;
  final Future<void> Function(BuildContext context)? loadTask;

  const SplashScreen({
    super.key,
    required this.nextScreen,
    this.minimumDisplayTime = const Duration(milliseconds: 2500),
    this.maximumWaitTime = const Duration(seconds: 6),
    this.loadTask,
  });

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _logoFade;
  late final Animation<double> _logoScale;
  late final Animation<double> _titleFade;
  late final Animation<double> _dotsFade;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _logoFade = CurvedAnimation(parent: _ctrl, curve: const Interval(0.0, 0.55, curve: Curves.easeOut));
    _logoScale = Tween(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _ctrl, curve: const Interval(0.0, 0.55, curve: Curves.easeOutBack)),
    );
    _titleFade = CurvedAnimation(parent: _ctrl, curve: const Interval(0.35, 0.85, curve: Curves.easeOut));
    _dotsFade = CurvedAnimation(parent: _ctrl, curve: const Interval(0.6, 1.0, curve: Curves.easeOut));

    _ctrl.forward();
    WidgetsBinding.instance.addPostFrameCallback((_) => _waitAndProceed());
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _waitAndProceed() async {
    if (!mounted) return;
    final minTime = Future<void>.delayed(widget.minimumDisplayTime);
    final loading = _runLoadTask().timeout(widget.maximumWaitTime, onTimeout: () {});
    await Future.wait([minTime, loading]);
    if (!mounted) return;

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, _, _) => widget.nextScreen,
        transitionDuration: const Duration(milliseconds: 500),
        transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  Future<void> _runLoadTask() async {
    try {
      await widget.loadTask?.call(context);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kCanvas,
      body: Stack(
        children: [
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FadeTransition(
                  opacity: _logoFade,
                  child: ScaleTransition(
                    scale: _logoScale,
                    child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: kCard,
                        shape: BoxShape.circle,
                        border: Border.all(color: kBorder, width: 1.5),
                        boxShadow: [
                          BoxShadow(
                            color: kPrimaryBlue.withValues(alpha: 0.12),
                            blurRadius: 28,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Image.asset('assets/caduceus.png', height: 112),
                    ),
                  ),
                ),
                const SizedBox(height: 26),
                FadeTransition(
                  opacity: _titleFade,
                  child: const Text(
                    'Healthbook',
                    style: TextStyle(
                      fontSize: 38,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -1.0,
                      color: kTextDark,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                FadeTransition(
                  opacity: _titleFade,
                  child: const Text(
                    'Smart Care & Appointments',
                    style: TextStyle(fontSize: 14, color: kTextSub, fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            bottom: 58,
            left: 0,
            right: 0,
            child: FadeTransition(opacity: _dotsFade, child: const _PulsingDots()),
          ),
        ],
      ),
    );
  }
}

// niche 5 ta blue dot wave kore pulse kore
class _PulsingDots extends StatefulWidget {
  const _PulsingDots();

  @override
  State<_PulsingDots> createState() => _PulsingDotsState();
}

class _PulsingDotsState extends State<_PulsingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(5, (i) {
          final t = (_c.value - i * 0.1) % 1.0;
          final w = t < 0.6 ? math.sin(math.pi * t / 0.6) : 0.0;
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 5),
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: kPrimaryBlue.withValues(alpha: 0.3 + 0.7 * w),
            ),
          );
        }),
      ),
    );
  }
}
