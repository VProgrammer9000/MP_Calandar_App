import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/app_settings.dart';
import '../models/calendar_change.dart';
import '../models/calendar_event.dart';
import '../models/task.dart';
import '../utils/dates.dart';
import 'llm_service.dart';

// What the assistant answered in the chat
class ChatPlan {
  final String reply;
  final List<CalendarChange> changes;
  // changes from the LLM that made no sense and were left out
  final int skipped;

  const ChatPlan({
    required this.reply,
    this.changes = const [],
    this.skipped = 0,
  });
}

// Only this many earlier messages are sent, so the request doesn't get huge
const maxHistory = 10;
// Only the events from today until this many days ahead are sent, for the
// same reason. Older events can't be planned around anyway
const daysAhead = 14;

// The events from today until daysAhead days later, the ones the chat sees
List<CalendarEvent> eventsForChat(List<CalendarEvent> events, DateTime now) {
  final from = dateOnly(now);
  final until = addDays(from, daysAhead + 1);
  return events
      .where((e) => e.end.isAfter(from) && e.start.isBefore(until))
      .toList();
}

// Asks the LLM what to change in the calendar for the user's message.
// The events are numbered in the prompt, and the changes point back to them.
// The history is the chat so far, so the LLM knows what "it" or "that" means.
Future<ChatPlan> planChanges(
  String message,
  List<CalendarEvent> allEvents, {
  List<Task> tasks = const [],
  List<Map<String, String>> history = const [],
  DateTime? now,
  http.Client? client,
}) async {
  final recent = history.length > maxHistory
      ? history.sublist(history.length - maxHistory)
      : history;
  now ??= DateTime.now();
  // the numbers in the prompt point into this shorter list. The changes keep
  // the event itself, so they still find it in the whole calendar
  final events = eventsForChat(allEvents, now);

  final answer = await askLlm(
    [
      {
        'role': 'system',
        'content': buildPlanPrompt(now, events,
            tasks: tasks, settings: mySettings.value),
      },
      ...recent,
      {'role': 'user', 'content': message},
    ],
    wantJson: true,
    thinkMore: true,
    client: client,
  );

  final Map<String, dynamic> json;
  try {
    // some models put text around the JSON even if we ask them not to
    final decoded = jsonDecode(
        answer.substring(answer.indexOf('{'), answer.lastIndexOf('}') + 1));
    json = decoded as Map<String, dynamic>;
  } catch (e) {
    throw LlmException('Could not understand the answer. Try again.');
  }

  final reply = json['reply'];
  if (reply is! String || reply.trim().isEmpty) {
    throw LlmException('Could not understand the answer. Try again.');
  }

  final changes = <CalendarChange>[];
  var skipped = 0;
  final list = json['changes'];
  if (list is List) {
    for (final item in list) {
      try {
        changes
            .add(CalendarChange.fromJson(item as Map<String, dynamic>, events));
      } catch (e) {
        skipped++;
        // shows up in the flutter run console, so we can see what went wrong
        debugPrint('Left out a change from the LLM: ${jsonEncode(item)} ($e)');
      }
    }
  }

  // the LLM is not always good with times, so moves that still overlap
  // something get the next free time here
  final checked = fixOverlaps(changes, allEvents, now);
  skipped += changes.length - checked.length;
  var text = reply.trim();
  final timesChanged = checked.any((c) =>
      c.type == ChangeType.move &&
      !changes.any((old) => old.event == c.event && old.start == c.start));
  if (timesChanged) {
    text += ' Some times were changed so nothing overlaps, '
        'check them before you accept.';
  }

  return ChatPlan(reply: text, changes: checked, skipped: skipped);
}

