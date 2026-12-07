import 'dart:math';

import 'package:flutter/material.dart';

import '../models/calendar_event.dart';
import '../services/task_planner.dart';
import '../theme/app_theme.dart';
import '../utils/dates.dart';
import 'animated_event_stack.dart';
import 'day_timeline.dart';

// space on the right of the grid, the day strip above uses the same
const double weekGridRightPadding = 8;

// Scrollable 24 hour grid with one column per day, monday to sunday
class WeekTimeline extends StatefulWidget {
  final DateTime weekStart;
  final List<CalendarEvent> events;
  final ValueChanged<CalendarEvent> onEventTap;

  const WeekTimeline({
    super.key,
    required this.weekStart,
    required this.events,
    required this.onEventTap,
  });

  @override
  State<WeekTimeline> createState() => _WeekTimelineState();
}

class _WeekTimelineState extends State<WeekTimeline> {
  final _scrollController = ScrollController(
    initialScrollOffset: 8 * hourHeight,
  );

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  double _minutesToY(DateTime d) => (d.hour * 60 + d.minute) / 60 * hourHeight;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      controller: _scrollController,
      child: SizedBox(
        height: 24 * hourHeight,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final columnWidth =
                (constraints.maxWidth - hourLabelWidth - weekGridRightPadding) /
                    7;

            return Stack(
              children: [
                for (var hour = 0; hour < 24; hour++)
                  Positioned(
                    top: hour * hourHeight,
                    left: 0,
                    right: 0,
                    child: HourLine(hour: hour),
                  ),
                Positioned.fill(
                  child: AnimatedEventStack(
                    events: widget.events,
                    rectFor: (event, size) => Rect.fromLTWH(
                      hourLabelWidth +
                          daysBetween(widget.weekStart, event.start) *
                              columnWidth +
                          2,
                      _minutesToY(event.start),
                      columnWidth - 4,
                      // short events get room for one line of text
                      max(_minutesToY(event.end) - _minutesToY(event.start),
                          20),
                    ),
                    builder: (event) => _WeekEventBlock(
                      event: event,
                      onTap: () => widget.onEventTap(event),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _WeekEventBlock extends StatefulWidget {
  final CalendarEvent event;
  final VoidCallback onTap;

  const _WeekEventBlock({required this.event, required this.onTap});

  @override
  State<_WeekEventBlock> createState() => _WeekEventBlockState();
}

class _WeekEventBlockState extends State<_WeekEventBlock> {
  // tells us when the button is pressed, so the block can shrink a little
  final _states = WidgetStatesController();

  @override
  void dispose() {
    _states.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final event = widget.event;
    // checked off on the task list
    final finished = isFinished(event);
    final minutes = event.end.difference(event.start).inMinutes;

    final button = OutlinedButton(
      statesController: _states,
      onPressed: widget.onTap,
      clipBehavior: Clip.antiAlias,
      style: OutlinedButton.styleFrom(
        padding: EdgeInsets.zero,
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: AppColors.field,
        foregroundColor: AppColors.ink,
        side: BorderSide.none,
        // square on the left so the bar stays straight
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.horizontal(
            right: Radius.circular(smallRadius),
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: 3,
            color:
                event.fixed && !finished ? AppColors.ink : AppColors.lightGrey,
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(2, 3, 1, 3),
              child: Text(
                event.title,
                // short events only have room for one or two lines
                maxLines: minutes <= 20
                    ? 1
                    : minutes <= 40
                        ? 2
                        : 3,
                overflow: TextOverflow.ellipsis,
                // small so words like "shopping" fit in the narrow columns
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w500,
                  color: finished ? AppColors.grey : AppColors.ink,
                  decoration: finished ? TextDecoration.lineThrough : null,
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return ValueListenableBuilder<Set<WidgetState>>(
      valueListenable: _states,
      builder: (context, states, child) => AnimatedScale(
        scale: states.contains(WidgetState.pressed) ? 0.94 : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: child,
      ),
      child: button,
    );
  }
}
