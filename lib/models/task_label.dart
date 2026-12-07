import 'package:flutter/material.dart';

class TaskLabel {
  final String name;
  final Color color;

  const TaskLabel(this.name, this.color);

  Map<String, dynamic> toJson() => {
        'name': name,
        'color': color.toARGB32(),
      };

  factory TaskLabel.fromJson(Map<String, dynamic> json) {
    final name = json['name'];
    if (name is! String || name.trim().isEmpty) {
      throw const FormatException('The label has no name');
    }
    final color = json['color'];
    return TaskLabel(name, Color(color is int ? color : 0xFF000000));
  }
}

// What every new account starts with
const defaultLabels = [
  TaskLabel('University', Colors.black),
  TaskLabel('Work', Color(0xFF757575)),
  TaskLabel('Health', Color(0xFFBDBDBD)),
  TaskLabel('Personal', Color(0xFFD32F2F)),
];

// The colors a label can have, they fit the rest of the app
const labelColors = [
  Colors.black,
  Color(0xFF424242),
  Color(0xFF757575),
  Color(0xFFBDBDBD),
  Color(0xFFD32F2F),
  Color(0xFFEF9A9A),
];

const maxLabels = 10;
const maxLabelNameLength = 20;

// The user's labels, kept here like myTasks so every page sees the same list
final List<TaskLabel> myLabels = [...defaultLabels];
