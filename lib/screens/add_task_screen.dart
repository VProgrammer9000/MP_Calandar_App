import 'package:flutter/material.dart';

import '../widgets/add_task_form.dart';
import '../widgets/add_event_form.dart';
import '../widgets/add_by_photo.dart';
import '../widgets/add_by_prompt.dart';

enum AddMode { prompt, photo, form }

enum AddType { task, event }

// "Add to my week", lets the user add a task by text prompt, by photo or by
// form. Events can only be added by form for now.
class AddTaskScreen extends StatefulWidget {
  final AddType type;

  const AddTaskScreen({
    super.key,
    this.type = AddType.task,
  });

  @override
  State<AddTaskScreen> createState() => _AddTaskScreenState();
}

class _AddTaskScreenState extends State<AddTaskScreen> {
  AddMode _mode = AddMode.prompt;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(),
            const Divider(height: 2, thickness: 2, color: Colors.black),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: SegmentedButton<AddMode>(
                showSelectedIcon: false,
                segments: [
                  const ButtonSegment(
                    value: AddMode.prompt,
                    label: Text('Text prompt'),
                  ),
                  if (widget.type == AddType.task)
                    const ButtonSegment(
                      value: AddMode.photo,
                      label: Text('Photo'),
                    ),
                  const ButtonSegment(value: AddMode.form, label: Text('Form')),
                ],
                selected: {_mode},
                onSelectionChanged: (selection) {
                  setState(() => _mode = selection.first);
                },
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: Colors.black,
                  selectedForegroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  side: const BorderSide(color: Colors.black),
                  shape: const RoundedRectangleBorder(),
                ),
              ),
            ),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (widget.type == AddType.event) return const AddEventForm();
    return switch (_mode) {
      AddMode.prompt => const AddByPrompt(),
      AddMode.photo => const AddByPhoto(),
      AddMode.form => const AddTaskForm(),
    };
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'NEW',
                  style: TextStyle(
                    fontSize: 12,
                    letterSpacing: 1,
                    color: Colors.black54,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Add to my week',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Colors.black,
              side: const BorderSide(color: Colors.black54),
              shape: const RoundedRectangleBorder(),
            ),
            onPressed: () => Navigator.pop(context),
            child: const Text('Back'),
          ),
        ],
      ),
    );
  }
}
