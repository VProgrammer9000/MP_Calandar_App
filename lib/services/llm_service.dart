import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/task_draft.dart';
import '../models/task_label.dart';
import '../utils/dates.dart';

// The keys come from the .env file when the app is built, see the README.
// Never write a key in the code because the repo is public.
// Each of us has a free account with 50 requests a day, so when one key has
// used them up the next one is tried. Keys that are not set are left out.
final openRouterApiKeys = const [
  String.fromEnvironment('OPENROUTER_API_KEY'),
  String.fromEnvironment('OPENROUTER_API_KEY_2'),
  String.fromEnvironment('OPENROUTER_API_KEY_3'),
  String.fromEnvironment('OPENROUTER_API_KEY_4'),
].where((key) => key.isNotEmpty).toList();

// The key we got in class. Its account has credit, so a better paid model is
// used with it. It is shared by the whole class, so when it fails or its
// money is used up, the free keys and free models above take over.
const classApiKey = String.fromEnvironment('OPENROUTER_CLASS_KEY');
// cheap, fast, good at JSON and can read photos
const paidModel = 'google/gemini-3.1-flash-lite';
// longest answer from the paid model, so one request can never cost much.
// A photo with many tasks needs the most
const paidMaxTokens = 1500;

// Keys that hit their daily limit or are not valid, with the day (in UTC,
// when OpenRouter resets the limit) so they are tried again the next day
final _usedUpKeys = <String, DateTime>{};

DateTime _todayUtc() {
  final now = DateTime.now().toUtc();
  return DateTime.utc(now.year, now.month, now.day);
}

bool _isUsedUp(String key) => _usedUpKeys[key] == _todayUtc();

@visibleForTesting
void resetUsedUpKeys() => _usedUpKeys.clear();

const openRouterUrl = 'https://openrouter.ai/api/v1/chat/completions';
// A fast free model that can answer in JSON and doesn't think out loud first.
// openrouter/free picked a random one, and the slow ones often took over a
// minute.
const llmModel = 'google/gemma-4-26b-a4b-it:free';
// OpenRouter tries these in order if the one before is down or busy. The last
// one picks any free model, so it is never worse than before. OpenRouter takes
// at most 3 models in total, with llmModel counted.
const llmFallbackModels = [
  'google/gemma-4-31b-it:free',
  'openrouter/free',
];
// For photos. openrouter/free can pick a model that only reads text, so only
// free models that can read images are used here.
const llmImageModels = [
  'google/gemma-4-26b-a4b-it:free',
  'google/gemma-4-31b-it:free',
  'nvidia/nemotron-3.5-super-vl:free',
];

// Has a message that is ok to show to the user
class LlmException implements Exception {
  final String message;

  LlmException(this.message);

  @override
  String toString() => message;
}

// A 429 can mean our key used up its requests for today, or that the free
// model is busy for everyone. Only the first one is fixed by another key.
// OpenRouter says it was the model when the error comes from the provider.
bool _isBusyUpstream(http.Response response) {
  try {
    final metadata = jsonDecode(response.body)['error']['metadata'];
    return metadata is Map &&
        (metadata['provider_name'] != null ||
            '${metadata['limit_source']}'.contains('upstream'));
  } catch (e) {
    return false;
  }
}

// OpenRouter has a limit per minute and one per day. Only the daily one
// means the key is done for today, its message says "per-day"
bool _isDailyLimit(http.Response response) =>
    response.body.toLowerCase().contains('per-day') ||
    response.body.toLowerCase().contains('per day');

