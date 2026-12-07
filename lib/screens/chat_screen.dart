import 'dart:math';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../data/sample_data.dart';
import '../models/app_settings.dart';
import '../models/calendar_change.dart';
import '../models/calendar_event.dart';
import '../services/chat_service.dart';
import '../services/llm_service.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../utils/dates.dart';
import '../widgets/message_appear.dart';
import '../widgets/typing_dots.dart';

enum PreviewTab { calendar, changes }

class ChatScreen extends StatefulWidget {
  // only used by the tests, so they don't call the real API
  final http.Client? client;

  const ChatScreen({super.key, this.client});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

// One bubble in the chat. The plan is only set on answers from the assistant.
class _Message {
  final String text;
  final bool isUser;
  final ChatPlan? plan;
  // null until the user accepts or rejects the plan
  final bool? accepted;

  const _Message(
    this.text, {
    this.isUser = false,
    this.plan,
    this.accepted,
  });

  // the changes can be reviewed until the user has accepted or rejected them
  bool get showReview =>
      plan != null && plan!.changes.isNotEmpty && accepted == null;

  // What the LLM gets to see of this message when the next one is sent.
  // Errors are left out, they were never an answer from the LLM.
  Map<String, String>? toHistory() {
    if (isUser) return {'role': 'user', 'content': text};
    if (plan == null) return null;
    return _assistantTurn(text, plan!, accepted);
  }
}

// An answer from the LLM for the history, with the changes it proposed and
// whether the user accepted them
Map<String, String> _assistantTurn(
    String reply, ChatPlan plan, bool? accepted) {
  if (plan.changes.isEmpty) return {'role': 'assistant', 'content': reply};

  final status = switch (accepted) {
    true => 'The user accepted these, they are in the calendar now:',
    false => 'The user rejected these, nothing was changed:',
    null => 'Not accepted yet, so they are not in the calendar:',
  };
  final changes = plan.changes.map((c) => '- ${c.describe()}').join('\n');
  return {'role': 'assistant', 'content': '$reply\n\n$status\n$changes'};
}

// longest message the user can type, more is not needed to ask for a change
const maxChatLength = 500;

// Kept outside the screen, so the chat is still there after switching tabs.
// It is gone when the app is closed.
final List<_Message> _messages = [];

// also used on log out, so the next account doesn't see this chat
void clearChat() => _messages.clear();

// the answer the chat is waiting for. Also kept outside the screen, so going
// to another tab and back still shows that the assistant is busy
Future<void>? _pendingAnswer;

class _ChatScreenState extends State<ChatScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  // the messages from before the screen was opened don't pop in again
  late final _shownBefore = {..._messages};

  bool get _loading => _pendingAnswer != null;

