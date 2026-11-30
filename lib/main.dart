import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';

import 'firebase_options.dart';
import 'screens/login_screen.dart';
import 'screens/register_screen.dart';
import 'services/auth_service.dart' show kUseDemoMode;
import 'splash_screen.dart';
import 'theme/app_theme.dart';
import 'utils/app_colors.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // demo mode e firebase fail holeo app jate smooth chole tai try-catch dilam
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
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

// onboarding screen (light illustration top + obsidian bottom sheet + blue button)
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
    final slide = _slides[_idx];
    final isLast = _idx == _slides.length - 1;

    return Scaffold(
      backgroundColor: kObsidian,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // upore clean white illustration card
            Expanded(
              flex: 11,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                child: Container(
                  decoration: BoxDecoration(
                    color: kCanvas,
                    borderRadius: BorderRadius.circular(32),
                  ),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 14, 12, 0),
                        child: Row(
                          children: [
                            const Logo(height: 28),
                            const Spacer(),
                            if (!isLast)
                              TextButton(
                                onPressed: () => _pageCtrl.animateToPage(
                                  _slides.length - 1,
                                  duration: const Duration(milliseconds: 420),
                                  curve: Curves.easeOutCubic,
                                ),
                                child: const Text('Skip', style: TextStyle(color: kTextSub)),
                              ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: PageView.builder(
                          controller: _pageCtrl,
                          itemCount: _slides.length,
                          onPageChanged: (i) => setState(() => _idx = i),
                          itemBuilder: (_, i) => IntroComponent(
                            title: _slides[i].title,
                            description: _slides[i].desc,
                            imagePath: _slides[i].image,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // niche obsidian dark panel + indicator + blue CTA button
            Expanded(
              flex: 9,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          slide.tag,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.6),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.1,
                          ),
                        ),
                        const Spacer(),
                        SmoothPageIndicator(
                          controller: _pageCtrl,
                          count: _slides.length,
                          effect: ExpandingDotsEffect(
                            dotHeight: 6,
                            dotWidth: 6,
                            expansionFactor: 3.2,
                            spacing: 6,
                            dotColor: Colors.white.withValues(alpha: 0.25),
                            activeDotColor: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      slide.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        height: 1.15,
                      ),
                    ),
                    Text(
                      slide.highlight,
                      style: const TextStyle(
                        color: kPrimaryBlue,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      slide.desc,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.72),
                        fontSize: 13.5,
                        height: 1.4,
                      ),
                    ),
                    const Spacer(),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _next,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(isLast ? 'Get Started' : 'Continue'),
                            const SizedBox(width: 8),
                            const Icon(CupertinoIcons.chevron_right, size: 17),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Center(
                      child: TextButton(
                        onPressed: _openLogin,
                        child: Text(
                          'Already have an account? Log in',
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.85)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class IntroComponent extends StatelessWidget {
  final String title;
  final String description;
  final String imagePath;

  const IntroComponent({
    super.key,
    required this.title,
    required this.description,
    required this.imagePath,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Image.asset(imagePath, fit: BoxFit.contain),
    );
  }
}

class Logo extends StatelessWidget {
  final double height;
  const Logo({super.key, this.height = 40});

  @override
  Widget build(BuildContext context) => Image.asset('assets/logo.png', height: height);
}
