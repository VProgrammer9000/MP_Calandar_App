import '../data/sample_data.dart';
import '../models/calendar_event.dart';

String eventsToIcs(List<CalendarEvent> events) {
  final lines = <String>[
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Chrono//Calendar Export//EN',
    'CALSCALE:GREGORIAN',
  ];

  for (final event in events) {
    lines
      ..add('BEGIN:VEVENT')
      ..add('UID:${_escapeText(event.id)}')
      ..add('DTSTAMP:${_formatUtc(DateTime.now())}')
      ..add('DTSTART:${_formatUtc(event.start)}')
      ..add('DTEND:${_formatUtc(event.end)}')
      ..add('SUMMARY:${_escapeText(event.title)}')
      ..add('DESCRIPTION:${_escapeText(event.description)}');
    if (event.location != null && event.location!.isNotEmpty) {
      lines.add('LOCATION:${_escapeText(event.location!)}');
    }
    lines.add('END:VEVENT');
  }
  lines.add('END:VCALENDAR');

  return '${lines.map(_foldLine).join('\r\n')}\r\n';
}

List<CalendarEvent> icsToEvents(String content) {
  final lines = _unfoldLines(content);
  final events = <CalendarEvent>[];
  final existingIds = myEvents.map((event) => event.id).toSet();
  final importedUids = <String>{};
  List<String>? currentEvent;

  for (final line in lines) {
    if (line.trim().toUpperCase() == 'BEGIN:VEVENT') {
      currentEvent = [];
    } else if (line.trim().toUpperCase() == 'END:VEVENT') {
      if (currentEvent != null) {
        try {
          final event = _parseEvent(currentEvent);
          if (event != null &&
              (event.uid == null ||
                  (!existingIds.contains(event.uid) &&
                      !importedUids.contains(event.uid)))) {
            events.add(event.event);
            if (event.uid != null) importedUids.add(event.uid!);
          }
        } catch (_) {
          // Skip malformed events without discarding the other events.
        }
      }
      currentEvent = null;
    } else if (currentEvent != null) {
      currentEvent.add(line);
    }
  }

  return events;
}

_ParsedEvent? _parseEvent(List<String> lines) {
  final properties = <String, _IcsProperty>{};
  for (final line in lines) {
    final colon = line.indexOf(':');
    if (colon < 0) continue;

    final header = line.substring(0, colon);
    final separator = header.indexOf(';');
    final name = (separator < 0 ? header : header.substring(0, separator))
        .toUpperCase();
    final parameters = <String, String>{};
    if (separator >= 0) {
      for (final parameter in header.substring(separator + 1).split(';')) {
        final equals = parameter.indexOf('=');
        if (equals > 0) {
          parameters[parameter.substring(0, equals).toUpperCase()] =
              parameter.substring(equals + 1).replaceAll('"', '');
        }
      }
    }
    properties.putIfAbsent(
      name,
      () => _IcsProperty(parameters, line.substring(colon + 1)),
    );
  }

  // TODO: recurring events (RRULE) not supported yet
  final startProperty = properties['DTSTART'];
  if (startProperty == null) return null;
  final start = _parseDate(startProperty);
  if (start == null) return null;

  final endProperty = properties['DTEND'];
  final parsedEnd = endProperty == null ? null : _parseDate(endProperty);
  if (endProperty != null && parsedEnd == null) return null;
  final end = parsedEnd?.date ??
      (start.isDate
          ? DateTime(start.date.year, start.date.month, start.date.day + 1)
          : start.date.add(const Duration(hours: 1)));
  final uid = properties['UID']?.value;

  return _ParsedEvent(
    uid: uid,
    event: CalendarEvent(
      title: _unescapeText(properties['SUMMARY']?.value ?? ''),
      description: _unescapeText(properties['DESCRIPTION']?.value ?? ''),
      location: properties['LOCATION'] == null
          ? null
          : _unescapeText(properties['LOCATION']!.value),
      start: start.date,
      end: end,
      fixed: true,
    ),
  );
}

_ParsedDate? _parseDate(_IcsProperty property) {
  final value = property.value;
  final dateOnly = property.parameters['VALUE']?.toUpperCase() == 'DATE' ||
      RegExp(r'^\d{8}$').hasMatch(value);
  final match = RegExp(
    r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})?(Z)?)?$',
    caseSensitive: false,
  ).firstMatch(value);
  if (match == null || (dateOnly && match.group(4) != null)) return null;

  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  final hour = int.tryParse(match.group(4) ?? '0') ?? 0;
  final minute = int.tryParse(match.group(5) ?? '0') ?? 0;
  final second = int.tryParse(match.group(6) ?? '0') ?? 0;
  final isUtc = match.group(7) != null;

  final date = isUtc
      ? DateTime.utc(year, month, day, hour, minute, second)
      : DateTime(year, month, day, hour, minute, second);
  if (date.year != year ||
      date.month != month ||
      date.day != day ||
      date.hour != hour ||
      date.minute != minute ||
      date.second != second) {
    return null;
  }
  return _ParsedDate(isUtc ? date.toLocal() : date, dateOnly);
}

String _formatUtc(DateTime date) {
  final value = date.toUtc();
  return '${_pad(value.year, 4)}${_pad(value.month, 2)}'
      '${_pad(value.day, 2)}T${_pad(value.hour, 2)}'
      '${_pad(value.minute, 2)}${_pad(value.second, 2)}Z';
}

String _pad(int value, int width) => value.toString().padLeft(width, '0');

String _escapeText(String value) => value
    .replaceAll('\\', '\\\\')
    .replaceAll('\r\n', '\n')
    .replaceAll('\r', '\n')
    .replaceAll('\n', '\\n')
    .replaceAll(',', '\\,')
    .replaceAll(';', '\\;');

String _unescapeText(String value) {
  final result = StringBuffer();
  for (var index = 0; index < value.length; index++) {
    final character = value[index];
    if (character == '\\' && index + 1 < value.length) {
      final next = value[++index];
      if (next == 'n' || next == 'N') {
        result.write('\n');
      } else {
        result.write(next);
      }
    } else {
      result.write(character);
    }
  }
  return result.toString();
}

String _foldLine(String line) {
  final result = StringBuffer();
  var columnBytes = 0;
  for (final rune in line.runes) {
    final character = String.fromCharCode(rune);
    final byteLength = rune <= 0x7f
        ? 1
        : rune <= 0x7ff
            ? 2
            : rune <= 0xffff
                ? 3
                : 4;
    if (columnBytes + byteLength > 75) {
      result.write('\r\n ');
      columnBytes = 1;
    }
    result.write(character);
    columnBytes += byteLength;
  }
  return result.toString();
}

List<String> _unfoldLines(String content) {
  final physicalLines = content.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final lines = <String>[];
  for (final line in physicalLines.split('\n')) {
    if ((line.startsWith(' ') || line.startsWith('\t')) && lines.isNotEmpty) {
      lines[lines.length - 1] += line.substring(1);
    } else {
      lines.add(line);
    }
  }
  return lines;
}

class _IcsProperty {
  final Map<String, String> parameters;
  final String value;

  const _IcsProperty(this.parameters, this.value);
}

class _ParsedDate {
  final DateTime date;
  final bool isDate;

  const _ParsedDate(this.date, this.isDate);
}

class _ParsedEvent {
  final String? uid;
  final CalendarEvent event;

  const _ParsedEvent({required this.uid, required this.event});
}
