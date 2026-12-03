import 'package:chrono/data/sample_data.dart';
import 'package:chrono/models/calendar_event.dart';
import 'package:chrono/screens/calendar_screen.dart';
import 'package:chrono/utils/dates.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<CalendarEvent> eventsBefore;

  setUp(() => eventsBefore = List.of(myEvents));
  tearDown(() {
    myEvents
      ..clear()
      ..addAll(eventsBefore);
  });

  testWidgets('the date of an event can be changed, not only the time',
      (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: CalendarScreen()));
    await tester.tap(find.text('Mobile Programming lecture'));
    await tester.pumpAndSettle();

    final before =
        myEvents.firstWhere((e) => e.title == 'Mobile Programming lecture');
    // a day in the same month that isn't the event's day
    final newDay = before.start.day == 28 ? 27 : 28;

    // tapping "when" asks for the day first
    await tester.tap(find.textContaining(formatShortDate(before.start)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('$newDay'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    // then the time, cancelling it keeps the old time
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final after = myEvents.firstWhere((e) => e.id == before.id);
    expect(after.start.day, newDay);
    expect(after.start.month, before.start.month);
    expect(after.start.hour, before.start.hour);
    expect(after.start.minute, before.start.minute);
    expect(
        after.end.difference(after.start), before.end.difference(before.start));
  });
}