// Gives back the changes, but a move that overlaps another event gets the
// first free time of the same length on that day or the days after. If there
// is none the move is left out. Adds are not changed, the user usually said the time.
List<CalendarChange> fixOverlaps(
    List<CalendarChange> changes, List<CalendarEvent> events, DateTime now) {
  // the calendar as it will be, without the moved and deleted events
  final busy = <CalendarEvent>[];
  for (final event in events) {
    if (!changes.any((c) => c.event == event)) busy.add(event);
  }
  for (final change in changes) {
    if (change.type == ChangeType.add) {
      busy.add(CalendarEvent(
          title: change.title, start: change.start!, end: change.end!));
    }
  }

  final result = <CalendarChange>[];
  for (final change in changes) {
    if (change.type != ChangeType.move) {
      result.add(change);
      continue;
    }
    final length = change.end!.difference(change.start!);
    final start = _freeTimeOnDay(change.start!, length, busy, now);
    if (start == null) {
      debugPrint('Left out a move, no free time: ${change.describe()}');
      continue;
    }
    busy.add(CalendarEvent(
        title: change.title, start: start, end: start.add(length)));
    result.add(CalendarChange(
      type: ChangeType.move,
      title: change.title,
      event: change.event,
      start: start,
      end: start.add(length),
    ));
  }
  return result;
}

bool _overlapsAny(DateTime start, DateTime end, List<CalendarEvent> busy) {
  return busy.any((e) => start.isBefore(e.end) && end.isAfter(e.start));
}

// The time the LLM picked if it is free, otherwise the first free time after
// it that day, otherwise the first free time earlier that day. If that day is
// full the next days are tried, at most a week.
DateTime? _freeTimeOnDay(
    DateTime wanted, Duration length, List<CalendarEvent> busy, DateTime now) {
  final settings = mySettings.value;
  for (var i = 0; i < 7; i++) {
    final day = addDays(dateOnly(wanted), i);
    final dayStart = day.add(Duration(minutes: settings.workStartMinutes));
    final dayEnd = day.add(Duration(minutes: settings.workEndMinutes));
    final tryFrom = i == 0 ? [wanted, dayStart] : [dayStart];
    for (final from in tryFrom) {
      var time = from;
      while (!time.add(length).isAfter(dayEnd)) {
        final free = !time.isBefore(dayStart) &&
            time.isAfter(now) &&
            !_overlapsAny(time, time.add(length), busy);
        if (free) return time;
        time = time.add(const Duration(minutes: 15));
      }
    }
  }
  return null;
}

// The free times inside the working hours for the next week, so the LLM can
// pick one instead of working them out itself (it often got that wrong)
String freeTimesText(
    List<CalendarEvent> events, DateTime now, AppSettings settings) {
  final lines = <String>[];
  for (var i = 0; i < 7; i++) {
    final day = addDays(dateOnly(now), i);
    var time = day.add(Duration(minutes: settings.workStartMinutes));
    final dayEnd = day.add(Duration(minutes: settings.workEndMinutes));
    // today only from the next quarter hour
    final nextQuarter = DateTime(
        now.year, now.month, now.day, now.hour, (now.minute + 14) ~/ 15 * 15);
    if (time.isBefore(nextQuarter)) time = nextQuarter;

    final dayEvents = events
        .where((e) => e.start.isBefore(dayEnd) && e.end.isAfter(time))
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    final free = <String>[];
    for (final event in dayEvents) {
      if (event.start.difference(time).inMinutes >= 30) {
        free.add('${formatTime(time)}-${formatTime(event.start)}');
      }
      if (event.end.isAfter(time)) time = event.end;
    }
    if (dayEnd.difference(time).inMinutes >= 30) {
      free.add('${formatTime(time)}-${formatTime(dayEnd)}');
    }
    final weekday = weekdayNames[day.weekday - 1];
    lines.add('$weekday ${_formatDate(day)}: '
        '${free.isEmpty ? 'no free time' : free.join(', ')}');
  }
  return lines.join('\n');
}

