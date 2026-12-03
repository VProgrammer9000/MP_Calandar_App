import 'dart:convert';

import 'package:chrono/models/task_draft.dart';
import 'package:chrono/screens/add_task_screen.dart';
import 'package:chrono/services/llm_service.dart';
import 'package:chrono/widgets/add_by_photo.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// Not a real picture, the tests only check what is sent
final fakePhoto = Uint8List.fromList([1, 2, 3, 4]);

// A fake API that answers with these tasks, and keeps what was sent
MockClient fakeLlm(List<Map<String, dynamic>> tasks,
    {List<Map<String, dynamic>>? sent}) {
  return MockClient((request) async {
    sent?.add(jsonDecode(request.body));
    return http.Response(
      jsonEncode({
        'choices': [
          {
            'message': {
              'content': jsonEncode({'tasks': tasks}),
            },
          },
        ],
      }),
      200,
    );
  });
}

// Opens the photo page on a second page so we can see what it pops with
Future<List<dynamic>> openPhotoPage(
  WidgetTester tester, {
  required http.Client client,
  PhotoPicker? pickPhoto,
}) async {
  tester.view.physicalSize = const Size(400, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final results = <dynamic>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            results.add(
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => Scaffold(
                    body: AddByPhoto(
                      client: client,
                      pickPhoto: pickPhoto ?? (source) async => fakePhoto,
                    ),
                  ),
                ),
              ),
            );
          },
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return results;
}

void main() {
  test('sends the photo to a model that can read images', () async {
    final sent = <Map<String, dynamic>>[];
    final tasks = await readTasksFromImage(
      fakePhoto,
      now: DateTime(2026, 11, 4, 14, 30),
      client: fakeLlm([
        {'title': 'Buy milk'},
        {
          'title': 'Essay',
          'length_minutes': 120,
          'deadline': '2026-11-06T23:59'
        },
      ], sent: sent),
    );

    expect(tasks.map((task) => task.title), ['Buy milk', 'Essay']);
    expect(tasks[1].length, const Duration(hours: 2));
    expect(tasks[1].deadline, DateTime(2026, 11, 6, 23, 59));

    final body = sent.single;
    expect(body['models'], llmImageModels);
    expect(body['models'], isNot(contains('openrouter/free')));
    expect(body['messages'][0]['content'], contains('Wednesday 2026-11-04'));
    final parts = body['messages'][1]['content'] as List;
    expect(
      parts[1]['image_url']['url'],
      'data:image/jpeg;base64,${base64Encode(fakePhoto)}',
    );
  });

  test('tasks without a title are left out', () async {
    final tasks = await readTasksFromImage(
      fakePhoto,
      client: fakeLlm([
        {'title': ''},
        {'title': 'Call mom'},
        {'nothing': 'here'},
      ]),
    );
    expect(tasks.single.title, 'Call mom');
  });

  test('never gives back more than the max', () async {
    final tasks = await readTasksFromImage(
      fakePhoto,
      client: fakeLlm([
        for (var i = 0; i < 30; i++) {'title': 'Task $i'},
      ]),
    );
    expect(tasks.length, maxTasksFromPhoto);
  });

  test('an answer without a task list is an error to show', () async {
    final client = MockClient((request) async => http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'content': 'I can not see any tasks'},
              },
            ],
          }),
          200,
        ));
    expect(
      () => readTasksFromImage(fakePhoto, client: client),
      throwsA(isA<LlmException>()),
    );
  });

  testWidgets('picked tasks are given back, unticked ones are not',
      (tester) async {
    final results = await openPhotoPage(
      tester,
      client: fakeLlm([
        {'title': 'Buy milk'},
        {'title': 'Essay', 'length_minutes': 120},
        {'title': 'Gym'},
      ]),
    );

    await tester.tap(find.text('From photos'));
    await tester.pumpAndSettle();
    expect(find.text('FOUND 3 TASKS'), findsOneWidget);
    expect(find.text('Add 3 tasks'), findsOneWidget);

    // untick the gym
    await tester.tap(find.byType(Checkbox).at(2));
    await tester.pump();
    await tester.tap(find.text('Add 2 tasks'));
    await tester.pumpAndSettle();

    final picked = results.single as List<TaskDraft>;
    expect(picked.map((task) => task.title), ['Buy milk', 'Essay']);
    expect(picked.every((task) => task.id != null), true);
  });

  testWidgets('a photo without tasks says so', (tester) async {
    await openPhotoPage(tester, client: fakeLlm([]));
    await tester.tap(find.text('Take photo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No tasks found'), findsOneWidget);
    expect(find.textContaining('Add '), findsNothing);
  });

  testWidgets('cancelling the camera changes nothing', (tester) async {
    await openPhotoPage(
      tester,
      client: fakeLlm([
        {'title': 'Buy milk'},
      ]),
      pickPhoto: (source) async => null,
    );
    await tester.tap(find.text('Take photo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('FOUND'), findsNothing);
    expect(find.textContaining('Could not'), findsNothing);
  });

  testWidgets('a blocked camera shows a message', (tester) async {
    await openPhotoPage(
      tester,
      client: fakeLlm([]),
      pickPhoto: (source) async =>
          throw PlatformException(code: 'camera_access_denied'),
    );
    await tester.tap(find.text('Take photo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not open the camera'), findsOneWidget);
  });

  testWidgets('no internet shows the error and lets you try again',
      (tester) async {
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      if (calls == 1) throw const SocketExceptionLike();
      return http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {
                'content': jsonEncode({
                  'tasks': [
                    {'title': 'Buy milk'},
                  ],
                }),
              },
            },
          ],
        }),
        200,
      );
    });

    await openPhotoPage(tester, client: client);
    await tester.tap(find.text('From photos'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Check your internet'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('FOUND 1 TASK'), findsOneWidget);
  });

  testWidgets('photo mode is only there for tasks', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AddTaskScreen()));
    expect(find.text('Photo'), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(home: AddTaskScreen(type: AddType.event)),
    );
    expect(find.text('Photo'), findsNothing);
  });
}

// Stands in for a dropped connection
class SocketExceptionLike implements Exception {
  const SocketExceptionLike();
}
