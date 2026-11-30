import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:healthbook_test/main.dart';
import 'package:healthbook_test/screens/login_screen.dart';
import 'package:healthbook_test/screens/register_screen.dart';

void main() {
  Widget createIntroScreen() {
    return const MaterialApp(
      home: IntroScreen(),
    );
  }

  testWidgets(
      'IntroScreen renders light mode background, top bar, and initial slide content',
      (WidgetTester tester) async {
    await tester.pumpWidget(createIntroScreen());

    // Verify top bar brand logo and skip button
    expect(find.byType(Logo), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);

    // Verify slide 1 headline and subtitle
    expect(find.textContaining('Book your Doctor'), findsOneWidget);
    expect(find.textContaining('anytime.'), findsOneWidget);
    expect(
      find.text(
          'Find verified specialists, pick 20-minute slots, and manage visits effortlessly.'),
      findsOneWidget,
    );

    // Verify NumberedPageIndicator rendered with 4 items
    expect(find.byType(NumberedPageIndicator), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);

    // Verify circular next button (Icon arrow forward) and login link
    expect(find.byIcon(Icons.arrow_forward_rounded), findsOneWidget);
    expect(find.text('Already have an account? Log in'), findsOneWidget);
  });

  testWidgets(
      'Next button advances through slides and navigates to RegisterScreen on final page',
      (WidgetTester tester) async {
    await tester.pumpWidget(createIntroScreen());

    // Page 1 -> tap next -> Page 2
    await tester.tap(find.byIcon(Icons.arrow_forward_rounded));
    await tester.pumpAndSettle();
    expect(find.textContaining('Pay securely with'), findsOneWidget);

    // Page 2 -> tap next -> Page 3
    await tester.tap(find.byIcon(Icons.arrow_forward_rounded));
    await tester.pumpAndSettle();
    expect(find.textContaining('Track Prescriptions'), findsOneWidget);

    // Page 3 -> tap next -> Page 4
    await tester.tap(find.byIcon(Icons.arrow_forward_rounded));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ready to Start'), findsOneWidget);
    // On page 4 (last page), Skip button should not be present
    expect(find.text('Skip'), findsNothing);

    // Page 4 -> tap next -> RegisterScreen
    await tester.tap(find.byIcon(Icons.arrow_forward_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(RegisterScreen), findsOneWidget);
  });

  testWidgets('Skip button jumps directly to the last slide',
      (WidgetTester tester) async {
    await tester.pumpWidget(createIntroScreen());

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Ready to Start'), findsOneWidget);
    expect(find.text('Skip'), findsNothing);
  });

  testWidgets('Login button navigates to LoginScreen',
      (WidgetTester tester) async {
    await tester.pumpWidget(createIntroScreen());

    await tester.tap(find.text('Already have an account? Log in'));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
  });
}
