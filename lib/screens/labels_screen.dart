import 'package:flutter/material.dart';

import '../data/sample_data.dart';
import '../models/calendar_event.dart';
import '../models/task.dart';
import '../models/task_label.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';

// Layout follows wireframe 1k. The user can add, rename, recolor and delete
// labels. The add form, the task sheet and the assistant use the same list.
class LabelsScreen extends StatefulWidget {
  const LabelsScreen({super.key});

  @override
  State<LabelsScreen> createState() => _LabelsScreenState();
}

class _LabelsScreenState extends State<LabelsScreen> {
  int _taskCount(String name) =>
      myTasks.where((task) => task.label == name).length;

  // tasks and calendar blocks with the old name get the new one, or no
  // label at all when newName is null
  void _changeLabelOnTasks(String oldName, String? newName) {
    for (int i = 0; i < myTasks.length; i++) {
      if (myTasks[i].label == oldName) {
        myTasks[i] = Task.fromJson({...myTasks[i].toJson(), 'label': newName});
      }
    }
    for (int i = 0; i < myEvents.length; i++) {
      if (myEvents[i].label == oldName) {
        myEvents[i] = CalendarEvent.fromJson(
            {...myEvents[i].toJson(), 'label': newName});
      }
    }
  }

  Future<void> _addLabel() async {
    if (myLabels.length >= maxLabels) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('You can have at most $maxLabels labels'),
      ));
      return;
    }
    final label = await showDialog<TaskLabel>(
      context: context,
      builder: (context) => const _LabelDialog(),
    );
    if (label == null) return;
    setState(() => myLabels.add(label));
    saveData();
  }

  Future<void> _editLabel(int index) async {
    final old = myLabels[index];
    final label = await showDialog<TaskLabel>(
      context: context,
      builder: (context) => _LabelDialog(label: old),
    );
    if (label == null) return;
    setState(() {
      myLabels[index] = label;
      if (label.name != old.name) _changeLabelOnTasks(old.name, label.name);
    });
    saveData();
  }

  Future<void> _deleteLabel(int index) async {
    final label = myLabels[index];
    final count = _taskCount(label.name);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "${label.name}"?'),
        content: Text(count == 0
            ? 'No tasks use this label.'
            : 'The $count ${count == 1 ? 'task' : 'tasks'} with this label '
                'stay, they just lose the label.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() {
      myLabels.removeAt(index);
      _changeLabelOnTasks(label.name, null);
    });
    saveData();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${myLabels.length} LABELS',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppColors.grey,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Labels',
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () {
                      Navigator.pop(context);
                    },
                    child: const Text('Back'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            if (myLabels.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'No labels yet',
                  style: TextStyle(color: AppColors.grey),
                ),
              ),
            for (int i = 0; i < myLabels.length; i++) ...[
              _buildLabelRow(i),
              const Divider(height: 1),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: OutlinedButton(
                onPressed: _addLabel,
                child:
                    const Text('+ New label', style: TextStyle(fontSize: 16)),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                'Labels group your tasks, the assistant uses them too. '
                'Tap a label to rename it or change its color.',
                style: TextStyle(fontSize: 12, color: AppColors.grey),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLabelRow(int index) {
    final label = myLabels[index];
    final count = _taskCount(label.name);
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 20, right: 8),
      leading: Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: label.color,
          borderRadius: BorderRadius.circular(smallRadius),
        ),
      ),
      title: Text(
        label.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w500),
      ),
      subtitle: Text(
        count == 1 ? '1 task' : '$count tasks',
        style: const TextStyle(color: AppColors.grey),
      ),
      trailing: IconButton(
        tooltip: 'Delete label',
        icon: const Icon(Icons.delete_outline, color: AppColors.grey),
        onPressed: () => _deleteLabel(index),
      ),
      onTap: () => _editLabel(index),
    );
  }
}

// Name and color of a new label, or of the one being edited
class _LabelDialog extends StatefulWidget {
  final TaskLabel? label;

  const _LabelDialog({this.label});

  @override
  State<_LabelDialog> createState() => _LabelDialogState();
}

class _LabelDialogState extends State<_LabelDialog> {
  late final _controller = TextEditingController(text: widget.label?.name);
  late Color _color = widget.label?.color ?? labelColors.first;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final name = _controller.text.trim();
    final taken = myLabels.any((label) =>
        label != widget.label &&
        label.name.toLowerCase() == name.toLowerCase());
    if (name.isEmpty) {
      setState(() => _error = 'Give the label a name');
    } else if (taken) {
      setState(() => _error = 'There is already a label with this name');
    } else {
      Navigator.pop(context, TaskLabel(name, _color));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.label == null ? 'New label' : 'Edit label'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _controller,
              autofocus: widget.label == null,
              maxLength: maxLabelNameLength,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                hintText: 'Like Sports',
                errorText: _error,
              ),
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final color in labelColors)
                  GestureDetector(
                    onTap: () => setState(() => _color = color),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(smallRadius),
                      ),
                      // a check mark on the picked color
                      child: _color == color
                          ? Icon(
                              Icons.check,
                              size: 18,
                              color: color.computeLuminance() > 0.4
                                  ? AppColors.ink
                                  : Colors.white,
                            )
                          : null,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