  @override
  void initState() {
    super.initState();
    _scrollToEnd();
    // came back to the tab while the assistant was still busy
    _pendingAnswer?.then((_) {
      if (mounted) setState(() {});
      _scrollToEnd();
    });
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // so the newest message is always on screen
  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _sendMessage() async {
    final message = _messageController.text.trim();
    if (message.isEmpty) return;
    // the chat so far, before the new message is added to it
    final history = [
      for (final m in _messages)
        if (m.toHistory() != null) m.toHistory()!,
    ];
    setState(() {
      _messages.add(_Message(message, isUser: true));
      _messageController.clear();
      _pendingAnswer = _getAnswer(message, history);
    });
    _scrollToEnd();
    await _pendingAnswer;
    if (mounted) setState(() {});
    _scrollToEnd();
  }

  // the answer is kept even if the user went to another tab while waiting
  Future<void> _getAnswer(
      String message, List<Map<String, String>> history) async {
    try {
      final plan = await planChanges(message, myEvents,
          tasks: myTasks, history: history, client: widget.client);
      // with "Ask before changing my calendar" turned off in the settings
      // the changes go in right away, without the review page
      final applyNow =
          !mySettings.value.askBeforeChanging && plan.changes.isNotEmpty;
      if (applyNow) {
        applyChanges(plan.changes, myEvents);
        saveData();
      }
      _messages.add(
          _Message(plan.reply, plan: plan, accepted: applyNow ? true : null));
      if (applyNow && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('The changes are in your calendar.'),
        ));
      }
    } on LlmException catch (e) {
      _messages.add(_Message(e.message));
    } catch (e) {
      _messages.add(_Message('Something went wrong, please try again.'));
    } finally {
      _pendingAnswer = null;
    }
  }

  Future<void> _clearChat() async {
    final clear = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear chat?'),
        content: const Text(
            'The messages are removed. Changes you accepted stay in your calendar.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (clear == true && mounted) setState(clearChat);
  }

  Future<void> _openPreview(_Message message) async {
    // the chat up to and with this answer, so the review page can refine it
    final index = _messages.indexOf(message);
    final history = [
      for (final m in _messages.take(index + 1))
        if (m.toHistory() != null) m.toHistory()!,
    ];

    final result = await Navigator.of(context).push<(bool, ChatPlan)>(
      MaterialPageRoute(
        builder: (_) => ChangePreviewScreen(
          plan: message.plan!,
          history: history,
          client: widget.client,
        ),
      ),
    );
    // null means the user went back without deciding
    if (result == null) return;
    final (accepted, plan) = result;
    // a plan can only be accepted or rejected once. The plan can be a refined
    // one, so the next messages know what was really accepted
    _messages[_messages.indexOf(message)] =
        _Message(message.text, plan: plan, accepted: accepted);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Calendar assistant'),
        actions: [
          IconButton(
            tooltip: 'Clear chat',
            icon: const Icon(Icons.delete_outline),
            // not while waiting, the answer would end up in the new chat
            onPressed: _messages.isEmpty || _loading ? null : _clearChat,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                children: [
                  const _ChatBubble(
                    text:
                        'Hi! Tell me what you would like to add, move, or remove.',
                    isUser: false,
                  ),
                  for (final (i, message) in _messages.indexed)
                    // keyed by position, so a message that gets replaced after
                    // a review keeps its state and doesn't pop in again
                    MessageAppear(
                      key: ValueKey(i),
                      fromRight: message.isUser,
                      animate: !_shownBefore.contains(message),
                      child: _ChatBubble(
                        text: message.text,
                        isUser: message.isUser,
                        showReviewButton: message.showReview,
                        onReviewChanges: () => _openPreview(message),
                      ),
                    ),
                  if (_loading)
                    const MessageAppear(
                      key: ValueKey('thinking'),
                      fromRight: false,
                      child: _TypingBubble(),
                    ),
                ],
              ),
            ),
            _Composer(
              controller: _messageController,
              // only one message at a time
              onSend: _loading ? null : _sendMessage,
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  final String text;
  final bool isUser;
  final bool showReviewButton;
  final VoidCallback? onReviewChanges;

  const _ChatBubble({
    required this.text,
    required this.isUser,
    this.showReviewButton = false,
    this.onReviewChanges,
  });

  @override
  Widget build(BuildContext context) {
    final bubbleColor = isUser ? AppColors.ink : AppColors.field;
    final textColor = isUser ? Colors.white : AppColors.ink;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 330),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: bubbleColor,
          // the corner on the side of the sender is a bit sharper
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(radius),
            topRight: const Radius.circular(radius),
            bottomLeft: Radius.circular(isUser ? radius : 4),
            bottomRight: Radius.circular(isUser ? 4 : radius),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(text,
                style: TextStyle(color: textColor, fontSize: 15, height: 1.35)),
            if (showReviewButton) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: onReviewChanges,
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.white,
                  minimumSize: const Size(64, 40),
                ),
                child: const Text('Review changes'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// Looks like an answer from the assistant, with bouncing dots instead of text
class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        decoration: const BoxDecoration(
          color: AppColors.field,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(radius),
            topRight: Radius.circular(radius),
            bottomLeft: Radius.circular(4),
            bottomRight: Radius.circular(radius),
          ),
        ),
        child: const TypingDots(),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback? onSend;

  const _Composer({required this.controller, required this.onSend});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      // a thin line on top instead of a shadow
      shape: const Border(top: BorderSide(color: AppColors.line)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onSend?.call(),
                minLines: 1,
                // grows up to 4 lines, then it scrolls inside the field
                maxLines: 4,
                maxLength: maxChatLength,
                buildCounter: nearLimitCounter,
                decoration: const InputDecoration(
                  hintText: 'Type a message...',
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: onSend,
              style: FilledButton.styleFrom(
                // same height as the text field next to it
                minimumSize: const Size(0, 52),
                padding: const EdgeInsets.symmetric(horizontal: 18),
              ),
              child: const Text('Send'),
            ),
          ],
        ),
      ),
    );
  }
}

