////
// [main.dart] app er main entry point — Firebase init, startup session restore ar 3-slide onboarding (IntroScreen)
//
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'firebase_options.dart';
import 'models/app_models.dart';
import 'screens/doctor_home_page.dart';
import 'screens/home_page.dart';
import 'screens/login_screen.dart';
import 'screens/register_screen.dart';
import 'services/auth_service.dart';
import 'splash_screen.dart';
import 'theme/app_theme.dart';
import 'utils/app_colors.dart';
import 'widgets/app_ui.dart';

////
// app start hole age Flutter engine ar Firebase initialize kore, tarpor MyApp run kore
//
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(kWhiteBars);
  // SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
  //   statusBarColor: Colors.white,
  //   statusBarIconBrightness: Brightness.dark,
  //   statusBarBrightness: Brightness.light, // iOS
  //   systemNavigationBarColor: Colors.white,
  //   systemNavigationBarDividerColor: Colors.white,
  //   systemNavigationBarIconBrightness: Brightness.dark,
  //   systemNavigationBarContrastEnforced: false,
  // ));
  // demo mode e firebase fail holeo app jate smooth chole tai try-catch dilam
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (_) {
    if (!kUseDemoMode) rethrow;
  }
  runApp(const MyApp());
}

////
// app startup: asset preload + saved Firebase login session ek sathe restore kore
//
Future<void> _startupLoad(BuildContext context) async {
  const paths = [
    'assets/img_onboard1.png',
    'assets/img_onboard2.png',
    'assets/img_onboard3.png',
    'assets/logo.png',
    'assets/doctors/doc_sarah.jpg',
    'assets/doctors/doc_karim.jpg',
    'assets/doctors/doc_nusrat.jpg',
  ];
  await Future.wait([
    for (final p in paths) precacheImage(AssetImage(p), context, onError: (_, _) {}),
    authService.restoreSession(),
  ]);
}

// login thakle direct HomePage / DoctorHomePage, na thakle IntroScreen e pathay
Widget _initialScreen() {
  final user = authService.currentUser;
  if (user == null) return const IntroScreen();
  return user.role == UserRole.doctor ? const DoctorHomePage() : const HomePage();
}
//

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Healthbook',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,

        builder: (context, child) { //// app content scale, texts were small in device, try adjusting minScaleFactor
          final mq = MediaQuery.of(context);
          return MediaQuery(
            data: mq.copyWith(
              textScaler: mq.textScaler.clamp(minScaleFactor: 1.05, maxScaleFactor: 1.2), // min 1.0 or 1.05
            ),
            child: child!,
          );
        },

        home: const SplashScreen(
          nextScreen: IntroScreen(),
          nextScreenBuilder: _initialScreen,
          loadTask: _startupLoad,
        ),
      );
}

