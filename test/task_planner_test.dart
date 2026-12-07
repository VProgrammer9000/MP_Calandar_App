import 'package:chrono/data/sample_data.dart';
import 'package:chrono/models/calendar_event.dart';
import 'package:chrono/models/task.dart';
import 'package:chrono/services/task_planner.dart';
import 'package:chrono/utils/dates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<CalendarEvent> eventsBefore;
  // starts tomorrow, so the time of day the test runs doesn't matter
  final tomorrow = addDays(dateOnly(DateTime.now()), 1);

  Task study({int minutes = 240}) => Task(
        title: 'Study',
        minutes: minutes,
        earliestStart: tomorrow,
        deadline: addDays(tomorrow, 5),
      );

  setUp(() {
    eventsBefore = List.of(myEvents);
    myEvents.clear();
  });
  tearDown(() {
    myEvents
      ..clear()
      ..addAll(eventsBefore);
  });

  test('planning a task makes blocks that point back to it', () {
    final task = study();
    final blocks = planTask(task);

    expect(blocks, isNotEmpty);
    expect(blocks.every((block) => block.taskId == task.id), true);
    expect(plannedMinutes(task), 240);
    expect(blocksOf(task).length, blocks.length);
  });

  test('planning again only plans what is missing', () {
    final task = study();
    planTask(task);
    expect(planTask(task), isEmpty);
    expect(plannedMinutes(task), 240);
  });

  test('a done task is not planned', () {
    final task = study()..done = true;
    expect(planTask(task), isEmpty);
  });

  test('after an edit the future blocks are planned again', () {
    final task = study();
    planTask(task);

    final shorter = Task(
      id: task.id,
      title: 'Study for the exam',
      minutes: 60,
      earliestStart: tomorrow,
      deadline: addDays(tomorrow, 5),
    );
    replanTask(shorter);

    expect(plannedMinutes(shorter), 60);
    expect(
      blocksOf(shorter).every((block) => block.title == 'Study for the exam'),
      true,
    );
  });

  test('removing a task takes its blocks out and gives them back', () {
    final task = study();
    planTask(task);
    final other = CalendarEvent(
      title: 'Lecture',
      start: tomorrow.add(const Duration(hours: 23)),
      end: tomorrow.add(const Duration(hours: 24)),
    );
    myEvents.add(other);

    final removed = removeBlocks(task);
    expect(removed, isNotEmpty);
    expect(blocksOf(task), isEmpty);
    // other events stay
    expect(myEvents, [other]);
  });
}
