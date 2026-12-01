import 'package:chrono/data/sample_data.dart';
import 'package:chrono/screens/tasks_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    myTasks
      ..clear()
      ..addAll(sampleTasks());
  });

  testWidgets('holding a task opens it filled in, and saving changes it',
      (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: TasksScreen()));

    final task = myTasks.first;
    task.done = true;
    final oldTitle = task.title;

    await tester.longPress(find.text(oldTitle));
    await tester.pumpAndSettle();

    // the form is filled in with the task
    expect(find.text('Save changes'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, oldTitle), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, oldTitle),
      'Renamed task',
    );
    await tester.ensureVisible(find.text('Save changes'));
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    expect(find.text('Renamed task'), findsOneWidget);
    expect(find.text(oldTitle), findsNothing);
    // same task, still done
    expect(myTasks.first.id, task.id);
    expect(myTasks.first.done, true);
  });
}
