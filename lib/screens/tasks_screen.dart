import 'package:flutter/material.dart';

import '../data/sample_data.dart';
import '../models/calendar_event.dart';
import '../models/task.dart';
import '../models/task_draft.dart';
import '../services/storage_service.dart';
import '../services/task_planner.dart';
import '../theme/app_theme.dart';
import '../utils/dates.dart';
import '../widgets/add_task_form.dart';
import '../widgets/fade_slide_in.dart';
import '../widgets/press_scale.dart';
import '../widgets/sliding_text.dart';
import 'add_task_screen.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  final filters = ['All', 'Flexible', 'Fixed', 'Due'];
  String selectedFilter = 'All';
  // tasks that were just added, they fade in instead of popping up
  final Set<Task> appearingTasks = {};
  // rows that were just planned light up for a moment, so pressing plan
  // shows on the task itself and not only in the message at the bottom
  final Set<Task> justPlanned = {};

  // 360 -> "6h", 90 -> "1h 30m", 15 -> "15m"
  String formatLength(int minutes) {
    if (minutes < 60) {
      return '${minutes}m';
    }
    if (minutes % 60 == 0) {
      return '${minutes ~/ 60}h';
    }
    return '${minutes ~/ 60}h ${minutes % 60}m';
  }

  // the tasks to show for the selected filter
  List<Task> visibleTasks() {
    if (selectedFilter == 'Flexible') {
      return myTasks.where((task) => !task.fixed).toList();
    }
    if (selectedFilter == 'Fixed') {
      return myTasks.where((task) => task.fixed).toList();
    }
    if (selectedFilter == 'Due') {
      // only tasks with a deadline, the closest one first
      final due = myTasks.where((task) => task.deadline != null).toList();
      due.sort((a, b) => a.deadline!.compareTo(b.deadline!));
      return due;
    }
    return myTasks;
  }

  Future<void> openAddTask() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const AddTaskScreen()),
    );
    if (!mounted) return;
    late final List<Task> tasks;
    setState(() {
      tasks = addNewTasks(result);
      appearingTasks.addAll(tasks);
    });
    if (tasks.isEmpty) return;
    saveData();
    tasks.forEach(forgetAppearing);
  }

  // after the fade in the task is a normal row again, so it doesn't fade in
  // a second time when the list is rebuilt
  void forgetAppearing(Task task) {
    Future.delayed(const Duration(milliseconds: 600), () {
      appearingTasks.remove(task);
    });
  }

  // the form slides up filled in with the task. The task keeps its id and
  // whether it is done, and the row fades back in like after undo
  Future<void> editTask(Task task) async {
    final draft = await showModalBottomSheet<TaskDraft>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => AddTaskForm(task: task),
    );
    final index = myTasks.indexOf(task);
    if (draft == null || index == -1) return;

    final edited = Task.fromDraft(draft.withId(task.id))..done = task.done;
    setState(() {
      myTasks[index] = edited;
      appearingTasks.add(edited);
      // blocks that haven't started get the new title, length and deadline
      replanTask(edited);
    });
    saveData();
    forgetAppearing(edited);
  }

  void deleteTask(Task task) {
    final index = myTasks.indexOf(task);
    // its blocks leave the calendar with it, undo puts both back
    late final List<CalendarEvent> blocks;
    setState(() {
      myTasks.remove(task);
      blocks = removeBlocks(task);
    });
    saveData();

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Deleted "${task.title}"'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            setState(() {
              myTasks.insert(index, task);
              myEvents.addAll(blocks);
              appearingTasks.add(task);
            });
            saveData();
            forgetAppearing(task);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    int openCount = 0;
    int openMinutes = 0;
    for (final task in myTasks) {
      if (!task.done) {
        openCount++;
        openMinutes += task.minutes;
      }
    }

    final tasks = visibleTasks();
    final unplanned = myTasks
        .where((task) => !task.done && plannedMinutes(task) < task.minutes)
        .toList();

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // slides to the new numbers when a task is checked off,
                  // added or deleted
                  SlidingText(
                    '$openCount OPEN · ${openMinutes ~/ 60} H TO PLACE',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.grey,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Tasks',
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.6,
                    ),
                  ),
                ],
              ),
            ),
            buildFilterRow(),
            if (unplanned.isNotEmpty) buildPlanAllBar(unplanned),
            const Divider(height: 1),
            Expanded(
              // the list fades in when the filter changes. The old list is
              // dropped right away so the two don't blur into each other
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOut,
                layoutBuilder: (current, previous) =>
                    current ?? const SizedBox(),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween(
                      begin: const Offset(0, 0.02),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: KeyedSubtree(
                  // also when the list becomes empty, so "No tasks here"
                  // fades in after the last task is deleted
                  key: ValueKey('$selectedFilter ${tasks.isEmpty}'),
                  child: tasks.isEmpty
                      ? const Center(
                          child: Text(
                            'No tasks here',
                            style: TextStyle(color: AppColors.grey),
                          ),
                        )
                      : ListView.separated(
                          // room at the end, so the + button never covers
                          // the plan button of the last task
                          padding: const EdgeInsets.only(bottom: 88),
                          itemCount: tasks.length,
                          separatorBuilder: (context, index) =>
                              const Divider(height: 1, indent: 64),
                          itemBuilder: (context, index) {
                            return buildTaskTile(tasks[index]);
                          },
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: openAddTask,
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget buildFilterRow() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Row(
        children: [
          for (final filter in filters)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                label: Text(filter),
                selected: filter == selectedFilter,
                showCheckmark: false,
                selectedColor: AppColors.ink,
                backgroundColor: AppColors.field,
                side: BorderSide.none,
                labelStyle: TextStyle(
                  fontWeight: FontWeight.w500,
                  color:
                      filter == selectedFilter ? Colors.white : AppColors.ink,
                ),
                onSelected: (selected) {
                  setState(() {
                    selectedFilter = filter;
                  });
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget buildTaskTile(Task task) {
    // swipe left to delete
    return Dismissible(
      key: ObjectKey(task),
      direction: DismissDirection.endToStart,
      background: Container(
        color: AppColors.red,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.delete_outline, color: Colors.white),
      ),
      onDismissed: (direction) => deleteTask(task),
      child: FadeSlideIn(
        animate: appearingTasks.contains(task),
        // hold a task to edit it
        child: PressScale(
          onLongPress: () => editTask(task),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeOut,
            color: justPlanned.contains(task)
                ? AppColors.redLight
                : Colors.transparent,
            // own Material so the tap ripple shows on top of the highlight
            child: Material(
              type: MaterialType.transparency,
              child: CheckboxListTile(
                value: task.done,
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                onChanged: (value) => setDone(task, value ?? false),
                // done tasks fade to grey and a line is drawn through the title
                title: Align(
                  alignment: Alignment.centerLeft,
                  child: Stack(
                    children: [
                      Builder(
                        builder: (context) => AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOut,
                          style: DefaultTextStyle.of(context).style.copyWith(
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                                color:
                                    task.done ? AppColors.grey : AppColors.ink,
                              ),
                          child: Text(task.title),
                        ),
                      ),
                      Positioned.fill(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: AnimatedFractionallySizedBox(
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeOut,
                            widthFactor: task.done ? 1 : 0,
                            child:
                                Container(height: 1.5, color: AppColors.grey),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (task.description.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(task.description,
                          style: const TextStyle(color: AppColors.grey)),
                    ],
                    if (task.location != null && task.location!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(task.location!,
                          style: const TextStyle(color: AppColors.grey)),
                    ],
                    const SizedBox(height: 8),
                    // Wrap so the tags go to a new line on small screens
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (task.label != null) buildTag(task.label!),
                        buildTag(task.fixed ? 'Fixed' : 'Flexible'),
                        if (task.deadline != null)
                          buildTag(
                            'Due ${formatShortDate(task.deadline!)}',
                            color: AppColors.red,
                          ),
                        if (!task.done) buildPlanStatus(task),
                      ],
                    ),
                  ],
                ),
                // the length, and the plan button under it when there is
                // something left to plan
                secondary: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatLength(task.minutes),
                      style: const TextStyle(
                        color: AppColors.grey,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (!task.done && plannedMinutes(task) < task.minutes) ...[
                      const SizedBox(height: 8),
                      buildPlanButton(task),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Small grey box, used for the label, the flexible/fixed type and the due date
  // how much of the task is in the calendar, with a button to plan the rest
  Widget buildPlanStatus(Task task) {
    final planned = plannedMinutes(task);
    if (planned >= task.minutes) return buildTag('Planned');
    final text = planned == 0
        ? 'Not planned yet'
        : '${formatLength(planned)} of ${formatLength(task.minutes)} planned';
    return buildTag(text, color: AppColors.red);
  }

  Widget buildPlanButton(Task task) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.ink,
        side: const BorderSide(color: AppColors.ink),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        minimumSize: const Size(0, 28),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
      onPressed: () => planRest(task),
      icon: const Icon(Icons.event_available, size: 14),
      label: const Text('Plan'),
    );
  }

  // only shown while some tasks are not (fully) in the calendar
  Widget buildPlanAllBar(List<Task> unplanned) {
    final count = unplanned.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$count ${count == 1 ? 'task is' : 'tasks are'} not planned yet',
              style: const TextStyle(fontSize: 13, color: AppColors.darkGrey),
            ),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.ink,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () => planAll(unplanned),
            icon: const Icon(Icons.event_available, size: 16),
            label: const Text('Plan all'),
          ),
        ],
      ),
    );
  }

  // done takes the coming blocks out of the calendar, not done plans the
  // missing time again
  void setDone(Task task, bool done) {
    var message = '';
    setState(() {
      if (done) {
        final removed = finishTask(task);
        if (removed > 0) {
          message = 'Done. $removed planned '
              '${removed == 1 ? 'block was' : 'blocks were'} taken out of '
              'the calendar';
        }
      } else {
        final blocks = reopenTask(task);
        if (blocks.isNotEmpty) {
          message = 'Planned again for ${formatShortDate(blocks.first.start)} '
              'at ${formatTime(blocks.first.start)}';
        }
      }
    });
    saveData();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    if (message.isNotEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  // lights up the rows for a moment
  void showPlanned(List<Task> tasks) {
    setState(() => justPlanned.addAll(tasks));
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (!mounted) return;
      setState(() => justPlanned.removeAll(tasks));
    });
  }

  void planAll(List<Task> unplanned) {
    var blocks = 0;
    var notFitting = 0;
    final planned = <Task>[];
    for (final task in unplanned) {
      final newBlocks = planTask(task);
      blocks += newBlocks.length;
      if (newBlocks.isNotEmpty) planned.add(task);
      if (plannedMinutes(task) < task.minutes) notFitting++;
    }
    showPlanned(planned);
    saveData();
    // the message shows right away, not after the one before it
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text([
        'Planned $blocks ${blocks == 1 ? 'block' : 'blocks'} in the calendar',
        if (notFitting > 0)
          '$notFitting ${notFitting == 1 ? "doesn't" : "don't"} fully fit '
              'before the deadline',
      ].join(' · ')),
    ));
  }

  void planRest(Task task) {
    final blocks = planTask(task);
    if (blocks.isEmpty) {
      setState(() {});
    } else {
      showPlanned([task]);
    }
    saveData();

    String message;
    if (blocks.isEmpty) {
      message = 'No free time for "${task.title}" before the deadline';
    } else {
      // tells when, so the user knows where to look in the calendar
      final first = blocks.reduce((a, b) => a.start.isBefore(b.start) ? a : b);
      message = 'Planned for ${formatShortDate(first.start)} '
          'at ${formatTime(first.start)}';
      if (blocks.length > 1) {
        message += ' and ${blocks.length - 1} more '
            '${blocks.length == 2 ? 'time' : 'times'}';
      }
    }
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget buildTag(String text, {Color color = AppColors.ink}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color == AppColors.red ? AppColors.redLight : AppColors.field,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: color,
        ),
      ),
    );
  }
}