class ChangePreviewScreen extends StatefulWidget {
  final ChatPlan plan;
  // the chat that led to this plan, sent along when the user refines it
  final List<Map<String, String>> history;
  // only used by the tests, so they don't call the real API
  final http.Client? client;

  const ChangePreviewScreen({
    super.key,
    required this.plan,
    this.history = const [],
    this.client,
  });

  @override
  State<ChangePreviewScreen> createState() => _ChangePreviewScreenState();
}

class _ChangePreviewScreenState extends State<ChangePreviewScreen> {
  final _messageController = TextEditingController();
  PreviewTab _tab = PreviewTab.calendar;
  // replaced every time the user refines the plan
  late ChatPlan _plan = widget.plan;
  late final List<Map<String, String>> _history = [...widget.history];
  bool _loading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _refine() async {
    final message = _messageController.text.trim();
    if (message.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      final plan = await planChanges(message, myEvents,
          tasks: myTasks, history: _history, client: widget.client);
      if (!mounted) return;
      setState(() {
        _history.add({'role': 'user', 'content': message});
        _history.add(_assistantTurn(plan.reply, plan, null));
        _plan = plan;
        _messageController.clear();
      });
    } on LlmException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // goes back to the chat and tells it if the changes were accepted
  void _finish(bool accepted) {
    if (accepted) {
      applyChanges(_plan.changes, myEvents);
      saveData();
    }
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop((accepted, _plan));
    messenger.showSnackBar(SnackBar(
      content: Text(accepted
          ? 'The changes are in your calendar.'
          : 'Nothing was changed.'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Review changes')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                children: [
                  if (_plan.skipped > 0) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _LabelChip(
                        text: '${_plan.skipped} '
                            '${_plan.skipped == 1 ? 'change' : 'changes'}'
                            ' left out',
                        color: AppColors.red,
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  Text(
                    _summary(_plan.changes),
                    style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4),
                  ),
                  const SizedBox(height: 14),
                  const _Legend(),
                  const SizedBox(height: 18),
                  SegmentedButton<PreviewTab>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: PreviewTab.calendar,
                        label: Text('Calendar'),
                      ),
                      ButtonSegment(
                        value: PreviewTab.changes,
                        label: Text('Changes list'),
                      ),
                    ],
                    selected: {_tab},
                    onSelectionChanged: (selection) =>
                        setState(() => _tab = selection.first),
                  ),
                  const SizedBox(height: 16),
                  if (_tab == PreviewTab.calendar)
                    // a refined plan gets a new key, so its changes play again
                    _WeekPreview(key: ObjectKey(_plan), changes: _plan.changes)
                  else
                    _ChangesList(changes: _plan.changes),
                  const SizedBox(height: 20),
                  _FurtherChanges(
                    controller: _messageController,
                    loading: _loading,
                    // only one request at a time
                    onPreview: _loading ? null : _refine,
                  ),
                  // the answer to the last refine, the first one is in the chat
                  if (_plan != widget.plan) ...[
                    const SizedBox(height: 10),
                    Text(_plan.reply,
                        style: const TextStyle(color: AppColors.grey)),
                  ],
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 10),
                    Text(_errorMessage!,
                        style: const TextStyle(color: AppColors.red)),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: () => _finish(true),
                      child: const Text('Accept changes'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _finish(false),
                      child: const Text('Reject changes'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 14,
      runSpacing: 8,
      children: const [
        _LegendItem(label: 'Added', color: AppColors.green),
        _LegendItem(label: 'Adjusted', color: AppColors.yellow),
        _LegendItem(label: 'Deleted', color: AppColors.red),
      ],
    );
  }
}

class _LegendItem extends StatelessWidget {
  final String label;
  final Color color;

