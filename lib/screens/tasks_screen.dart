import 'package:flutter/material.dart';

import '../data/sample_data.dart';
import '../models/task.dart';
import '../models/task_draft.dart';
import '../services/storage_service.dart';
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
    // the form gives back a TaskDraft when the user taps "Schedule it",
    // the photo page a list of the tasks the user picked
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const AddTaskScreen()),
    );
    final drafts = switch (result) {
      TaskDraft draft => [draft],
      List<TaskDraft> list => list,
      _ => <TaskDraft>[],
    };
    if (drafts.isEmpty) return;

    final tasks = drafts.map(Task.fromDraft).toList();
    setState(() {
      // the first one ends up at the top, in the order of the photo
      myTasks.insertAll(0, tasks);
      appearingTasks.addAll(tasks);
    });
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
      // white and square like the event sheet in the calendar
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(),
      builder: (context) => AddTaskForm(task: task),
    );
    final index = myTasks.indexOf(task);
    if (draft == null || index == -1) return;

    final edited = Task.fromDraft(draft.withId(task.id))..done = task.done;
    setState(() {
      myTasks[index] = edited;
      appearingTasks.add(edited);
    });
    saveData();
    forgetAppearing(edited);
  }

  void deleteTask(Task task) {
    final index = myTasks.indexOf(task);
    setState(() {
      myTasks.remove(task);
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
                      color: Colors.grey,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Tasks',
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
            const Divider(height: 2, thickness: 2, color: Colors.black),
            buildFilterRow(),
            Divider(height: 1, color: Colors.grey.shade300),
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
                            style: TextStyle(color: Colors.grey),
                          ),
                        )
                      : ListView.separated(
                          itemCount: tasks.length,
                          separatorBuilder: (context, index) =>
                              Divider(height: 1, color: Colors.grey.shade300),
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
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        shape: const RoundedRectangleBorder(),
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
                selectedColor: Colors.black,
                backgroundColor: Colors.white,
                labelStyle: TextStyle(
                  color: filter == selectedFilter ? Colors.white : Colors.black,
                ),
                shape: const RoundedRectangleBorder(
                  side: BorderSide(color: Colors.grey),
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
        color: Colors.red.shade700,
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
          child: CheckboxListTile(
            value: task.done,
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: Colors.black,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            onChanged: (value) {
              setState(() {
                task.done = value ?? false;
              });
              saveData();
            },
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
                            color: task.done ? Colors.grey : Colors.black,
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
                        child: Container(height: 1.5, color: Colors.grey),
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
                  Text(task.description, style: const TextStyle(color: Colors.grey)),
                ],
                if (task.location != null && task.location!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(task.location!, style: const TextStyle(color: Colors.grey)),
                ],
                const SizedBox(height: 8),
                // Wrap so the tags go to a new line on small screens
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (task.label != null) buildTag(task.label!, Colors.white),
                    buildTag(task.fixed ? 'Fixed' : 'Flexible', Colors.grey.shade200),
                    if (task.deadline != null)
                      buildTag('Due ${formatShortDate(task.deadline!)}', Colors.white),
                  ],
                ),
              ],
            ),
            secondary: Text(
              formatLength(task.minutes),
              style: const TextStyle(color: Colors.grey),
            ),
          ),
        ),
      ),
    );
  }

  // Small box with a border, used for the label and the flexible/fixed type
  Widget buildTag(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color,
        border: Border.all(color: Colors.grey),
      ),
      child: Text(text, style: const TextStyle(fontSize: 12)),
    );
  }
}
