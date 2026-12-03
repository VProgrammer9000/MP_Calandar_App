import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../models/task.dart';
import '../models/task_draft.dart';
import '../services/llm_service.dart';
import '../utils/dates.dart';
import 'add_task_form.dart';

// Takes a photo or picks one from the gallery, gives back the jpeg or null
// if the user cancelled
typedef PhotoPicker = Future<Uint8List?> Function(ImageSource source);

Future<Uint8List?> _pickWithImagePicker(ImageSource source) async {
  // smaller photos are sent faster and are still easy to read
  final file = await ImagePicker().pickImage(
    source: source,
    maxWidth: 1600,
    maxHeight: 1600,
    imageQuality: 80,
  );
  return file?.readAsBytes();
}

// Black block button used for the main actions on this page
final _blackButtonStyle = TextButton.styleFrom(
  backgroundColor: Colors.black,
  foregroundColor: Colors.white,
  disabledBackgroundColor: Colors.black26,
  disabledForegroundColor: Colors.white,
  shape: const RoundedRectangleBorder(),
  alignment: Alignment.centerLeft,
  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
);

final _outlineButtonStyle = OutlinedButton.styleFrom(
  foregroundColor: Colors.black,
  side: const BorderSide(color: Colors.black),
  shape: const RoundedRectangleBorder(),
  padding: const EdgeInsets.symmetric(vertical: 16),
);

// The user takes a photo of a to-do list, an assignment sheet or a
// whiteboard, the assistant finds the tasks in it, and the user picks
// which ones to add. Gives back the picked tasks as a list of TaskDraft.
class AddByPhoto extends StatefulWidget {
  // only used by the tests, so they don't open the camera or call the API
  final PhotoPicker? pickPhoto;
  final http.Client? client;

  const AddByPhoto({super.key, this.pickPhoto, this.client});

  @override
  State<AddByPhoto> createState() => _AddByPhotoState();
}

class _AddByPhotoState extends State<AddByPhoto> {
  Uint8List? _photo;
  // null until the photo is read
  List<TaskDraft>? _found;
  final Set<int> _picked = {};
  bool _loading = false;
  String? _errorMessage;

  Future<void> _takePhoto(ImageSource source) async {
    final Uint8List? photo;
    try {
      photo = await (widget.pickPhoto ?? _pickWithImagePicker)(source);
    } catch (e) {
      debugPrint('Could not get a photo: $e');
      if (!mounted) return;
      setState(() {
        _errorMessage = source == ImageSource.camera
            ? 'Could not open the camera. Check that Chrono may use it '
                'in the phone settings.'
            : 'Could not open your photos. Check that Chrono may use them '
                'in the phone settings.';
      });
      return;
    }
    // the user went back without picking one
    if (photo == null || !mounted) return;
    setState(() => _photo = photo);
    await _readPhoto();
  }

  Future<void> _readPhoto() async {
    final photo = _photo;
    if (photo == null) return;
    setState(() {
      _loading = true;
      _errorMessage = null;
      _found = null;
      _picked.clear();
    });

    try {
      final tasks = await readTasksFromImage(photo, client: widget.client);
      if (!mounted) return;
      setState(() {
        _found = [
          for (final task in tasks)
            task.id == null ? task.withId(newModelId('task')) : task,
        ];
        // all of them are picked at first, the user can remove some
        _picked.addAll(List.generate(tasks.length, (i) => i));
      });
    } on LlmException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // opens the normal task form filled in with what was read
  Future<void> _editTask(int index) async {
    final draft = _found![index];
    final edited = await showModalBottomSheet<TaskDraft>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(),
      builder: (context) => AddTaskForm(task: Task.fromDraft(draft)),
    );
    if (edited == null || !mounted) return;
    setState(() {
      _found![index] = edited.withId(draft.id!);
      _picked.add(index);
    });
  }

  void _addPicked() {
    final picked = [
      for (var i = 0; i < _found!.length; i++)
        if (_picked.contains(i)) _found![i],
    ];
    Navigator.pop(context, picked);
  }

  @override
  Widget build(BuildContext context) {
    final found = _found;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        const Text(
          'a to-do list, an assignment sheet or a whiteboard',
          style: TextStyle(fontSize: 12, color: Colors.black54),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: _outlineButtonStyle,
                onPressed:
                    _loading ? null : () => _takePhoto(ImageSource.camera),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Take photo'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                style: _outlineButtonStyle,
                onPressed:
                    _loading ? null : () => _takePhoto(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('From photos'),
              ),
            ),
          ],
        ),
        if (_photo != null) ...[
          const SizedBox(height: 16),
          Container(
            height: 180,
            decoration: BoxDecoration(border: Border.all(color: Colors.black)),
            child: Image.memory(
              _photo!,
              fit: BoxFit.cover,
              // a file that is not a picture shows this instead of crashing
              errorBuilder: (context, error, stack) => const Center(
                child: Text(
                  'Could not show this photo',
                  style: TextStyle(color: Colors.black54),
                ),
              ),
            ),
          ),
        ],
        if (_loading) ...[
          const SizedBox(height: 16),
          const Row(
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.black,
                ),
              ),
              SizedBox(width: 12),
              Text('Reading the photo...'),
            ],
          ),
        ],
        if (_errorMessage != null) ...[
          const SizedBox(height: 12),
          Text(_errorMessage!, style: TextStyle(color: Colors.red.shade700)),
          if (_photo != null && !_loading) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              style: _outlineButtonStyle,
              onPressed: _readPhoto,
              child: const Text('Try again'),
            ),
          ],
        ],
        if (found != null && found.isEmpty) ...[
          const SizedBox(height: 16),
          const Text(
            'No tasks found in this photo. Try a photo where the text is '
            'sharp and fills most of the picture.',
          ),
        ],
        if (found != null && found.isNotEmpty) ...[
          const SizedBox(height: 20),
          const Divider(height: 2, thickness: 2, color: Colors.black),
          Padding(
            padding: const EdgeInsets.only(top: 20, bottom: 4),
            child: Text(
              'FOUND ${found.length} '
              '${found.length == 1 ? 'TASK' : 'TASKS'}',
              style: TextStyle(
                fontSize: 12,
                letterSpacing: 1,
                color: Colors.red.shade700,
              ),
            ),
          ),
          const Text(
            'Tap a task to change it',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
          const SizedBox(height: 4),
          for (var i = 0; i < found.length; i++) _buildTaskRow(i, found[i]),
          const SizedBox(height: 16),
          TextButton(
            style: _blackButtonStyle,
            onPressed: _picked.isEmpty ? null : _addPicked,
            child: Text(
              'Add ${_picked.length} '
              '${_picked.length == 1 ? 'task' : 'tasks'}',
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildTaskRow(int index, TaskDraft task) {
    final details = [
      if (task.length != null) formatDuration(task.length!),
      if (task.deadline != null) 'due ${formatShortDate(task.deadline!)}',
      if (task.label != null) task.label!,
      if (task.fixed) 'fixed',
    ].join(' · ');

    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.black12)),
      ),
      child: Row(
        children: [
          Checkbox(
            value: _picked.contains(index),
            activeColor: Colors.black,
            onChanged: (value) {
              setState(() {
                if (value == true) {
                  _picked.add(index);
                } else {
                  _picked.remove(index);
                }
              });
            },
          ),
          Expanded(
            child: InkWell(
              onTap: () => _editTask(index),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (details.isNotEmpty)
                      Text(
                        details,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.black54,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const Icon(Icons.chevron_right, color: Colors.black26),
        ],
      ),
    );
  }
}