// The settings are what the user picked on the settings page, so changing
// them changes how the assistant plans
String buildPlanPrompt(
  DateTime now,
  List<CalendarEvent> events, {
  List<Task> tasks = const [],
  AppSettings settings = const AppSettings(),
}) {
  final weekday = weekdayNames[now.weekday - 1];
  final dayStart = formatMinutes(settings.workStartMinutes);
  final dayEnd = formatMinutes(settings.workEndMinutes);
  final today = _formatDate(now);
  final lines = [
    for (var i = 0; i < events.length; i++) _describeEvent(i, events[i]),
  ].join('\n');
  final openTasks = tasks.where((task) => !task.done).toList();
  final taskLines = openTasks.isEmpty
      ? 'There are no open tasks.'
      : openTasks.map(_describeTask).join('\n');
  final name = settings.name.isEmpty
      ? ''
      : 'The user is called ${settings.name}. Use the name now and then.\n';
  final language =
      settings.language == AssistantLanguage.korean ? 'Korean' : 'English';

  return '''
You are the assistant in a calendar app. You help the user plan their week.
Today is $weekday $today and the time is ${formatTime(now)}.
${name}Write "reply" in $language. Everything else in the JSON stays as below.

These are the events in the calendar for the next $daysAhead days, each with
its number:
$lines

These are the user's open tasks from the task list. A task can have blocks in
the calendar above with the same title. Use the tasks to answer questions,
like what is due soon. Don't add, move or delete anything for a task unless
the user asks for it:
$taskLines

These are the free times in the next days, inside the working hours. Put new
events and moved flexible events only in a free time where they fit
completely, unless the user asks for a specific time. The time of an event
you move or delete becomes free too:
${freeTimesText(events, now, settings)}

Respond only with JSON with exactly these keys, in this order:
- "changes": a list of changes to the calendar, empty if nothing should change
- "reply": a short answer to the user, as a string. It must only describe the
  changes in the list, with the same times. Write times in the reply like
  "Thursday 13:00", never like 2026-11-12T13:00

Each change is one of these:
- {"type": "add", "title": "...", "start": "...", "end": "..."}
- {"type": "move", "event": number, "new_start": "...", "new_end": "..."}
- {"type": "delete", "event": number}

Write dates as local time like 2026-01-31T14:00, without a time zone.

Rules:
- Make the changes the user asks for. Don't change anything else, except to
  make room as described below.
- Give a new event a short title, like "Meeting" or "Lunch with Anna". Never
  put the time or length in the title.
- Events must never overlap. If a new or moved event would overlap a flexible
  event, also move that flexible event to a free time, as close to its old
  time as possible. Do this even if the user did not ask for it.
- Never move a fixed event. Only delete an event if the user asks for it.
- If an overlap with a fixed event can't be avoided, make no changes and
  explain why in the reply.
- A move must give the event a new time, never the time it already has.
- The user's working hours are $dayStart to $dayEnd. Only put new events and
  moved flexible events inside them, unless the user asks for another time.
- If the user only asks a question, answer it and leave "changes" empty.
''';
}

String _describeEvent(int number, CalendarEvent event) {
  final day = weekdayNames[event.start.weekday - 1];
  final kind = event.fixed ? 'fixed' : 'flexible';
  return '$number: ${event.title}, $day ${_formatDate(event.start)} '
      '${formatTime(event.start)}-${formatTime(event.end)}, $kind';
}

String _describeTask(Task task) {
  final parts = [
    task.title,
    if (task.label != null) 'label ${task.label}',
    task.fixed ? 'fixed' : 'flexible',
    'takes ${formatDuration(Duration(minutes: task.minutes))}',
    // the same way the app writes dates, so the reply does too
    if (task.deadline != null) 'due ${formatShortDate(task.deadline!)}',
  ];
  return '- ${parts.join(', ')}';
}

String _formatDate(DateTime d) =>
    '${d.year}-${twoDigits(d.month)}-${twoDigits(d.day)}';
