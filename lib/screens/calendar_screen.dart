import 'package:flutter/material.dart';

import '../data/sample_data.dart';
import '../models/calendar_event.dart';
import '../models/task.dart';
import '../services/storage_service.dart';
import '../services/task_planner.dart';
import '../theme/app_theme.dart';
import '../utils/dates.dart';
import '../widgets/calendar_pager.dart';
import '../widgets/day_timeline.dart';
import '../widgets/event_detail_sheet.dart';
import '../widgets/month_grid.dart';
import '../widgets/sliding_text.dart';
import '../widgets/week_day_strip.dart';
import '../widgets/week_timeline.dart';
import 'add_task_screen.dart';

enum CalendarView { day, week, month }

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  final _today = dateOnly(DateTime.now());
  late DateTime _selectedDay = _today;
  CalendarView _view = CalendarView.day;
  // 1 when the last change went forward in time, -1 when it went back,
  // so the header can slide the right way
  int _direction = 1;

  // fingers on the screen, used to detect a pinch
  final Map<int, Offset> _pointers = {};
  final Map<int, Offset> _pointerStarts = {};
  double? _pinchStartDistance;

  void _goToDay(DateTime day) {
    setState(() {
      if (!isSameDay(day, _selectedDay)) {
        _direction = day.isAfter(_selectedDay) ? 1 : -1;
      }
      _selectedDay = day;
    });
  }

  double _pointerDistance() =>
      (_pointers.values.first - _pointers.values.last).distance;

  void _onPointerDown(PointerDownEvent e) {
    _pointers[e.pointer] = e.position;
    _pointerStarts[e.pointer] = e.position;
    if (_pointers.length == 2) _pinchStartDistance = _pointerDistance();
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (_pointers.containsKey(e.pointer)) _pointers[e.pointer] = e.position;
  }

  // pinch out zooms in (month -> week -> day), pinch in zooms out
  void _onPointerUp(PointerEvent e) {
    // both fingers have to move, so a finger that got stuck can't make
    // a normal swipe count as a pinch
    final bothMoved = _pointers.keys.every(
      (id) => (_pointers[id]! - _pointerStarts[id]!).distance > 10,
    );
    if (_pointers.length == 2 && _pinchStartDistance != null && bothMoved) {
      final scale = _pointerDistance() / _pinchStartDistance!;
      if (scale > 1.4) _zoom(-1);
      if (scale < 0.7) _zoom(1);
    }
    _pointers.remove(e.pointer);
    _pointerStarts.remove(e.pointer);
    if (_pointers.length < 2) _pinchStartDistance = null;
  }

  void _zoom(int step) {
    final index = (_view.index + step).clamp(0, CalendarView.values.length - 1);
    _setView(CalendarView.values[index]);
  }

  // every change of view goes through here so the zoom goes the right way.
  // Day is the most zoomed in, month the most zoomed out.
  void _setView(CalendarView view, {DateTime? day}) {
    setState(() {
      if (view != _view) _direction = view.index < _view.index ? 1 : -1;
      _view = view;
      if (day != null) _selectedDay = day;
    });
  }

  // TODO: load the user's events, sample events for now
  final List<CalendarEvent> _events = myEvents;

  // open tasks that are not (fully) in the calendar yet, the banner on top
  // offers to plan them
  List<Task> _unplannedTasks() => myTasks
      .where((task) => !task.done && plannedMinutes(task) < task.minutes)
      .toList();

  // the user closed the banner, it comes back after adding a new task
  bool _hideBanner = false;

  void _planUnplanned(List<Task> tasks) {
    var blocks = 0;
    var notFitting = 0;
    setState(() {
      for (final task in tasks) {
        blocks += planTask(task).length;
        if (plannedMinutes(task) < task.minutes) notFitting++;
      }
    });
    saveData();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(notFitting == 0
          ? 'Planned $blocks ${blocks == 1 ? 'block' : 'blocks'}'
          : 'Planned $blocks ${blocks == 1 ? 'block' : 'blocks'}, '
              '$notFitting ${notFitting == 1 ? 'task does' : 'tasks do'} '
              'not fit before the deadline'),
    ));
  }

  List<CalendarEvent> _eventsFor(DateTime day) =>
      _events.where((e) => isSameDay(e.start, day)).toList();

  List<CalendarEvent> _eventsForMonth(DateTime month) => _events
      .where((e) => e.start.year == month.year && e.start.month == month.month)
      .toList();

  List<CalendarEvent> _eventsForWeek(DateTime weekStart) => _events.where((e) {
        final offset = daysBetween(weekStart, e.start);
        return offset >= 0 && offset < 7;
      }).toList();

  // the detail / edit sheet (1o) opens from the bottom
  void _showEventDetails(CalendarEvent event) {
    showEventDetailSheet(
      context,
      event: event,
      onSave: (updated) {
        setState(() {
          final index = _events.indexOf(event);
          if (index != -1) _events[index] = updated;
        });
        saveData();
      },
      onDelete: () => _deleteEvent(event),
      onDoneChanged: taskOf(event) == null
          ? null
          : (done) => _setTaskDone(taskOf(event)!, done),
    );
  }

  // from the event sheet, the same as the checkbox on the task list
  void _setTaskDone(Task task, bool done) {
    var message = '';
    setState(() {
      if (done) {
        final removed = finishTask(task);
        message = removed == 0
            ? '"${task.title}" is done'
            : '"${task.title}" is done, $removed planned '
                '${removed == 1 ? 'block was' : 'blocks were'} taken out';
      } else {
        final blocks = reopenTask(task);
        message = blocks.isEmpty
            ? '"${task.title}" is not done anymore'
            : '"${task.title}" is planned again';
      }
    });
    saveData();
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openAddTask() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const AddTaskScreen()),
    );
    if (!mounted) return;
    // the same as adding from the task list, so it shows up there too.
    // Added from the calendar, so it goes in the calendar right away
    late final List<Task> tasks;
    setState(() {
      tasks = addNewTasks(result, plan: true);
      _hideBanner = false;
    });
    saveData();
    final message = notPlannedMessage(tasks);
    if (message != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _deleteEvent(CalendarEvent event) {
    final index = _events.indexOf(event);
    setState(() => _events.remove(event));
    saveData();

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Deleted "${event.title}"'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            setState(() => _events.insert(index, event));
            saveData();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(),
            _buildViewSwitcher(),
            if (!_hideBanner && _unplannedTasks().isNotEmpty)
              _buildRescheduleBanner(_unplannedTasks()),
            Expanded(
              child: Listener(
                onPointerDown: _onPointerDown,
                onPointerMove: _onPointerMove,
                onPointerUp: _onPointerUp,
                onPointerCancel: _onPointerUp,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutCubic,
                  // only the new view is shown and animated, the old one is
                  // dropped right away. Animating two whole calendars at
                  // once made the switch lag on slower tablets
                  layoutBuilder: (current, previous) =>
                      current ?? const SizedBox(),
                  transitionBuilder: _zoomTransition,
                  child: KeyedSubtree(
                    key: ValueKey(_view),
                    child: _buildView(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _openAddTask,
        child: const Icon(Icons.add),
      ),
    );
  }

  // zooming in (month -> week -> day) the new view grows into place,
  // zooming out it shrinks into place.
  // It looks like a fade, but making a whole calendar see-through is slow on
  // tablets, so a white layer on top fades away instead (the page is white).
  // The RepaintBoundary keeps the view drawn once while it scales.
  Widget _zoomTransition(Widget child, Animation<double> animation) {
    final from = _direction == 1 ? 0.96 : 1.04;

    return ScaleTransition(
      scale: Tween(begin: from, end: 1.0).animate(animation),
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(child: child),
          IgnorePointer(
            child: AnimatedBuilder(
              animation: animation,
              builder: (context, _) => animation.value == 1
                  ? const SizedBox()
                  : ColoredBox(
                      color: Colors.white.withValues(
                        alpha: 1 - animation.value,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildView() {
    switch (_view) {
      case CalendarView.day:
        return Column(
          children: [
            WeekDayStrip(selectedDay: _selectedDay, onDaySelected: _goToDay),
            const Divider(height: 1),
            Expanded(
              child: CalendarPager(
                key: const ValueKey(CalendarView.day),
                date: _selectedDay,
                onDateChanged: _goToDay,
                builder: (context, day) => DayTimeline(
                  events: _eventsFor(day),
                  onEventTap: _showEventDetails,
                ),
              ),
            ),
          ],
        );
      case CalendarView.week:
        return Column(
          children: [
            // tapping a day in the week opens it in the day view
            WeekDayStrip(
              selectedDay: _selectedDay,
              padding: const EdgeInsets.only(
                left: hourLabelWidth,
                right: weekGridRightPadding,
              ),
              onDaySelected: (day) {
                _setView(CalendarView.day, day: day);
              },
            ),
            const Divider(height: 1),
            Expanded(
              child: CalendarPager(
                key: const ValueKey(CalendarView.week),
                date: _selectedDay,
                step: PageStep.week,
                onDateChanged: _goToDay,
                builder: (context, day) {
                  final weekStart = startOfWeek(day);
                  return WeekTimeline(
                    weekStart: weekStart,
                    events: _eventsForWeek(weekStart),
                    onEventTap: _showEventDetails,
                  );
                },
              ),
            ),
          ],
        );
      case CalendarView.month:
        return CalendarPager(
          key: const ValueKey(CalendarView.month),
          date: _selectedDay,
          step: PageStep.month,
          onDateChanged: _goToDay,
          builder: (context, day) => MonthGrid(
            month: day,
            today: _today,
            events: _eventsForMonth(day),
            onDayTap: (day) {
              _setView(CalendarView.day, day: day);
            },
            // TODO: quick add a task on that day
            onDayLongPress: (day) {},
          ),
        );
    }
  }

  // small text above the title, e.g. "WEEK 38 · SEP 14 - 20"
  String _headerLabel() {
    switch (_view) {
      case CalendarView.day:
        return weekLabel(_selectedDay);
      case CalendarView.week:
        return 'WEEK ${weekNumber(_selectedDay)}';
      case CalendarView.month:
        return '${_selectedDay.year}';
    }
  }

  String _headerTitle() {
    switch (_view) {
      case CalendarView.day:
        return '${weekdayNames[_selectedDay.weekday - 1]} ${_selectedDay.day}';
      case CalendarView.week:
        return weekRange(_selectedDay);
      case CalendarView.month:
        return monthFullNames[_selectedDay.month - 1];
    }
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SlidingText(
            _headerLabel(),
            direction: _direction,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.8,
              color: AppColors.grey,
            ),
          ),
          const SizedBox(height: 4),
          SlidingText(
            _headerTitle(),
            direction: _direction,
            style: const TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.6,
              color: AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildViewSwitcher() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
      child: Row(
        children: [
          SegmentedButton<CalendarView>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: CalendarView.day, label: Text('Day')),
              ButtonSegment(value: CalendarView.week, label: Text('Week')),
              ButtonSegment(value: CalendarView.month, label: Text('Month')),
            ],
            selected: {_view},
            onSelectionChanged: (selection) {
              _setView(selection.first);
            },
            style: SegmentedButton.styleFrom(
              visualDensity: VisualDensity.compact,
            ),
          ),
          // only shown after moving away from today, it keeps its space so
          // the row does not jump. Shrinks if the screen is very narrow
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: AnimatedOpacity(
                  opacity: isSameDay(_selectedDay, _today) ? 0 : 1,
                  duration: const Duration(milliseconds: 200),
                  child: IgnorePointer(
                    ignoring: isSameDay(_selectedDay, _today),
                    child: TextButton(
                      // small so it fits next to the view switch on narrow phones
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onPressed: () => _goToDay(_today),
                      child: const Text('Today'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRescheduleBanner(List<Task> tasks) {
    final count = tasks.length;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
      decoration: const BoxDecoration(
        color: AppColors.redLight,
        border: Border(left: BorderSide(color: AppColors.red, width: 3)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$count ${count == 1 ? 'task is' : 'tasks are'} not in the '
              'calendar yet',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.red),
            onPressed: () => _planUnplanned(tasks),
            child: const Text('Plan now'),
          ),
          IconButton(
            tooltip: 'Hide',
            icon: const Icon(Icons.close, size: 18, color: AppColors.grey),
            onPressed: () => setState(() => _hideBanner = true),
          ),
        ],
      ),
    );
  }
}
