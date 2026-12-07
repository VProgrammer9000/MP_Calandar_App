import 'package:flutter/material.dart';

import '../models/calendar_event.dart';
import '../models/task_draft.dart';
import '../models/task_label.dart';
import '../services/task_planner.dart';
import '../theme/app_theme.dart';
import '../utils/dates.dart';

// Opens the detail / edit sheet (1o) from the bottom of the screen.
void showEventDetailSheet(
  BuildContext context, {
  required CalendarEvent event,
  required ValueChanged<CalendarEvent> onSave,
  required VoidCallback onDelete,
  ValueChanged<bool>? onDoneChanged,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (context) => EventDetailSheet(
      event: event,
      onSave: onSave,
      onDelete: onDelete,
      onDoneChanged: onDoneChanged,
    ),
  );
}

class EventDetailSheet extends StatefulWidget {
  final CalendarEvent event;
  final ValueChanged<CalendarEvent> onSave;
  final VoidCallback onDelete;
  // only set when the block belongs to a task, then the whole task can be
  // ticked done from here
  final ValueChanged<bool>? onDoneChanged;

  const EventDetailSheet({
    super.key,
    required this.event,
    required this.onSave,
    required this.onDelete,
    this.onDoneChanged,
  });

  @override
  State<EventDetailSheet> createState() => _EventDetailSheetState();
}

class _EventDetailSheetState extends State<EventDetailSheet> {
  // lengths the user can pick, in minutes
  final lengthOptions = [15, 30, 45, 60, 90, 120, 180, 240, 360, 480];

  // copies of the event values that the user can change before saving
  late DateTime start;
  late int minutes;
  late String? label;
  late Priority priority;
  late DateTime? windowStart;
  late DateTime? windowEnd;

  @override
  void initState() {
    super.initState();
    final event = widget.event;
    start = event.start;
    minutes = event.end.difference(event.start).inMinutes;
    label = event.label;
    priority = event.priority;
    windowStart = event.windowStart;
    windowEnd = event.windowEnd;
    if (!lengthOptions.contains(minutes)) {
      lengthOptions.add(minutes);
      lengthOptions.sort();
    }
  }

  DateTime get end => start.add(Duration(minutes: minutes));

  // same size as the plain text rows
  final rowTextStyle = const TextStyle(fontSize: 14, color: AppColors.ink);

  String priorityName(Priority p) {
    switch (p) {
      case Priority.high:
        return 'High';
      case Priority.normal:
        return 'Normal';
      case Priority.low:
        return 'Low';
    }
  }

  // first the day, then the time. Cancelling the time keeps the old time
  Future<void> pickStart() async {
    final day = await showDatePicker(
      context: context,
      initialDate: start,
      firstDate: addDays(start, -365),
      lastDate: addDays(start, 365 * 2),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(start),
    ) ?? TimeOfDay.fromDateTime(start);
    setState(() {
      start = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    });
  }

  Future<void> pickWindow() async {
    final today = dateOnly(DateTime.now());
    final picked = await showDateRangePicker(
      context: context,
      firstDate: addDays(today, -365),
      lastDate: addDays(today, 365 * 2),
      initialDateRange: windowStart != null && windowEnd != null
          ? DateTimeRange(start: windowStart!, end: windowEnd!)
          : null,
    );
    if (picked == null) return;
    setState(() {
      windowStart = picked.start;
      windowEnd = picked.end;
    });
  }

  void save() {
    widget.onSave(CalendarEvent(
      id: widget.event.id,
      taskId: widget.event.taskId,
      title: widget.event.title,
      description: widget.event.description,
      location: widget.event.location,
      start: start,
      end: end,
      fixed: widget.event.fixed,
      label: label,
      priority: priority,
      windowStart: windowStart,
      windowEnd: windowEnd,
    ));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final event = widget.event;
    final type = isFinished(event)
        ? 'FINISHED'
        : event.fixed
            ? 'FIXED'
            : 'FLEXIBLE';
    final topLine = label == null ? type : '$type · ${label!.toUpperCase()}';

    String windowText;
    if (event.fixed) {
      windowText = 'Fixed time';
    } else if (windowStart == null || windowEnd == null) {
      windowText = 'Any time';
    } else {
      windowText = '${formatShortDate(windowStart!)} - ${formatShortDate(windowEnd!)}';
    }

    return Container(
      // a bit of room under the round top corners of the sheet
      padding: const EdgeInsets.only(top: 4),
      child: SafeArea(
        // scrolls when the sheet does not fit, like in landscape
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          topLine,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.8,
                            color: AppColors.red,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          event.title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              buildRow(
                'when',
                InkWell(
                  onTap: pickStart,
                  child: Text(
                    '${formatShortDate(start)} · ${formatTime(start)}-${formatTime(end)}',
                  ),
                ),
              ),
              buildRow(
                'length',
                DropdownButton<int>(
                  value: minutes,
                  isDense: true,
                  underline: const SizedBox(),
                  style: rowTextStyle,
                  items: [
                    for (final option in lengthOptions)
                      DropdownMenuItem(
                        value: option,
                        child: Text(formatDuration(Duration(minutes: option))),
                      ),
                  ],
                  onChanged: (value) => setState(() => minutes = value!),
                ),
              ),
              buildRow(
                'window',
                InkWell(
                  onTap: event.fixed ? null : pickWindow,
                  child: Text(windowText),
                ),
              ),
              if (event.location != null && event.location!.isNotEmpty)
                buildRow(
                  'location',
                  Text(event.location!,
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                ),
              buildRow(
                'priority',
                DropdownButton<Priority>(
                  value: priority,
                  isDense: true,
                  underline: const SizedBox(),
                  style: rowTextStyle,
                  items: [
                    for (final p in Priority.values)
                      DropdownMenuItem(value: p, child: Text(priorityName(p))),
                  ],
                  onChanged: (value) => setState(() => priority = value!),
                ),
              ),
              buildRow(
                'label',
                DropdownButton<String?>(
                  value: label,
                  isDense: true,
                  underline: const SizedBox(),
                  style: rowTextStyle,
                  items: [
                    const DropdownMenuItem(value: null, child: Text('No label')),
                    // a label that was deleted on the labels page
                    if (label != null &&
                        !myLabels.any((l) => l.name == label))
                      DropdownMenuItem(value: label, child: Text(label!)),
                    for (final l in myLabels)
                      DropdownMenuItem(
                        value: l.name,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: l.color,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(l.name),
                          ],
                        ),
                      ),
                  ],
                  onChanged: (value) => setState(() => label = value),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  onPressed: save,
                  child: const Text('Save'),
                ),
              ),
              if (widget.onDoneChanged != null) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      widget.onDoneChanged!(!isFinished(event));
                    },
                    icon: Icon(isFinished(event)
                        ? Icons.undo
                        : Icons.check_circle_outline),
                    label: Text(isFinished(event)
                        ? 'Mark task not done'
                        : 'Mark task done'),
                  ),
                ),
              ],
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.red,
                    padding: EdgeInsets.zero,
                  ),
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onDelete();
                  },
                  child: const Text('Delete task'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // one line like "length    1h 30m" with a line under it
  Widget buildRow(String name, Widget value) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 100,
            child: Text(name, style: const TextStyle(color: AppColors.grey)),
          ),
          Expanded(
            child: Align(alignment: Alignment.centerLeft, child: value),
          ),
        ],
      ),
    );
  }
}
