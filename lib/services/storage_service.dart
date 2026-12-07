import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../data/sample_data.dart';
import '../models/app_settings.dart';
import '../models/calendar_event.dart';
import '../models/task.dart';
import '../models/task_label.dart';

// Saves the tasks, events and settings as json files in the app documents
// folder, so they are still there when the app is opened again.

// only set by the tests, so they can use a temp folder
Directory? storageFolder;

// The id of the account that is logged in. Its data goes in its own folder,
// so two accounts on the same phone don't see each other's tasks.
String? userFolderName;

// Where the accounts are kept, the same for every user
Future<Directory> getBaseFolder() async {
  return storageFolder ?? await getApplicationDocumentsDirectory();
}

Future<Directory> _getFolder() async {
  final base = await getBaseFolder();
  if (userFolderName == null) return base;
  return Directory('${base.path}/users/$userFolderName')
      .create(recursive: true);
}

// Reads the saved tasks and events into myTasks and myEvents.
// If nothing is saved yet the sample data stays.
Future<void> loadData() async {
  try {
    final folder = await _getFolder();

    final tasksFile = File('${folder.path}/tasks.json');
    if (await tasksFile.exists()) {
      final list = jsonDecode(await tasksFile.readAsString()) as List;
      final tasks = list.map((item) => Task.fromJson(item)).toList();
      myTasks
        ..clear()
        ..addAll(tasks);
    }

    final eventsFile = File('${folder.path}/events.json');
    if (await eventsFile.exists()) {
      final list = jsonDecode(await eventsFile.readAsString()) as List;
      final events = list.map((item) => CalendarEvent.fromJson(item)).toList();
      myEvents
        ..clear()
        ..addAll(events);
    }

    final labelsFile = File('${folder.path}/labels.json');
    if (await labelsFile.exists()) {
      final list = jsonDecode(await labelsFile.readAsString()) as List;
      final labels = list.map((item) => TaskLabel.fromJson(item)).toList();
      myLabels
        ..clear()
        ..addAll(labels);
    }
  } catch (e) {
    // a broken file should not stop the app from starting
    debugPrint('Could not load the saved data: $e');
  }
  await loadSettings();
}

// Reads the saved settings into mySettings. Without a file the defaults stay.
Future<void> loadSettings() async {
  try {
    final file = File('${(await _getFolder()).path}/settings.json');
    if (await file.exists()) {
      final json = jsonDecode(await file.readAsString());
      mySettings.value = AppSettings.fromJson(json as Map<String, dynamic>);
    }
  } catch (e) {
    debugPrint('Could not load the settings: $e');
  }
}

// Changes the settings everywhere in the app and saves them
Future<void> saveSettings(AppSettings settings) async {
  mySettings.value = settings;
  try {
    final file = File('${(await _getFolder()).path}/settings.json');
    await file.writeAsString(jsonEncode(settings.toJson()));
  } catch (e) {
    debugPrint('Could not save the settings: $e');
  }
}

// Writes myTasks, myEvents and myLabels to the files. Called after every change.
Future<void> saveData() async {
  try {
    final folder = await _getFolder();
    final tasks = myTasks.map((task) => task.toJson()).toList();
    final events = myEvents.map((event) => event.toJson()).toList();
    await File('${folder.path}/tasks.json').writeAsString(jsonEncode(tasks));
    await File('${folder.path}/events.json').writeAsString(jsonEncode(events));
    final labels = myLabels.map((label) => label.toJson()).toList();
    await File('${folder.path}/labels.json').writeAsString(jsonEncode(labels));
  } catch (e) {
    debugPrint('Could not save the data: $e');
  }
}