// Sends the messages to the LLM and gives back the text of its answer.
// The content of a message is a string, or a list of parts when it has a
// photo. models is the list to try in order, the normal ones if not given.
// A client and keys can be passed in so the tests don't call the real API.
// thinkMore lets the paid model think a bit longer, the chat needs that to
// get the times right.
Future<String> askLlm(
  List<Map<String, dynamic>> messages, {
  bool wantJson = false,
  bool thinkMore = false,
  List<String>? models,
  http.Client? client,
  List<String>? keys,
}) async {
  final allKeys = keys ?? openRouterApiKeys;
  // tests pass their own keys, then the class key is left out
  final classKey = keys == null ? classApiKey : '';
  if (client == null && allKeys.isEmpty && classKey.isEmpty) {
    throw LlmException('The API key is missing. See the README.');
  }

  // first the paid model with the class key
  if (classKey.isNotEmpty && !_isUsedUp(classKey)) {
    final answer = await _askPaidModel(messages, classKey,
        wantJson: wantJson, thinkMore: thinkMore, client: client);
    if (answer != null) return answer;
    if (allKeys.isEmpty) {
      throw LlmException('The assistant had a problem. Try again.');
    }
  }

  // the tests run without any keys
  final keysToTry =
      allKeys.isEmpty ? [''] : allKeys.where((key) => !_isUsedUp(key)).toList();
  if (keysToTry.isEmpty) throw _allUsedUp();

  final modelsToTry = models ?? [llmModel, ...llmFallbackModels];
  final body = <String, dynamic>{
    'model': modelsToTry.first,
    'models': modelsToTry,
    'messages': messages,
    'temperature': 0.2,
  };
  if (wantJson) {
    body['response_format'] = {'type': 'json_object'};
    // only use a free model that can do this
    body['provider'] = {'require_parameters': true};
  }

  final httpClient = client ?? http.Client();
  try {
    late http.Response response;
    // if no key worked, the user is told about the limit before a bad key
    var hitLimit = false;
    var tooFast = false;
    for (final key in keysToTry) {
      // free models can be slow, but waiting longer than this feels broken.
      // It is also how long it takes to notice the wifi went off
      response = await httpClient
          .post(
            Uri.parse(openRouterUrl),
            headers: {
              'Authorization': 'Bearer $key',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 60));

      if (response.statusCode == 429 && _isBusyUpstream(response)) {
        throw LlmException(
            'The free AI models are busy right now. Try again in a minute.');
      }
      // 402 means the key has no credit left
      if (![401, 402, 429].contains(response.statusCode)) break;
      // too many requests in one minute, the key works again soon, so it is
      // not marked as used up. The next key is tried
      if (response.statusCode == 429 && !_isDailyLimit(response)) {
        tooFast = true;
        continue;
      }
      // this key can't be used today, try the next one
      if (response.statusCode != 401) hitLimit = true;
      _usedUpKeys[key] = _todayUtc();
    }

    if ([401, 402, 429].contains(response.statusCode)) {
      if (tooFast) {
        throw LlmException(
            'Too many requests right now. Wait a minute and try again.');
      }
      throw hitLimit ? _allUsedUp() : LlmException('The API key is not valid.');
    }
    if (response.statusCode != 200) {
      throw LlmException('The assistant had a problem '
          '(error ${response.statusCode}). Try again.');
    }

    // bodyBytes so letters like æ or Korean are read correctly
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    // free models sometimes fail with an empty answer
    final choices = data['choices'];
    final content = choices is List && choices.isNotEmpty
        ? choices[0]['message']['content']
        : null;
    if (content is! String || content.trim().isEmpty) {
      throw LlmException('The assistant did not answer. Try again.');
    }
    return content;
  } on LlmException {
    rethrow;
  } on TimeoutException {
    throw LlmException('The assistant took too long. Try again.');
  } catch (e) {
    throw LlmException('Could not reach the assistant. '
        'Check your internet connection.');
  } finally {
    if (client == null) {
      httpClient.close();
    }
  }
}

// One request to the paid model with the class key. Gives back null when it
// did not work, then the free models are tried. No internet is still an
// error right away, the free models would not get through either.
Future<String?> _askPaidModel(
  List<Map<String, dynamic>> messages,
  String key, {
  required bool wantJson,
  bool thinkMore = false,
  http.Client? client,
}) async {
  final body = <String, dynamic>{
    'model': paidModel,
    'messages': messages,
    'temperature': 0.2,
    'max_tokens': thinkMore ? paidMaxTokens * 3 : paidMaxTokens,
    // no long thinking first, the answers are short and should come fast
    'reasoning': {'effort': thinkMore ? 'medium' : 'low'},
  };
  if (wantJson) body['response_format'] = {'type': 'json_object'};

  final httpClient = client ?? http.Client();
  try {
    final response = await httpClient
        .post(
          Uri.parse(openRouterUrl),
          headers: {
            'Authorization': 'Bearer $key',
            'Content-Type': 'application/json',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 60));

    // not valid, out of money or used up for today: don't try it again today
    if (response.statusCode == 401 ||
        response.statusCode == 402 ||
        (response.statusCode == 429 && _isDailyLimit(response))) {
      _usedUpKeys[key] = _todayUtc();
      return null;
    }
    if (response.statusCode != 200) return null;

    final data = jsonDecode(utf8.decode(response.bodyBytes));
    final choices = data['choices'];
    final content = choices is List && choices.isNotEmpty
        ? choices[0]['message']['content']
        : null;
    if (content is! String || content.trim().isEmpty) return null;
    return content;
  } on TimeoutException {
    throw LlmException('The assistant took too long. Try again.');
  } on http.ClientException {
    throw LlmException('Could not reach the assistant. '
        'Check your internet connection.');
  } catch (e) {
    // an answer we could not read, the free models get a try
    return null;
  } finally {
    if (client == null) httpClient.close();
  }
}

LlmException _allUsedUp() =>
    LlmException('The assistant has used all its requests for today. '
        'Try again tomorrow.');