  const _LegendItem({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(label,
            style: const TextStyle(fontSize: 13, color: AppColors.grey)),
      ],
    );
  }
}

// One block in the preview, made from an event or a change
class _PreviewBlock {
  final String title;
  final DateTime start;
  final DateTime end;
  final _PreviewEventType type;
  // where a moved event was before, shown in its label
  final DateTime? movedFrom;

  DateTime? get movedFromEnd => movedFrom?.add(end.difference(start));

  const _PreviewBlock(
    this.title,
    this.start,
    this.end,
    this.type, {
    this.movedFrom,
  });
}

// The days the changes touch, with the events on them and the changes on top
List<_PreviewBlock> _previewBlocks(
  List<CalendarChange> changes,
  List<CalendarEvent> events,
) {
  final days = <DateTime>{};
  final moved = <CalendarEvent, CalendarChange>{};
  final deleted = <CalendarEvent>{};
  for (final change in changes) {
    if (change.start != null) days.add(dateOnly(change.start!));
    if (change.event != null) days.add(dateOnly(change.event!.start));
    if (change.type == ChangeType.move) moved[change.event!] = change;
    if (change.type == ChangeType.delete) deleted.add(change.event!);
  }

  final blocks = <_PreviewBlock>[];
  for (final event in events) {
    if (!days.contains(dateOnly(event.start))) continue;
    final move = moved[event];
    if (move != null) {
      // only at the new time, the old one is in the changes list
      blocks.add(_PreviewBlock(
          event.title, move.start!, move.end!, _PreviewEventType.adjusted,
          movedFrom: event.start));
    } else if (deleted.contains(event)) {
      blocks.add(_PreviewBlock(
          event.title, event.start, event.end, _PreviewEventType.deleted));
    } else {
      blocks.add(_PreviewBlock(
          event.title, event.start, event.end, _PreviewEventType.neutral));
    }
  }
  for (final change in changes) {
    if (change.type == ChangeType.add) {
      blocks.add(_PreviewBlock(
          change.title, change.start!, change.end!, _PreviewEventType.added));
    }
  }
  return blocks;
}

// Blocks that overlap on the same day are put next to each other. Gives each
// block its lane and how many lanes its group of overlapping blocks has.
Map<_PreviewBlock, (int, int)> _lanes(List<_PreviewBlock> blocks) {
  final result = <_PreviewBlock, (int, int)>{};
  final sorted = [...blocks]..sort((a, b) => a.start.compareTo(b.start));

  // blocks in the group that is being filled, and where each lane ends
  var group = <_PreviewBlock>[];
  var laneEnds = <DateTime>[];
  void closeGroup() {
    for (final block in group) {
      result[block] = (result[block]!.$1, laneEnds.length);
    }
    group = [];
    laneEnds = [];
  }

  for (final block in sorted) {
    final overlapsGroup = group.isNotEmpty &&
        isSameDay(group.first.start, block.start) &&
        laneEnds.any((end) => end.isAfter(block.start));
    final end = _shownEnd(block);
    if (!overlapsGroup) closeGroup();

    // the first lane that is free when this block starts
    var lane = laneEnds.indexWhere((end) => !end.isAfter(block.start));
    if (lane == -1) {
      lane = laneEnds.length;
      laneEnds.add(end);
    } else {
      laneEnds[lane] = end;
    }
    group.add(block);
    result[block] = (lane, 0);
  }
  closeGroup();
  return result;
}

