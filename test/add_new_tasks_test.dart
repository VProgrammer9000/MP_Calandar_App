import 'package:chrono/data/sample_data.dart';
import 'package:chrono/models/calendar_event.dart';
import 'package:chrono/models/task.dart';
import 'package:chrono/models/task_draft.dart';
import 'package:chrono/services/task_planner.dart';
import 'package:chrono/utils/dates.dart';
import 'package:flutter_test/flutter_test.dart';

// The add page is the same from the calendar and the task list, and both use
// addNewTasks for what it gives back
void main() {
  late List<CalendarEvent> eventsBefore;
  late List<Task> tasksBefore;
  final tomorrow = addDays(dateOnly(DateTime.now()), 1);

  setUp(() {
    eventsBefore = List.of(myEvents);
    tasksBefore = List.of(myTasks);
    myEvents.clear();
    myTasks.clear();
  });
  tearDown(() {
    myEvents
      ..clear()
      ..addAll(eventsBefore);
    myTasks
      ..clear()
      ..addAll(tasksBefore);
  });

  test('a draft from the form becomes a task with blocks', () {
    final tasks = addNewTasks(
      TaskDraft(
        title: 'Study',
        length: const Duration(hours: 2),
        earliestStart: tomorrow,
        deadline: addDays(tomorrow, 3),
      ),
      plan: true,
    );

    expect(tasks.single.title, 'Study');
    expect(myTasks.first, tasks.single);
    expect(plannedMinutes(tasks.single), 120);
  });

  test('without plan the task is only added to the list', () {
    final tasks = addNewTasks(const TaskDraft(title: 'Study'));

    expect(myTasks.single, tasks.single);
    expect(blocksOf(tasks.single), isEmpty);
  });

  test('a fixed draft is one block at its start', () {
    final start = tomorrow.add(const Duration(hours: 10));
    final tasks = addNewTasks(
      TaskDraft(
        title: 'Meeting',
        length: const Duration(hours: 1),
        earliestStart: start,
        fixed: true,
      ),
      plan: true,
    );

    final blocks = blocksOf(tasks.single);
    expect(blocks.single.start, start);
    expect(blocks.single.end, start.add(const Duration(hours: 1)));
  });

  test('blocks the text prompt already added are not planned twice', () {
    final start = tomorrow.add(const Duration(hours: 9));
    const draft = TaskDraft(id: 'task-1', title: 'Gym');
    myEvents.add(CalendarEvent(
      taskId: 'task-1',
      title: 'Gym',
      start: start,
      end: start.add(const Duration(hours: 1)),
    ));

    addNewTasks(draft);
    expect(myEvents.length, 1);
    expect(myTasks.single.id, 'task-1');
  });

  test('a list from the photo page keeps its order at the top', () {
    final old = Task(title: 'Old');
    myTasks.add(old);

    addNewTasks(const [TaskDraft(title: 'A'), TaskDraft(title: 'B')]);
    expect(myTasks.map((task) => task.title), ['A', 'B', 'Old']);
  });

  test('nothing happens when the page was closed', () {
    expect(addNewTasks(null), isEmpty);
    expect(myTasks, isEmpty);
    expect(myEvents, isEmpty);
  });
}
