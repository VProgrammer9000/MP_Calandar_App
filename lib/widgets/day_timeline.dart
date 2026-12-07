import 'dart:math';

import 'package:flutter/material.dart';

import '../models/calendar_event.dart';
import '../services/task_planner.dart';
import '../theme/app_theme.dart';
import '../utils/dates.dart';
import 'animated_event_stack.dart';
import 'press_scale.dart';

const double hourHeight = 64;
// a 15 minute event is drawn as big as a 30 minute one, else the title is
// cut off
const double minBlockHeight = hourHeight / 2;
const double hourLabelWidth = 44;

// Scrollable 24 hour column with the events of one day placed on it
class DayTimeline extends StatefulWidget {
  final List<CalendarEvent> events;
  final ValueChanged<CalendarEvent> onEventTap;

  const DayTimeline({
    super.key,
    required this.events,
    required this.onEventTap,
  });

  @override
  State<DayTimeline> createState() => _DayTimelineState();
}

class _DayTimelineState extends State<DayTimeline> {
  // start the view around 08:00 like in the wireframe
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
        child: Stack(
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
                rectFor: (event, size) => Rect.fromLTRB(
                  hourLabelWidth + 4,
                  _minutesToY(event.start),
                  size.width - 12,
                  max(_minutesToY(event.end),
                      _minutesToY(event.start) + minBlockHeight),
                ),
                builder: (event) => _EventBlock(
                  event: event,
                  onTap: () => widget.onEventTap(event),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HourLine extends StatelessWidget {
  final int hour;

  const HourLine({super.key, required this.hour});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: hourLabelWidth,
          child: Padding(
            padding: const EdgeInsets.only(left: 12, top: 4),
            child: Text(
              twoDigits(hour),
              style: const TextStyle(fontSize: 11, color: AppColors.grey),
            ),
          ),
        ),
        Expanded(child: Container(height: 1, color: AppColors.line)),
      ],
    );
  }
}

class _EventBlock extends StatelessWidget {
  final CalendarEvent event;
  final VoidCallback onTap;

  const _EventBlock({required this.event, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return PressScale(
      onTap: onTap,
      // TODO: long press to drag the block to another time
      onLongPress: () {},
      // short events (under an hour) only have room for the title
      child: LayoutBuilder(
        builder: (context, box) {
          final short = box.maxHeight < 44;
          // checked off on the task list, so it is greyed out and crossed out
          final finished = isFinished(event);
          return Container(
            margin: const EdgeInsets.symmetric(vertical: 2),
            padding: EdgeInsets.fromLTRB(12, short ? 0 : 6, 8, short ? 0 : 6),
            // text that does not fit is cut off at the edge of the block
            clipBehavior: Clip.hardEdge,
            decoration: BoxDecoration(
              color: AppColors.field,
              // square on the left so the bar stays straight
              borderRadius: const BorderRadius.horizontal(
                right: Radius.circular(smallRadius),
              ),
              // only the bar on the left, no box around it
              border: Border(
                left: BorderSide(
                  color: event.fixed && !finished
                      ? AppColors.ink
                      : AppColors.lightGrey,
                  width: 3,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              // a short block has one line in the middle
              mainAxisAlignment:
                  short ? MainAxisAlignment.center : MainAxisAlignment.start,
              children: [
                Flexible(
                  child: Row(
                    children: [
                      if (finished)
                        const Padding(
                          padding: EdgeInsets.only(right: 4),
                          child: Icon(Icons.check_circle,
                              size: 14, color: AppColors.grey),
                        ),
                      Flexible(
                        child: Text(
                          event.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: finished ? AppColors.grey : AppColors.ink,
                            decoration:
                                finished ? TextDecoration.lineThrough : null,
                          ),
                        ),
                      ),
                      // no room for a second line, so the time goes here
                      if (short)
                        Text(
                          '  ${formatTime(event.start)}-${formatTime(event.end)}',
                          style: const TextStyle(
                              fontSize: 12, color: AppColors.grey),
                        ),
                    ],
                  ),
                ),
                if (!short)
                  Flexible(
                    child: Text(
                      '${formatTime(event.start)}-${formatTime(event.end)} · '
                      '${finished ? 'finished' : event.fixed ? 'fixed' : 'flexible'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(fontSize: 12, color: AppColors.grey),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