// Asks the LLM to pick out the task details from what the user wrote
Future<TaskDraft> readTaskFromPrompt(
  String prompt, {
  DateTime? now,
  http.Client? client,
}) async {
  final answer = await askLlm(
    [
      {'role': 'system', 'content': buildReadTaskPrompt(now ?? DateTime.now())},
      {'role': 'user', 'content': prompt},
    ],
    wantJson: true,
    client: client,
  );

  try {
    // some models put text around the JSON even if we ask them not to
    final json =
        answer.substring(answer.indexOf('{'), answer.lastIndexOf('}') + 1);
    return TaskDraft.fromJson(jsonDecode(json));
  } catch (e) {
    throw LlmException(
        'Could not understand that. Try writing it differently.');
  }
}

String buildReadTaskPrompt(DateTime now) {
  return '''
You read a task or event that a user wrote for their calendar app.
${_todayLine(now)}

Respond only with JSON with exactly these keys:
${_taskRules()}''';
}

String _todayLine(DateTime now) {
  final weekday = weekdayNames[now.weekday - 1];
  final today = '${now.year}-${twoDigits(now.month)}-${twoDigits(now.day)}';
  return 'Today is $weekday $today and the time is ${formatTime(now)}.';
}

// The keys of one task and how to fill them in, used for text and photos
String _taskRules() {
  final labels = myLabels.map((label) => label.name).join(', ');
  return '''
- "title": short name of the task, as a string
- "description": optional details, as a string or null
- "location": optional location, as a string or null
- "length_minutes": total time for the whole task as a number, null if not said
- "split_minutes": length of one block as a number, null if not said
- "earliest_start": when it can start at the earliest, null if not said
- "deadline": when it must be done, null if not said
- "label": one of $labels, null if none fits
- "fixed": true only if the user gave an exact time, otherwise false
- "priority": "high", "normal" or "low"

Write dates as local time like 2026-01-31T14:00, without a time zone.

Rules:
- "before Friday" means the deadline is the start of that Friday, at 00:00.
- "by Friday" means the deadline is the end of that Friday, at 23:59.
- "this week" means the deadline is the coming Sunday at 23:59.
- Repeated tasks like "Gym 3x" are 3 blocks. Use one hour per block if the time
  is not said, so split_minutes is 60 and length_minutes is 180.
- If the task is at an exact time, put that time in earliest_start.
- "14-16" or "from 2 to 4pm" means earliest_start at 14:00 and length_minutes
  120.
- Missing optional fields must be null (or an empty string for description).
''';
}

// Most tasks taken from one photo, so a long page doesn't fill the list
const maxTasksFromPhoto = 20;

// Asks the LLM to find the tasks in a photo, like a to-do list, an
// assignment sheet or a whiteboard. Gives back an empty list if there are
// none. The photo is sent as a jpeg.
Future<List<TaskDraft>> readTasksFromImage(
  Uint8List jpeg, {
  DateTime? now,
  http.Client? client,
}) async {
  final answer = await askLlm(
    [
      {
        'role': 'system',
        'content': buildReadImagePrompt(now ?? DateTime.now())
      },
      {
        'role': 'user',
        'content': [
          {'type': 'text', 'text': 'Find the tasks in this photo.'},
          {
            'type': 'image_url',
            'image_url': {
              'url': 'data:image/jpeg;base64,${base64Encode(jpeg)}',
            },
          },
        ],
      },
    ],
    wantJson: true,
    models: llmImageModels,
    client: client,
  );

  final List list;
  try {
    // some models put text around the JSON even if we ask them not to
    final json =
        answer.substring(answer.indexOf('{'), answer.lastIndexOf('}') + 1);
    list = jsonDecode(json)['tasks'] as List;
  } catch (e) {
    throw LlmException('Could not read the photo. Try again.');
  }

  final tasks = <TaskDraft>[];
  for (final item in list) {
    try {
      tasks.add(TaskDraft.fromJson(item as Map<String, dynamic>));
    } catch (e) {
      // a task without a title is left out, the rest are still shown
      debugPrint('Left out a task from the photo: $item ($e)');
    }
    if (tasks.length == maxTasksFromPhoto) break;
  }
  return tasks;
}

String buildReadImagePrompt(DateTime now) {
  return '''
You read a photo that a user took for their calendar app, like a to-do list,
an assignment sheet, a whiteboard or a note. Find every task in it.
${_todayLine(now)}

Respond only with JSON like {"tasks": [...]}. Use an empty list if the photo
has no tasks in it. Each task has exactly these keys:
${_taskRules()}
More rules for photos:
- One task per item on a list. Don't add tasks that are not in the photo.
- Keep the titles in the language they are written in.
- Ticked off or crossed out items are done, leave them out.
''';
}
