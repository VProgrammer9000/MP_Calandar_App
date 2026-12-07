import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/add_task_form.dart';
import '../widgets/add_event_form.dart';
import '../widgets/add_by_photo.dart';
import '../widgets/add_by_prompt.dart';

enum AddMode { prompt, photo, form }

enum AddType { task, event }

// "Add to my week", lets the user add a task by text prompt, by photo or by
// form. Events can be added by form or by text prompt, the form comes first.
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
  late AddMode _mode =
      widget.type == AddType.event ? AddMode.form : AddMode.prompt;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: SegmentedButton<AddMode>(
                showSelectedIcon: false,
                segments: widget.type == AddType.event
                    ? const [
                        ButtonSegment(value: AddMode.form, label: Text('Form')),
                        ButtonSegment(
                          value: AddMode.prompt,
                          label: Text('Text prompt'),
                        ),
                      ]
                    : const [
                        ButtonSegment(
                          value: AddMode.prompt,
                          label: Text('Text prompt'),
                        ),
                        ButtonSegment(
                          value: AddMode.photo,
                          label: Text('Photo'),
                        ),
                        ButtonSegment(value: AddMode.form, label: Text('Form')),
                      ],
                selected: {_mode},
                onSelectionChanged: (selection) {
                  setState(() => _mode = selection.first);
                },
              ),
            ),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (widget.type == AddType.event) {
      return _mode == AddMode.prompt
          ? const AddByPrompt(forEvent: true)
          : const AddEventForm();
    }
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
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.8,
                    color: AppColors.grey,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Add to my week',
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.6,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Back'),
          ),
        ],
      ),
    );
  }
}
