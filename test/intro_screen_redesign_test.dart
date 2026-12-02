import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healthbook_test/main.dart';
import 'package:healthbook_test/screens/login_screen.dart';
import 'package:healthbook_test/screens/register_screen.dart';

void main() {
  Widget createIntroScreen() => const MaterialApp(home: IntroScreen());

  testWidgets('IntroScreen renders slide 1 without logo, with Skip, Continue, and Log in', (tester) async {
    await tester.pumpWidget(createIntroScreen());
    expect(find.byType(Logo), findsNothing);
    expect(find.text('Skip'), findsOneWidget);
    expect(find.textContaining('Find verified'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
    expect(find.textContaining('Already have an account?'), findsOneWidget);
  });

  testWidgets('Continue steps through all 3 slides and opens RegisterScreen on Get Started', (tester) async {
    await tester.pumpWidget(createIntroScreen());

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Prescriptions & labs'), findsOneWidget);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Book & pay'), findsOneWidget);
    expect(find.text('Skip'), findsNothing);
    expect(find.text('Get Started'), findsOneWidget);

    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();
    expect(find.byType(RegisterScreen), findsOneWidget);
  });

  testWidgets('Skip jumps to final slide and Log in opens LoginScreen', (tester) async {
    await tester.pumpWidget(createIntroScreen());

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Book & pay'), findsOneWidget);

    await tester.tap(find.textContaining('Already have an account?'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
  });
}
