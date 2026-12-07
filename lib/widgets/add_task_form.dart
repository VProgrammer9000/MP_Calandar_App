import 'package:flutter/material.dart';

import '../models/task.dart';
import '../models/task_draft.dart';
import '../models/task_label.dart';
import '../theme/app_theme.dart';
import '../utils/dates.dart';

// null means the task stays one block
const _splitOptions = <Duration?>[
  null,
  Duration(minutes: 30),
  Duration(hours: 1),
  Duration(hours: 2),
  Duration(hours: 3),
];

// 1h: add a task by filling in every field yourself.
// With a task it is filled in with that task, for editing it.
class AddTaskForm extends StatefulWidget {
  final Task? task;

  const AddTaskForm({super.key, this.task});

  @override
  State<AddTaskForm> createState() => _AddTaskFormState();
}

class _AddTaskFormState extends State<AddTaskForm> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _locationController = TextEditingController();
  final _startController = TextEditingController();
  final _deadlineController = TextEditingController();
  final _lengthController = TextEditingController();

  DateTime? _earliestStart;
  DateTime? _deadline;
  Duration? _splitInto;
  String? _label;
  bool _fixed = false;
  Priority _priority = Priority.normal;

  @override
  void initState() {
    super.initState();
    final task = widget.task;
    if (task == null) return;
    _titleController.text = task.title;
    _descriptionController.text = task.description;
    _locationController.text = task.location ?? '';
    // 90 minutes -> "1.5", 120 -> "2"
    _lengthController.text =
        '${task.minutes / 60}'.replaceAll(RegExp(r'\.0$'), '');
    _earliestStart = task.earliestStart;
    _deadline = task.deadline;
    _fixed = task.fixed;
    if (_earliestStart != null) {
      _startController.text = _formatStart(_earliestStart!);
    }
    if (_deadline != null) {
      _deadlineController.text = formatShortDate(_deadline!);
    }
    _splitInto = task.splitInto;
    _label = task.label;
    _priority = task.priority;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _locationController.dispose();
    _startController.dispose();
    _deadlineController.dispose();
    _lengthController.dispose();
    super.dispose();
  }

  Future<void> _pickStart() async {
    final today = dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _earliestStart != null && _earliestStart!.isAfter(today)
          ? _earliestStart!
          : today,
      firstDate: today,
      lastDate: addDays(today, 365 * 2),
    );
    if (picked == null || !mounted) return;
    var start = picked;
    // a fixed task happens at an exact time, so the time is picked too
    if (_fixed) {
      final time = await showTimePicker(
        context: context,
        initialTime: _earliestStart != null
            ? TimeOfDay.fromDateTime(_earliestStart!)
            : const TimeOfDay(hour: 9, minute: 0),
      );
      if (time == null) return;
      start = DateTime(
          picked.year, picked.month, picked.day, time.hour, time.minute);
    }
    setState(() {
      _earliestStart = start;
      _startController.text = _formatStart(start);
    });
  }

  String _formatStart(DateTime start) => _fixed
      ? '${formatShortDate(start)} ${formatTime(start)}'
      : formatShortDate(start);

  // the start changes meaning with the type, so it is picked again
  void _setFixed(bool fixed) {
    setState(() {
      _fixed = fixed;
      _earliestStart = null;
      _startController.clear();
    });
  }

  Future<void> _pickDeadline() async {
    final first = _earliestStart ?? dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate:
          _deadline != null && !_deadline!.isBefore(first) ? _deadline! : first,
      firstDate: first,
      lastDate: addDays(first, 365 * 2),
    );
    if (picked == null) return;
    setState(() {
      _deadline = picked;
      _deadlineController.text = formatShortDate(picked);
    });
  }

  // "1.5" or "1,5" -> 1h 30m
  Duration? _parseLength(String text) {
    final hours = double.tryParse(text.trim().replaceAll(',', '.'));
    // from 5 minutes up to a full day, longer tasks can be split up
    if (hours == null || hours * 60 < 5 || hours > 24) return null;
    return Duration(minutes: (hours * 60).round());
  }

  void _schedule() {
    if (!_formKey.currentState!.validate()) return;

    final task = TaskDraft(
      title: _titleController.text.trim(),
      description: _descriptionController.text.trim(),
      location: _locationController.text.trim().isEmpty
          ? null
          : _locationController.text.trim(),
      earliestStart: _earliestStart,
      // a fixed task is one block at its start time
      deadline: _fixed ? null : _deadline,
      length: _parseLength(_lengthController.text),
      splitInto: _fixed ? null : _splitInto,
      label: _label,
      fixed: _fixed,
      priority: _priority,
    );
    Navigator.pop(context, task);
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      // not a ListView: it only builds the fields on screen, so the title
      // check was skipped when you scrolled down to the button
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _fieldLabel('title'),
            TextFormField(
              controller: _titleController,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 80,
              buildCounter: nearLimitCounter,
              decoration: _inputDecoration(),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Give it a title'
                  : null,
            ),
            const SizedBox(height: 16),
            _fieldLabel('description'),
            TextFormField(
              controller: _descriptionController,
              maxLines: 2,
              maxLength: 300,
              buildCounter: nearLimitCounter,
              decoration: _inputDecoration(),
            ),
            const SizedBox(height: 16),
            _fieldLabel('location'),
            TextFormField(
              controller: _locationController,
              maxLength: 80,
              buildCounter: nearLimitCounter,
              decoration:
                  _inputDecoration(hintText: 'Room 310, Library, Online'),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _fieldLabel(_fixed ? 'start' : 'earliest start'),
                      TextFormField(
                        controller: _startController,
                        readOnly: true,
                        onTap: _pickStart,
                        decoration: _inputDecoration(
                          suffixIcon:
                              const Icon(Icons.event_outlined, size: 18),
                        ),
                        validator: (_) => _fixed && _earliestStart == null
                            ? 'Pick when it is'
                            : null,
                      ),
                    ],
                  ),
                ),
                if (!_fixed) const SizedBox(width: 12),
                if (!_fixed)
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _fieldLabel('deadline'),
                        TextFormField(
                          controller: _deadlineController,
                          readOnly: true,
                          onTap: _pickDeadline,
                          decoration: _inputDecoration(
                            suffixIcon:
                                const Icon(Icons.event_outlined, size: 18),
                          ),
                          validator: (_) => _deadline != null &&
                                  _earliestStart != null &&
                                  _deadline!.isBefore(_earliestStart!)
                              ? 'Before the start'
                              : null,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _fieldLabel('length'),
                      TextFormField(
                        controller: _lengthController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: _inputDecoration(suffixText: 'h'),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return null;
                          }
                          return _parseLength(value) == null
                              ? 'Hours, 0.1 to 24'
                              : null;
                        },
                      ),
                    ],
                  ),
                ),
                if (!_fixed) const SizedBox(width: 12),
                if (!_fixed)
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _fieldLabel('split into'),
                        DropdownButtonFormField<Duration?>(
                          initialValue: _splitInto,
                          isExpanded: true,
                          decoration: _inputDecoration(),
                          items: [
                            for (final option in _splitOptions)
                              DropdownMenuItem(
                                value: option,
                                child: Text(
                                  option == null
                                      ? 'One block'
                                      : '${formatDuration(option)} blocks',
                                ),
                              ),
                          ],
                          onChanged: (value) =>
                              setState(() => _splitInto = value),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            _fieldLabel('label'),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final label in myLabels)
                  ChoiceChip(
                    selected: _label == label.name,
                    showCheckmark: false,
                    selectedColor: AppColors.ink,
                    backgroundColor: AppColors.field,
                    side: BorderSide.none,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    labelPadding: const EdgeInsets.only(left: 2, right: 4),
                    avatarBoxConstraints: const BoxConstraints.tightFor(
                      width: 14,
                      height: 14,
                    ),
                    avatar: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: label.color,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    label: Text(
                      label.name,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color:
                            _label == label.name ? Colors.white : AppColors.ink,
                      ),
                    ),
                    onSelected: (selected) {
                      setState(() => _label = selected ? label.name : null);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 16),
            _fieldLabel('type'),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('Flexible')),
                  ButtonSegment(value: true, label: Text('Fixed')),
                ],
                selected: {_fixed},
                onSelectionChanged: (selection) => _setFixed(selection.first),
              ),
            ),
            const SizedBox(height: 16),
            _fieldLabel('priority'),
            RadioGroup<Priority>(
              groupValue: _priority,
              onChanged: (value) {
                if (value != null) setState(() => _priority = value);
              },
              child: Row(
                children: [
                  for (final priority in Priority.values)
                    Expanded(
                      child: RadioListTile<Priority>(
                        value: priority,
                        activeColor: AppColors.ink,
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        title: Text(
                          priority.name[0].toUpperCase() +
                              priority.name.substring(1),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              ),
              onPressed: _schedule,
              child: Text(widget.task == null ? 'Add task' : 'Save changes'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              ),
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fieldLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.grey,
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    String? suffixText,
    Widget? suffixIcon,
    String? hintText,
  }) {
    return InputDecoration(
      isDense: true,
      suffixText: suffixText,
      suffixIcon: suffixIcon,
      hintText: hintText,
    );
  }
}