// Clean 3-screen onboarding using pre-rendered static visuals (no top logo, spacious iOS feel)
// 3-slide onboarding screen — prothom bar app open korle dekhay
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
      image: 'assets/img_onboard1.png',
      title: 'Find verified\ndoctors nearby.',
      subtitle: 'Locate trusted specialists and pick your consultation slot with ease.',
      cta: 'Continue',
    ),
    (
      image: 'assets/img_onboard2.png',
      title: 'Prescriptions & labs,\nin one place.',
      subtitle: 'Receive digital prescriptions and secure lab results instantly.',
      cta: 'Continue',
    ),
    (
      image: 'assets/img_onboard3.png',
      title: 'Book & pay\nin seconds.',
      subtitle: 'Zero hassle, multiple secure payment methods with instant confirmation.',
      cta: 'Get Started',
    ),
  ];

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  ////
  // slide navigation logic (last slide e RegisterScreen e replace kore)
  //
  void _next() {
    if (_idx < _slides.length - 1) {
      _pageCtrl.nextPage(duration: const Duration(milliseconds: 360), curve: Curves.easeOutCubic);
    } else {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const RegisterScreen()));
    }
  }

  // IntroScreen stack e na rekhe direct LoginScreen e replace kore
  void _openLogin() =>
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));

  @override
  Widget build(BuildContext context) {
    final isLast = _idx == _slides.length - 1;
    final s = _slides[_idx];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: kCard,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: kCard,
        body: SafeArea(
          child: Column(
            children: [
              // minimal top bar — logo chara sudhu subtle Skip button
              SizedBox(
                height: 44,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (!isLast)
                        TextButton(
                          onPressed: () => _pageCtrl.animateToPage(
                            _slides.length - 1,
                            duration: const Duration(milliseconds: 380),
                            curve: Curves.easeOutCubic,
                          ),
                          child: const Text('Skip', style: TextStyle(color: kTextSub, fontSize: 14, fontWeight: FontWeight.w600)),
                        ),
                    ],
                  ),
                ),
              ),

              // 3 static hero visual slides + copy
              Expanded(
                child: PageView.builder(
                  controller: _pageCtrl,
                  itemCount: _slides.length,
                  onPageChanged: (i) => setState(() => _idx = i),
                  itemBuilder: (_, i) => _OnboardSlide(
                    imagePath: _slides[i].image,
                    title: _slides[i].title,
                    subtitle: _slides[i].subtitle,
                  ),
                ),
              ),

              // pill dots + primary CTA + Log in link
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 6, 24, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _PillDots(
                      count: _slides.length,
                      active: _idx,
                      onSelect: (i) => _pageCtrl.animateToPage(i, duration: const Duration(milliseconds: 340), curve: Curves.easeOutCubic),
                    ),
                    const SizedBox(height: 18),
                    ////
                    // onboarding primary CTA (Continue -> obsidian glass, Get Started -> cobalt blue)
                    //
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _next,
                        style: isLast
                            ? ElevatedButton.styleFrom(
                                backgroundColor: kPrimaryBlue,
                                foregroundColor: Colors.white,
                                minimumSize: const Size(0, 54),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                              )
                            : obsidianButtonStyle(minHeight: 54, radius: 28),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(s.cta, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                            if (!isLast) ...[
                              const SizedBox(width: 8),
                              const Icon(CupertinoIcons.arrow_right, size: 17),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    TextButton(
                      onPressed: _openLogin,
                      child: const Text.rich(
                        TextSpan(
                          text: 'Already have an account? ',
                          style: TextStyle(color: kTextSub, fontSize: 13.5, fontWeight: FontWeight.w500),
                          children: [
                            TextSpan(text: 'Log in', style: TextStyle(color: kTextDark, fontWeight: FontWeight.w700)),
                          ],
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

// ekta onboarding slide er image, title ar subtitle layout
class _OnboardSlide extends StatelessWidget {
  final String imagePath;
  final String title;
  final String subtitle;

  const _OnboardSlide({required this.imagePath, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Image.asset(
                  imagePath,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                  errorBuilder: (_, _, _) => const Icon(CupertinoIcons.heart_circle, size: 72, color: kPrimaryBlue),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppTheme.display(fontSize: 29, fontWeight: FontWeight.w700, color: kTextDark, height: 1.14, letterSpacing: -0.7),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                subtitle,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: kTextSub, fontSize: 14, height: 1.44),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      );
}

// onboarding slide er niche active cobalt pill indicator dot
class _PillDots extends StatelessWidget {
  final int count;
  final int active;
  final ValueChanged<int> onSelect;

  const _PillDots({required this.count, required this.active, required this.onSelect});

  @override
  Widget build(BuildContext context) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(count, (i) {
          final sel = i == active;
          return GestureDetector(
            onTap: () => onSelect(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: sel ? 24 : 7,
              height: 7,
              decoration: BoxDecoration(color: sel ? kPrimaryBlue : kBorder, borderRadius: BorderRadius.circular(10)),
            ),
          );
        }),
      );
}

// splash_screen.dart e use hoy tai export rakhlam
class Logo extends StatelessWidget {
  final double height;
  const Logo({super.key, this.height = 40});

  @override
  Widget build(BuildContext context) => Image.asset('assets/logo.png', height: height);
}
