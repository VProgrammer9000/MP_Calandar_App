import 'dart:io';

import 'package:chrono/data/sample_data.dart';
import 'package:chrono/models/task.dart';
import 'package:chrono/models/task_draft.dart';
import 'package:chrono/models/task_label.dart';
import 'package:chrono/screens/labels_screen.dart';
import 'package:chrono/services/storage_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory folder;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('chrono_labels');
    storageFolder = folder;
    myLabels
      ..clear()
      ..addAll(defaultLabels);
    myTasks
      ..clear()
      ..add(Task(id: 't1', title: 'Essay', label: 'University', minutes: 60));
    myEvents.clear();
  });

  tearDown(() {
    storageFolder = null;
    myLabels
      ..clear()
      ..addAll(defaultLabels);
    myTasks
      ..clear()
      ..addAll(sampleTasks());
    myEvents
      ..clear()
      ..addAll(sampleEvents());
    folder.deleteSync(recursive: true);
  });

  Future<void> openLabels(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: LabelsScreen()));
  }

  testWidgets('a new label can be added', (tester) async {
    await openLabels(tester);
    expect(find.text('4 LABELS'), findsOneWidget);

    await tester.tap(find.text('+ New label'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Sports');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Sports'), findsOneWidget);
    expect(find.text('5 LABELS'), findsOneWidget);
    expect(myLabels.last.name, 'Sports');
  });

  testWidgets('empty and taken names are not saved', (tester) async {
    await openLabels(tester);
    await tester.tap(find.text('+ New label'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Give the label a name'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'work');
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('There is already a label with this name'), findsOneWidget);
    expect(myLabels.length, 4);
  });

  testWidgets('renaming a label renames it on the tasks', (tester) async {
    await openLabels(tester);
    await tester.tap(find.text('University'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'School');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(myLabels.first.name, 'School');
    expect(myTasks.first.label, 'School');
  });

  testWidgets('deleting a label keeps the task without it', (tester) async {
    await openLabels(tester);
    await tester.tap(find.byTooltip('Delete label').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('lose the label'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('University'), findsNothing);
    expect(myTasks.single.label, isNull);
  });

  test('labels from the assistant must be one of the user labels', () {
    myLabels.add(const TaskLabel('Sports', Colors.black));
    final draft = TaskDraft.fromJson({'title': 'Run', 'label': 'Sports'});
    expect(draft.label, 'Sports');
    expect(TaskDraft.fromJson({'title': 'Run', 'label': 'Gaming'}).label,
        isNull);
  });

  test('lengths from the assistant that make no sense are left out', () {
    expect(TaskDraft.fromJson({'title': 'A', 'split_minutes': 0.4}).splitInto,
        isNull);
    expect(TaskDraft.fromJson({'title': 'A', 'length_minutes': 99999}).length,
        isNull);
    expect(TaskDraft.fromJson({'title': 'A', 'length_minutes': 90}).length,
        const Duration(minutes: 90));
  });
}
