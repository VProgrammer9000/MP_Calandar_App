import 'package:chrono/screens/add_task_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('opens on the form, then text prompt and photo',
      (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: AddTaskScreen()));
    expect(find.text('Add to my week'), findsOneWidget);
    expect(find.text('earliest start'), findsOneWidget);

    // the tabs are in this order
    final form = tester.getCenter(find.text('Form')).dx;
    final prompt = tester.getCenter(find.text('Text prompt')).dx;
    final photo = tester.getCenter(find.text('Photo')).dx;
    expect(form < prompt && prompt < photo, isTrue);

    await tester.tap(find.text('Text prompt'));
    await tester.pumpAndSettle();
    expect(find.text('Read it & find slots'), findsOneWidget);

    await tester.tap(find.text('Gym 3x this week'));
    await tester.pump();
    expect(
      tester.widget<TextFormField>(find.byType(TextFormField)).controller!.text,
      'Gym 3x this week',
    );
  });

  testWidgets('add by form needs a title', (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: AddTaskScreen()));

    await tester.dragUntilVisible(
      find.text('Add task'),
      find.byType(SingleChildScrollView),
      const Offset(0, -200),
    );
    await tester.tap(find.text('Add task'));
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.text('Give it a title'),
      find.byType(SingleChildScrollView),
      const Offset(0, 200),
    );
    expect(find.text('Give it a title'), findsOneWidget);
  });

  testWidgets('a fixed task asks for its start time instead of a deadline',
      (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: AddTaskScreen()));
    await tester.enterText(find.byType(TextFormField).first, 'Meeting');
    await tester.dragUntilVisible(
      find.text('Fixed'),
      find.byType(SingleChildScrollView),
      const Offset(0, -200),
    );
    await tester.tap(find.text('Fixed'));
    await tester.pumpAndSettle();

    expect(find.text('deadline'), findsNothing);
    expect(find.text('split into'), findsNothing);

    await tester.dragUntilVisible(
      find.text('Add task'),
      find.byType(SingleChildScrollView),
      const Offset(0, -200),
    );
    await tester.tap(find.text('Add task'));
    await tester.pumpAndSettle();

    // it stays open until a start is picked
    expect(find.byType(AddTaskScreen), findsOneWidget);
    await tester.dragUntilVisible(
      find.text('Pick when it is'),
      find.byType(SingleChildScrollView),
      const Offset(0, 200),
    );
    expect(find.text('start'), findsOneWidget);
  });

  testWidgets('a task length outside 0.1 to 24 hours is not accepted',
      (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: AddTaskScreen()));
    final length = find.byType(TextFormField).at(5);
    await tester.dragUntilVisible(
        length, find.byType(SingleChildScrollView), const Offset(0, -200));
    await tester.enterText(length, '500');
    await tester.dragUntilVisible(find.text('Add task'),
        find.byType(SingleChildScrollView), const Offset(0, -200));
    await tester.tap(find.text('Add task'));
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(find.text('Hours, 0.1 to 24'),
        find.byType(SingleChildScrollView), const Offset(0, 200));
    expect(find.text('Hours, 0.1 to 24'), findsOneWidget);
  });

  testWidgets('the add page fits in landscape with the keyboard open',
      (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 200);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: AddTaskScreen()));
    await tester.pumpAndSettle();
    // the title is hidden, so nothing overflows
    expect(find.text('Add to my week'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
