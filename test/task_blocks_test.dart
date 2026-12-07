import 'package:chrono/data/sample_data.dart';
import 'package:chrono/models/calendar_event.dart';
import 'package:chrono/screens/tasks_screen.dart';
import 'package:chrono/services/task_planner.dart';
import 'package:chrono/widgets/day_timeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// The tasks page keeps each task and its blocks in the calendar together
void main() {
  late List<CalendarEvent> eventsBefore;

  setUp(() {
    eventsBefore = List.of(myEvents);
    myTasks
      ..clear()
      ..addAll(sampleTasks());
  });
  tearDown(() {
    myEvents
      ..clear()
      ..addAll(eventsBefore);
  });

  Future<void> openTasks(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: TasksScreen()));
  }

  testWidgets('a task added on the task list waits for the plan button',
      (tester) async {
    await openTasks(tester);

    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Form'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Write essay');
    await tester.ensureVisible(find.text('Add task'));
    await tester.tap(find.text('Add task'));
    await tester.pumpAndSettle();

    final task = myTasks.firstWhere((task) => task.title == 'Write essay');
    expect(blocksOf(task), isEmpty);
    expect(find.widgetWithText(OutlinedButton, 'Plan'), findsWidgets);
  });

  testWidgets('an unplanned task says so, and its plan button plans it',
      (tester) async {
    await openTasks(tester);
    final task = myTasks.firstWhere((task) => !task.done);
    expect(blocksOf(task), isEmpty);
    expect(find.text('Not planned yet'), findsWidgets);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Plan').first);
    await tester.pumpAndSettle();

    expect(blocksOf(task), isNotEmpty);
    expect(find.textContaining('in the calendar'), findsOneWidget);
  });

  testWidgets('editing a task changes its blocks too', (tester) async {
    await openTasks(tester);
    final task = myTasks.firstWhere((task) => !task.done);
    planTask(task);
    await tester.pumpWidget(const MaterialApp(home: TasksScreen()));

    await tester.longPress(find.text(task.title));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, task.title),
      'Renamed task',
    );
    await tester.ensureVisible(find.text('Save changes'));
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    final edited = myTasks.firstWhere((t) => t.id == task.id);
    expect(blocksOf(edited), isNotEmpty);
    expect(
      blocksOf(edited).every((block) => block.title == 'Renamed task'),
      true,
    );
  });

  testWidgets('deleting a task removes its blocks, undo brings them back',
      (tester) async {
    await openTasks(tester);
    final task = myTasks.firstWhere((task) => !task.done);
    final planned = planTask(task).length;
    await tester.pumpWidget(const MaterialApp(home: TasksScreen()));

    await tester.drag(find.text(task.title), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(blocksOf(task), isEmpty);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(blocksOf(task).length, planned);
  });

  testWidgets('plan all puts every unplanned task in the calendar',
      (tester) async {
    await openTasks(tester);
    expect(find.text('Plan all'), findsOneWidget);

    await tester.tap(find.text('Plan all'));
    await tester.pumpAndSettle();

    // tasks with days left always fit. One due tomorrow may not, depending
    // on the time the test runs, and then the message says so
    final soon = DateTime.now().add(const Duration(days: 2));
    for (final task in myTasks.where((task) => !task.done)) {
      if (task.deadline == null || task.deadline!.isAfter(soon)) {
        expect(blocksOf(task), isNotEmpty, reason: task.title);
      }
    }
    final someDontFit = myTasks.any(
      (task) => !task.done && plannedMinutes(task) < task.minutes,
    );
    expect(find.textContaining('in the calendar'), findsOneWidget);
    expect(find.textContaining('fully fit'),
        someDontFit ? findsOneWidget : findsNothing);
  });

  testWidgets('editing a task that is not planned keeps it unplanned',
      (tester) async {
    await openTasks(tester);
    final task = myTasks.firstWhere((task) => !task.done);
    expect(blocksOf(task), isEmpty);

    await tester.longPress(find.text(task.title));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, task.title),
      'Renamed task',
    );
    await tester.ensureVisible(find.text('Save changes'));
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    expect(blocksOf(myTasks.firstWhere((t) => t.id == task.id)), isEmpty);
  });

  testWidgets('a block of a finished task is crossed out in the calendar',
      (tester) async {
    final task = myTasks.firstWhere((task) => !task.done);
    final block = planTask(task).first;
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(() => task.done = false);

    Widget dayOfBlock() => MaterialApp(
          home: Scaffold(
            body: DayTimeline(
              events: [block],
              onEventTap: (_) {},
            ),
          ),
        );

    await tester.pumpWidget(dayOfBlock());
    expect(isFinished(block), false);
    expect(find.byIcon(Icons.check_circle), findsNothing);

    task.done = true;
    await tester.pumpWidget(dayOfBlock());
    expect(isFinished(block), true);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(find.textContaining('finished'), findsOneWidget);
  });
}
