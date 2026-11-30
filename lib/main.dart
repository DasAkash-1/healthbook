import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'firebase_options.dart';
import 'screens/login_screen.dart';
import 'screens/register_screen.dart';
import 'services/auth_service.dart' show kUseDemoMode;
import 'splash_screen.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // demo mode e firebase fail holeo app jate smooth chole tai try-catch dilam
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    if (!kUseDemoMode) rethrow;
  }
  runApp(const MyApp());
}

// splash cholte cholte intro image gula age theke cache kore rakhchi
Future<void> _preloadIntroAssets(BuildContext context) async {
  const paths = [
    'assets/img_1.png',
    'assets/img_2.png',
    'assets/img_3.png',
    'assets/img_4.png',
    'assets/logo.png',
    'assets/doctors/doc_sarah.jpg',
    'assets/doctors/doc_karim.jpg',
    'assets/doctors/doc_nusrat.jpg',
    'assets/doctors/doc_demo.jpg',
  ];
  await Future.wait([
    for (final p in paths)
      precacheImage(AssetImage(p), context, onError: (_, _) {}),
  ]);
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Healthbook',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const SplashScreen(
        nextScreen: IntroScreen(),
        loadTask: _preloadIntroAssets,
      ),
    );
  }
}

// Minimalist light mode onboarding screen
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key});

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
  final _pageCtrl = PageController();
  int _idx = 0;

  static const _slides = [
    (
      tag: 'YOUR HEALTH HUB',
      title: 'Book your Doctor',
      highlight: 'anytime.',
      desc: 'Find verified specialists, pick 20-minute slots, and manage visits effortlessly.',
      image: 'assets/img_1.png',
    ),
    (
      tag: 'INSTANT CHECKOUT',
      title: 'Pay securely with',
      highlight: 'bKash & Card.',
      desc: 'Digital receipts with automatic refunds if an appointment is cancelled.',
      image: 'assets/img_2.png',
    ),
    (
      tag: 'SMART RECORDS',
      title: 'Track Prescriptions',
      highlight: '& Lab Tests.',
      desc: 'Dose reminders, checkup reports, BMI tools, and emergency medical card in one place.',
      image: 'assets/img_3.png',
    ),
    (
      tag: 'VERIFIED ACCESS',
      title: 'Ready to Start',
      highlight: 'with Email OTP?',
      desc: 'Create your patient or doctor account securely in under a minute.',
      image: 'assets/img_4.png',
    ),
  ];

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  void _next() {
    if (_idx < _slides.length - 1) {
      _pageCtrl.nextPage(
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
      );
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const RegisterScreen()),
      );
    }
  }

  void _openLogin() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _idx == _slides.length - 1;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Color(0xFFF5F7FA),
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F7FA),
        body: SafeArea(
          child: Column(
            children: [
              // 1. Top Bar: Logo & Skip
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 16, 4),
                child: Row(
                  children: [
                    const Logo(height: 28),
                    const Spacer(),
                    if (!isLast)
                      TextButton(
                        onPressed: () => _pageCtrl.animateToPage(
                          _slides.length - 1,
                          duration: const Duration(milliseconds: 400),
                          curve: Curves.easeOutCubic,
                        ),
                        child: const Text(
                          'Skip',
                          style: TextStyle(
                            color: Color(0xFF6B7280),
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // 2 & 3. Hero Illustration & Typography area
              Expanded(
                child: PageView.builder(
                  controller: _pageCtrl,
                  itemCount: _slides.length,
                  onPageChanged: (i) => setState(() => _idx = i),
                  itemBuilder: (_, i) => IntroComponent(
                    title: _slides[i].title,
                    highlight: _slides[i].highlight,
                    description: _slides[i].desc,
                    imagePath: _slides[i].image,
                  ),
                ),
              ),

              // 4 & 5. Numbered step indicators, circular CTA button & login link
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Numbered Page Indicator
                    NumberedPageIndicator(
                      count: _slides.length,
                      currentIndex: _idx,
                      onPageSelected: (page) => _pageCtrl.animateToPage(
                        page,
                        duration: const Duration(milliseconds: 380),
                        curve: Curves.easeOutCubic,
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Circular Next Button
                    GestureDetector(
                      onTap: _next,
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: const Color(0xFF1D5BD6),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF1D5BD6)
                                  .withValues(alpha: 0.35),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Center(
                          child: Icon(
                            Icons.arrow_forward_rounded,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 8),

                    // Log in text button
                    TextButton(
                      onPressed: _openLogin,
                      child: const Text(
                        'Already have an account? Log in',
                        style: TextStyle(
                          color: Color(0xFF6B7280),
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class IntroComponent extends StatelessWidget {
  final String title;
  final String highlight;
  final String description;
  final String imagePath;

  const IntroComponent({
    super.key,
    required this.title,
    required this.highlight,
    required this.description,
    required this.imagePath,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Hero Illustration directly on light background
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: Image.asset(imagePath, fit: BoxFit.contain),
          ),
        ),
        const SizedBox(height: 12),
        // Headline
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            '$title\n$highlight',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF111827),
              fontSize: 27,
              fontWeight: FontWeight.w800,
              height: 1.2,
              letterSpacing: -0.4,
            ),
          ),
        ),
        const SizedBox(height: 10),
        // Subtitle
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            description,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF6B7280),
              fontSize: 14.5,
              fontWeight: FontWeight.w400,
              height: 1.45,
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class NumberedPageIndicator extends StatelessWidget {
  final int count;
  final int currentIndex;
  final ValueChanged<int>? onPageSelected;

  const NumberedPageIndicator({
    super.key,
    required this.count,
    required this.currentIndex,
    this.onPageSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(count, (index) {
        final isActive = index == currentIndex;
        final size = isActive ? 28.0 : 22.0;
        final borderColor = isActive
            ? const Color(0xFF1F2937)
            : const Color(0xFF9CA3AF);
        final textColor = isActive
            ? const Color(0xFF1F2937)
            : const Color(0xFF9CA3AF);

        return GestureDetector(
          onTap: onPageSelected != null ? () => onPageSelected!(index) : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            margin: const EdgeInsets.symmetric(horizontal: 5),
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: borderColor,
                width: isActive ? 1.5 : 1.0,
              ),
              color: Colors.transparent,
            ),
            child: Center(
              child: Text(
                '${index + 1}',
                style: TextStyle(
                  color: textColor,
                  fontSize: isActive ? 12 : 10,
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}

class Logo extends StatelessWidget {
  final double height;
  const Logo({super.key, this.height = 40});

  @override
  Widget build(BuildContext context) =>
      Image.asset('assets/logo.png', height: height);
}