const _hourHeight = 56.0;
// even a very short event gets room for one line of text
const _minBlockHeight = 24.0;

// where a block ends on screen. Short blocks are drawn taller than they are,
// so the lanes use this end, else the next block would be drawn over them
DateTime _shownEnd(_PreviewBlock block) {
  final minEnd = block.start
      .add(Duration(minutes: (_minBlockHeight / _hourHeight * 60).ceil()));
  return block.end.isAfter(minEnd) ? block.end : minEnd;
}

// The preview plays the changes when it opens: moved events slide from their
// old time to the new one, then the new events pop in one by one
class _WeekPreview extends StatefulWidget {
  final List<CalendarChange> changes;

  const _WeekPreview({super.key, required this.changes});

  @override
  State<_WeekPreview> createState() => _WeekPreviewState();
}

class _WeekPreviewState extends State<_WeekPreview>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final blocks = _previewBlocks(widget.changes, myEvents);
    // the old day of a moved event gets a column too, so it can slide from it
    final days = {
      for (final block in blocks) ...[
        dateOnly(block.start),
        if (block.movedFrom != null) dateOnly(block.movedFrom!),
      ],
    }.toList()
      ..sort();
    if (days.isEmpty) return const SizedBox.shrink();

    // only the hours that have something in them, but at least 3. The old
    // time of a moved event counts too, so it starts on the grid.
    var firstHour = 23;
    var lastHour = 0;
    void fit(DateTime start, DateTime end) {
      if (start.hour < firstHour) firstHour = start.hour;
      final endHour =
          end.minute == 0 && isSameDay(start, end) ? end.hour : end.hour + 1;
      if (endHour > lastHour) lastHour = endHour;
    }

    for (final block in blocks) {
      fit(block.start, block.end);
      if (block.movedFrom != null) fit(block.movedFrom!, block.movedFromEnd!);
    }
    if (lastHour - firstHour < 3) lastHour = firstHour + 3;
    final hours = lastHour - firstHour;
    final lanes = _lanes(blocks);
    final added =
        blocks.where((b) => b.type == _PreviewEventType.added).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'PREVIEW',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.8,
            color: AppColors.grey,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const SizedBox(width: 42),
            for (final day in days)
              Expanded(
                child: Center(
                  child: Text(
                    '${weekdayNames[day.weekday - 1].substring(0, 3)} '
                    '${day.day}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: hours * _hourHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 42,
                child: Stack(
                  children: [
                    for (var i = 0; i < hours; i++)
                      Positioned(
                        top: i * _hourHeight,
                        child: Text(
                          '${twoDigits(firstHour + i)}:00',
                          style: const TextStyle(
                            fontSize: 10,
                            color: AppColors.grey,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) => Stack(
                    children: [
                      for (var i = 0; i < hours; i++)
                        Positioned(
                          top: i * _hourHeight,
                          left: 0,
                          right: 0,
                          child: const Divider(height: 1),
                        ),
                      // the outlines of the old times go under everything,
                      // and the changed blocks last so they are on top
                      for (final (block, outline) in [
                        for (final b in blocks)
                          if (b.movedFrom != null) (b, true),
                        for (final b in blocks)
                          if (!_isChange(b)) (b, false),
                        for (final b in blocks)
                          if (_isChange(b)) (b, false),
                      ])
                        _PreviewEvent(
                          block: block,
                          outline: outline,
                          column: days.indexOf(dateOnly(block.start)),
                          oldColumn: block.movedFrom == null
                              ? null
                              : days.indexOf(dateOnly(block.movedFrom!)),
                          columnWidth: constraints.maxWidth / days.length,
                          lane: lanes[block]!.$1,
                          laneCount: lanes[block]!.$2,
                          firstHour: firstHour,
                          animation: _controller,
                          // the new events pop in one after the other
                          addIndex: added.indexOf(block),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

enum _PreviewEventType { neutral, added, adjusted, deleted }

bool _isChange(_PreviewBlock block) =>
    block.type == _PreviewEventType.added ||
    block.type == _PreviewEventType.adjusted;

class _PreviewEvent extends StatelessWidget {
  final _PreviewBlock block;
  final int column;
  // the column a moved event was in before
  final int? oldColumn;
  final double columnWidth;
  // overlapping blocks share the column
  final int lane;
  final int laneCount;
  final int firstHour;
  // goes from 0 to 1 once when the preview opens
  final Animation<double> animation;
  // -1 if the block is not a new event
  final int addIndex;
  // true to only draw where a moved event was before
  final bool outline;

  const _PreviewEvent({
    required this.block,
    required this.column,
    required this.oldColumn,
    required this.columnWidth,
    required this.lane,
    required this.laneCount,
    required this.firstHour,
    required this.animation,
    required this.addIndex,
    this.outline = false,
  });

  // the moves play first, after the page has slid in
  static const _move = Interval(.15, .55, curve: Curves.easeInOutCubic);

  // each new event pops in a bit after the one before, once the moves are done
  Curve get _pop {
    final start = (.55 + addIndex * .08).clamp(0.0, .8);
    return Interval(start, start + .2, curve: Curves.easeOutBack);
  }

  Color get _color {
    switch (block.type) {
      case _PreviewEventType.added:
        return AppColors.green;
      case _PreviewEventType.adjusted:
        return AppColors.yellow;
      case _PreviewEventType.deleted:
        return AppColors.red;
      case _PreviewEventType.neutral:
        return AppColors.grey;
    }
  }

  // e.g. " (was 13:00)", with the date if it was on another day
  String _movedFromText() {
    final from = block.movedFrom;
    if (from == null) return '';
    if (isSameDay(from, block.start)) return ' (was ${formatTime(from)})';
    return ' (was ${formatShortDate(from)} ${formatTime(from)})';
  }

  double _blockHeight() => max(
      block.end.difference(block.start).inMinutes / 60 * _hourHeight,
      _minBlockHeight);

  // hours after the first hour of the preview, e.g. 1.5 for half past
  double _hoursFromTop(DateTime time) =>
      time.hour - firstHour + time.minute / 60;

  @override
  Widget build(BuildContext context) {
    // very short events still get a small block, never a negative one
    final minutes = block.end.difference(block.start).inMinutes;
    final height = max(minutes / 60 * _hourHeight, _minBlockHeight);
    final laneWidth = columnWidth / laneCount;
    final rect = Rect.fromLTWH(
      column * columnWidth + lane * laneWidth,
      _hoursFromTop(block.start) * _hourHeight + 2,
      laneWidth,
      height - 4,
    );

    // a moved event starts at its old time, with the whole column
    final from = block.movedFrom;
    if (from != null) {
      final oldRect = Rect.fromLTWH(
        oldColumn! * columnWidth,
        _hoursFromTop(from) * _hourHeight + 2,
        columnWidth,
        height - 4,
      );
      // only a faint outline stays at the old time, under the other blocks
      if (outline) {
        return Positioned.fromRect(
          rect: oldRect,
          child: FadeTransition(
            opacity: CurvedAnimation(parent: animation, curve: _move),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                border: Border.all(color: _color.withValues(alpha: .45)),
                borderRadius: BorderRadius.circular(smallRadius),
              ),
            ),
          ),
        );
      }

      return AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          final t = _move.transform(animation.value);
          // 0 at the start and end of the move, 1 halfway, so the block is
          // picked up, carried over the other blocks and put down again
          final lift = sin(t * pi);
          return Positioned.fromRect(
            rect: Rect.lerp(oldRect, rect, t)!,
            child: Transform.scale(
              scale: 1 + .08 * lift,
              child: _box(lift: lift),
            ),
          );
        },
      );
    }

    if (addIndex >= 0) {
      return Positioned.fromRect(
        rect: rect,
        child: AnimatedBuilder(
          animation: animation,
          builder: (context, child) {
            final t = _pop.transform(animation.value);
            return Opacity(
              opacity: t.clamp(0.0, 1.0),
              child: Transform.scale(scale: .4 + .6 * t, child: child),
            );
          },
          child: _box(),
        ),
      );
    }

    return Positioned.fromRect(rect: rect, child: _box());
  }

  // lift goes from 0 to 1 and gives the block a shadow while it is carried
  Widget _box({double lift = 0}) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 2),
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
      // text that does not fit is cut at the edge, not drawn over the next one
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        // solid colors, so nothing shows through from behind
        color: block.type == _PreviewEventType.neutral
            ? AppColors.field
            : Color.alphaBlend(_color.withValues(alpha: .12), Colors.white),
        border: Border.all(
          color:
              block.type == _PreviewEventType.neutral ? AppColors.line : _color,
          width: 1.5,
        ),
        borderRadius: BorderRadius.circular(smallRadius),
        boxShadow: [
          if (lift > 0)
            BoxShadow(
              color: Colors.black.withValues(alpha: .25 * lift),
              blurRadius: 10 * lift,
              offset: Offset(0, 4 * lift),
            ),
        ],
      ),
      child: Text(
        '${formatTime(block.start)} ${block.title}${_movedFromText()}',
        style: TextStyle(
          color: _color,
          fontSize: 9,
          fontWeight: FontWeight.w600,
        ),
        // as many lines as fit in the block, a short one only gets one
        maxLines: max(1, ((_blockHeight() - 8) / 12).floor()),
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

// e.g. "1 added · 1 adjusted · 0 deleted"
String _summary(List<CalendarChange> changes) {
  int count(ChangeType type) => changes.where((c) => c.type == type).length;
  return '${count(ChangeType.add)} added · '
      '${count(ChangeType.move)} adjusted · '
      '${count(ChangeType.delete)} deleted';
}

// e.g. "Wed 11 Nov 13:00–14:00"
String _timeRange(DateTime start, DateTime end) =>
    '${formatShortDate(start)} ${formatTime(start)}–${formatTime(end)}';

class _ChangesList extends StatelessWidget {
  final List<CalendarChange> changes;

  const _ChangesList({required this.changes});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final change in changes)
          switch (change.type) {
            ChangeType.add => _ChangeCard(
                label: 'ADDED',
                title: change.title,
                details: _timeRange(change.start!, change.end!),
                color: AppColors.green,
              ),
            ChangeType.move => _ChangeCard(
                label: 'ADJUSTED',
                title: change.title,
                details: '${_timeRange(change.event!.start, change.event!.end)}'
                    ' → ${_timeRange(change.start!, change.end!)}',
                color: AppColors.yellow,
              ),
            ChangeType.delete => _ChangeCard(
                label: 'DELETED',
                title: change.title,
                details: _timeRange(change.event!.start, change.event!.end),
                color: AppColors.red,
              ),
          },
      ],
    );
  }
}

class _ChangeCard extends StatelessWidget {
  final String label;
  final String title;
  final String details;
  final Color color;

  const _ChangeCard({
    required this.label,
    required this.title,
    required this.details,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    // the card gets its thin grey border and corners from the theme
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(details, style: const TextStyle(color: AppColors.grey)),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.field,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
            ),
          ),
        ),
      ),
    );
  }
}

class _FurtherChanges extends StatelessWidget {
  final TextEditingController controller;
  final bool loading;
  final VoidCallback? onPreview;

  const _FurtherChanges({
    required this.controller,
    required this.loading,
    required this.onPreview,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Want to refine this preview?',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                minLines: 1,
                maxLines: 4,
                maxLength: maxChatLength,
                buildCounter: nearLimitCounter,
                decoration: const InputDecoration(
                  hintText: 'Describe a further change...',
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: onPreview,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              child: Text(loading ? 'Thinking...' : 'Preview changes'),
            ),
          ],
        ),
      ],
    );
  }
}

class _LabelChip extends StatelessWidget {
  final String text;
  final Color color;

  const _LabelChip({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color == AppColors.red ? AppColors.redLight : AppColors.field,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: .8,
        ),
      ),
    );
  }
}
