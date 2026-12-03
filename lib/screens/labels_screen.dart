import 'package:flutter/material.dart';

import '../models/task_label.dart';
import '../theme/app_theme.dart';

// Layout follows wireframe 1k. All labels are placeholders for now.
class LabelsScreen extends StatefulWidget {
  const LabelsScreen({super.key});

  @override
  State<LabelsScreen> createState() => _LabelsScreenState();
}

class _LabelsScreenState extends State<LabelsScreen> {
  late List<TaskLabel> _labels = List.of(defaultLabels);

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
                          '${_labels.length} ${_labels.length == 1 ? 'LABEL' : 'LABELS'}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppColors.grey,
                            letterSpacing: 0.8,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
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
            for (var index = 0; index < _labels.length; index++) ...[
              _buildLabelRow(_labels[index], index),
              const Divider(height: 1),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: OutlinedButton(
                onPressed: () => _editLabel(context),
                child:
                    const Text('+ New label', style: TextStyle(fontSize: 16)),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                'Each label carries a scheduling rule (time window, min gap, never-move)',
                style: TextStyle(fontSize: 12, color: AppColors.grey),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editLabel(BuildContext context, [int? index]) async {
    final label = await showDialog<TaskLabel>(
      context: context,
      builder: (context) => _LabelDialog(
        labels: _labels,
        label: index == null ? null : _labels[index],
      ),
    );
    if (!mounted || label == null) return;

    setState(() {
      if (index == null) {
        _labels.add(label);
      } else {
        _labels[index] = label;
      }
    });
    // TODO: save labels and use them in the task forms
  }

  Widget _buildLabelRow(TaskLabel label, int index) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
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
        style: const TextStyle(fontWeight: FontWeight.w500),
      ),
      trailing: const Text('edit', style: TextStyle(color: AppColors.grey)),
      onTap: () => _editLabel(context, index),
    );
  }
}

const _labelColors = [
  AppColors.ink,
  AppColors.darkGrey,
  AppColors.grey,
  AppColors.lightGrey,
  AppColors.red,
  Color(0xFF4CAF50),
  Color(0xFF2196F3),
  Color(0xFFFF9800),
];

class _LabelDialog extends StatefulWidget {
  final List<TaskLabel> labels;
  final TaskLabel? label;

  const _LabelDialog({required this.labels, this.label});

  @override
  State<_LabelDialog> createState() => _LabelDialogState();
}

class _LabelDialogState extends State<_LabelDialog> {
  late final _controller = TextEditingController(text: widget.label?.name);
  late Color _selectedColor = widget.label?.color ?? _labelColors.first;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final name = _controller.text.trim();
    final duplicate = widget.labels.any((label) =>
        label.name.toLowerCase() == name.toLowerCase() &&
        label.name != widget.label?.name);
    if (name.isEmpty || duplicate) {
      setState(() => _error =
          name.isEmpty ? 'Enter a label name.' : 'That label already exists.');
      return;
    }
    Navigator.pop(context, TaskLabel(name, _selectedColor));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.label == null ? 'New label' : 'Edit label'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            readOnly: widget.label != null,
            autofocus: widget.label == null,
            decoration: InputDecoration(
              labelText: 'Name',
              errorText: _error,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final color in _labelColors)
                GestureDetector(
                  onTap: () => setState(() => _selectedColor = color),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _selectedColor == color
                            ? AppColors.ink
                            : Colors.transparent,
                        width: 3,
                      ),
                    ),
                    child: _selectedColor == color
                        ? const Icon(Icons.check, size: 18, color: Colors.white)
                        : null,
                  ),
                ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
