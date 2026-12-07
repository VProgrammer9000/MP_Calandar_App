import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/add_task_form.dart';
import '../widgets/add_by_photo.dart';
import '../widgets/add_by_prompt.dart';

enum AddMode { form, prompt, photo }

// "Add to my week", the same page from the calendar and the task list. The
// user adds a task by form, by text prompt or by photo, and the page gives
// back what was added so the page that opened it can put it in the calendar.
class AddTaskScreen extends StatefulWidget {
  const AddTaskScreen({super.key});

  @override
  State<AddTaskScreen> createState() => _AddTaskScreenState();
}

class _AddTaskScreenState extends State<AddTaskScreen> {
  AddMode _mode = AddMode.form;

  @override
  Widget build(BuildContext context) {
    // in landscape with the keyboard open there is no room for the title,
    // so it is hidden until the keyboard closes again
    final screen = MediaQuery.of(context);
    final lowScreen =
        screen.size.height - screen.viewInsets.bottom < 300;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!lowScreen) _buildHeader(),
            if (!lowScreen) const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: SegmentedButton<AddMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: AddMode.form, label: Text('Form')),
                  ButtonSegment(
                    value: AddMode.prompt,
                    label: Text('Text prompt'),
                  ),
                  ButtonSegment(value: AddMode.photo, label: Text('Photo')),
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
    return switch (_mode) {
      AddMode.form => const AddTaskForm(),
      AddMode.prompt => const AddByPrompt(),
      AddMode.photo => const AddByPhoto(),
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
