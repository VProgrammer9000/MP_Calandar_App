import 'dart:io';

import 'package:chrono/main.dart';
import 'package:chrono/screens/calendar_screen.dart';
import 'package:chrono/screens/onboarding_screen.dart';
import 'package:chrono/services/account_service.dart';
import 'package:chrono/services/storage_service.dart';
import 'package:chrono/widgets/day_timeline.dart';
import 'package:chrono/widgets/month_grid.dart';
import 'package:chrono/widgets/week_timeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory folder;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('chrono_widget');
    storageFolder = folder;
  });

  tearDown(() async {
    await logOut();
    storageFolder = null;
    folder.deleteSync(recursive: true);
  });

  void phoneSize(WidgetTester tester) {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  // the accounts are saved in real files, which only finish in real time.
  // Each file is one step, so keep waiting until the spinner is gone.
  Future<void> tapAndWait(WidgetTester tester, Finder button) async {
    await tester.ensureVisible(button);
    await tester.tap(button);
    for (var i = 0; i < 100; i++) {
      await tester.runAsync(
          () => Future.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
    }
    await tester.pumpAndSettle();
  }

  testWidgets('goes from onboarding to sign up to the tabs', (tester) async {
    phoneSize(tester);

    await tester.pumpWidget(const ChronoApp());
    expect(find.text('Tell it what you need to do.'), findsOneWidget);

    // three onboarding steps
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('It finds the time for you.'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);

    // empty fields should not log in
    await tapAndWait(tester, find.widgetWithText(FilledButton, 'Log in').last);
    expect(find.text('Enter your email'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Sign up'));
    await tester.pumpAndSettle();
    expect(find.text('Create an account'), findsOneWidget);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Anna');
    await tester.enterText(fields.at(1), 'anna@test.com');
    await tester.enterText(fields.at(2), 'secret1');
    await tester.enterText(fields.at(3), 'secret2');
    final createButton = find.widgetWithText(FilledButton, 'Create account');
    await tapAndWait(tester, createButton);
    expect(find.text('The passwords are not the same'), findsOneWidget);

    await tester.enterText(fields.at(3), 'secret1');
    await tapAndWait(tester, createButton);

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(SegmentedButton<CalendarView>), findsOneWidget);
    expect(find.byType(DayTimeline), findsOneWidget);

    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    expect(find.byType(WeekTimeline), findsOneWidget);
    expect(find.textContaining('WEEK '), findsOneWidget);

    await tester.tap(find.text('Month'));
    await tester.pumpAndSettle();
    expect(find.byType(MonthGrid), findsOneWidget);

    await tester.tap(find.text('Tasks'));
    await tester.pumpAndSettle();
    expect(find.text('All'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsWidgets);
  });

  testWidgets('log in shows why it did not work', (tester) async {
    phoneSize(tester);
    await tester.runAsync(() async {
      await signUp(name: 'Anna', email: 'anna@test.com', password: 'secret1');
      await logOut();
    });

    await tester.pumpWidget(const ChronoApp());
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    final loginButton = find.widgetWithText(FilledButton, 'Log in').last;
    await tester.enterText(fields.at(0), 'nobody@test.com');
    await tester.enterText(fields.at(1), 'secret1');
    await tapAndWait(tester, loginButton);
    expect(find.textContaining('no account with this email'), findsOneWidget);

    await tester.enterText(fields.at(0), 'anna@test.com');
    await tester.enterText(fields.at(1), 'wrong1');
    await tapAndWait(tester, loginButton);
    expect(find.textContaining('Wrong password'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    await tester.enterText(fields.at(1), 'secret1');
    await tapAndWait(tester, loginButton);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('skip login goes straight to the tabs', (tester) async {
    phoneSize(tester);
    await tester.pumpWidget(const ChronoApp());
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    final skipButton = find.text('Skip login');
    await tester.ensureVisible(skipButton);
    await tester.tap(skipButton);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('opens the tabs when still logged in', (tester) async {
    phoneSize(tester);
    await tester.pumpWidget(const ChronoApp(loggedIn: true));
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('onboarding fits in landscape', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: OnboardingScreen()));
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(find.text('Skip'), 100);
    expect(find.text('Skip'), findsOneWidget);
  });
}
