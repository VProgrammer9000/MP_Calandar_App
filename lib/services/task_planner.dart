import '../data/sample_data.dart';
import '../models/app_settings.dart';
import '../models/calendar_event.dart';
import '../models/task.dart';
import '../models/task_draft.dart';
import '../utils/slot_finder.dart';

// A task is what has to be done, its blocks in the calendar are when.
// Every block points back to its task with taskId, so this is the one place
// that keeps the two together.

List<CalendarEvent> blocksOf(Task task) =>
    myEvents.where((event) => event.taskId == task.id).toList();

// A block is finished when its task is checked off on the task list
bool isFinished(CalendarEvent event) {
  if (event.taskId == null) return false;
  for (final task in myTasks) {
    if (task.id == event.taskId) return task.done;
  }
  return false;
}

// The task the block belongs to, null for a one-off event
Task? taskOf(CalendarEvent event) {
  for (final task in myTasks) {
    if (task.id == event.taskId) return task;
  }
  return null;
}

// Blocks taken out when a task was ticked done, so unticking it in the same
// session knows the task was planned before
final Set<String> _hadBlocks = {};

// Ticking a task done: the blocks that haven't started yet are taken out, so
// that time is free again. The ones that already happened stay and show as
// finished. Gives back how many were taken out.
int finishTask(Task task) {
  task.done = true;
  final now = DateTime.now();
  final future = myEvents
      .where((event) => event.taskId == task.id && event.start.isAfter(now))
      .toList();
  if (future.isNotEmpty) _hadBlocks.add(task.id);
  myEvents.removeWhere(future.contains);
  return future.length;
}

// Unticking it again: if the task was in the calendar, the time that is
// missing now is planned again. A task that was never planned stays that way.
List<CalendarEvent> reopenTask(Task task) {
  task.done = false;
  final wasPlanned = _hadBlocks.remove(task.id) || blocksOf(task).isNotEmpty;
  return wasPlanned ? planTask(task) : [];
}

int plannedMinutes(Task task) => blocksOf(task).fold(
      0,
      (sum, block) => sum + block.end.difference(block.start).inMinutes,
    );

// Puts the part of the task that has no blocks yet into free time, inside
// the working hours and before the deadline. Gives back the new blocks.
List<CalendarEvent> planTask(Task task) {
  final missing = task.minutes - plannedMinutes(task);
  if (task.done || missing <= 0) return [];

  final settings = mySettings.value;
  final blocks = findSlots(
    TaskDraft(
      id: task.id,
      title: task.title,
      description: task.description,
      location: task.location,
      earliestStart: task.earliestStart,
      deadline: task.deadline,
      length: Duration(minutes: missing),
      splitInto: task.splitInto,
      label: task.label,
      fixed: task.fixed,
      priority: task.priority,
    ),
    myEvents,
    DateTime.now(),
    dayStartMinutes: settings.workStartMinutes,
    dayEndMinutes: settings.workEndMinutes,
  );
  myEvents.addAll(blocks);
  return blocks;
}

// After the task was edited: blocks that haven't started yet are planned
// again with the new title, length, deadline and so on. A task that wasn't
// planned stays that way, the user plans it with the plan button.
void replanTask(Task task) {
  if (blocksOf(task).isEmpty) return;
  final now = DateTime.now();
  myEvents.removeWhere(
    (event) => event.taskId == task.id && event.start.isAfter(now),
  );
  planTask(task);
}

// Takes the task's blocks out of the calendar and gives them back, so they
// can be put back with undo
List<CalendarEvent> removeBlocks(Task task) {
  final blocks = blocksOf(task);
  myEvents.removeWhere((event) => event.taskId == task.id);
  return blocks;
}

// Shown after adding from the calendar when a new task did not fit anywhere,
// null when all of them got time in the calendar
String? notPlannedMessage(List<Task> tasks) {
  final notPlanned = tasks.where((task) => blocksOf(task).isEmpty).length;
  if (notPlanned == 0) return null;
  if (tasks.length == 1) {
    return 'No free time found, the task is in the list but not planned';
  }
  return '$notPlanned of ${tasks.length} tasks did not fit in the calendar';
}

// What the add page gave back: one TaskDraft from the form or the text prompt,
// or a list from the photo page. The tasks go at the top of the list.
// They are only put in the calendar with plan, which the calendar page uses.
// From the task list the user plans them with the plan buttons. The text
// prompt already put the blocks the user picked there.
List<Task> addNewTasks(Object? result, {bool plan = false}) {
  final drafts = switch (result) {
    TaskDraft draft => [draft],
    List<TaskDraft> list => list,
    _ => <TaskDraft>[],
  };
  final tasks = drafts.map(Task.fromDraft).toList();
  // the first one ends up at the top, in the order of the photo
  myTasks.insertAll(0, tasks);
  if (plan) {
    for (final task in tasks) {
      if (blocksOf(task).isEmpty) planTask(task);
    }
  }
  return tasks;
}
