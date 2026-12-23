import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/date_utils.dart';
import '../../domain/assignment.dart';
import '../../domain/assignment_reminder.dart';
import '../assignment_controller.dart';

const reminderOffsetOptions = <Duration>[
  Duration.zero,
  Duration(hours: 1),
  Duration(days: 1),
  Duration(days: 2),
];

class AssignmentEditorSheet extends ConsumerStatefulWidget {
  const AssignmentEditorSheet({
    super.key,
    this.assignment,
    this.initialDueDate,
  });

  final Assignment? assignment;
  final DateTime? initialDueDate;

  @override
  ConsumerState<AssignmentEditorSheet> createState() =>
      _AssignmentEditorSheetState();
}

class _AssignmentEditorSheetState extends ConsumerState<AssignmentEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _subjectController;
  late final TextEditingController _notesController;
  late DateTime _dueDate;
  late Duration _reminderOffset;
  late AssignmentStatus _status;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.assignment;
    final now = ref.read(assignmentClockProvider)();
    _titleController = TextEditingController(text: existing?.title ?? '');
    _subjectController = TextEditingController(text: existing?.subject ?? '');
    _notesController = TextEditingController(text: existing?.notes ?? '');
    _dueDate = existing?.dueDate ??
        widget.initialDueDate ??
        DateTime(now.year, now.month, now.day + 1, 23, 59);
    _reminderOffset = existing?.reminderOffset ?? const Duration(days: 1);
    _status = existing?.status ?? AssignmentStatus.pending;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _subjectController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _dueDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
    );
    if (date == null) return;
    setState(() {
      _dueDate = DateTime(
        date.year,
        date.month,
        date.day,
        _dueDate.hour,
        _dueDate.minute,
      );
    });
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_dueDate),
    );
    if (time == null) return;
    setState(() {
      _dueDate = DateTime(
        _dueDate.year,
        _dueDate.month,
        _dueDate.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final controller = ref.read(assignmentControllerProvider.notifier);
    final title = _titleController.text.trim();
    final subject = _subjectController.text.trim();
    final notes = _notesController.text.trim();
    final existing = widget.assignment;
    try {
      if (existing == null) {
        await controller.createAssignment(
          title: title,
          subject: subject,
          notes: notes.isEmpty ? null : notes,
          dueDate: _dueDate,
          status: _status,
          reminderOffset: _reminderOffset,
        );
      } else {
        await controller.updateAssignment(
          existing.copyWith(
            title: title,
            subject: subject,
            notes: notes.isEmpty ? null : notes,
            dueDate: _dueDate,
            status: _status,
            reminderOffset: _reminderOffset,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
        Navigator.of(context).pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final existingSubjects = <String>{
      for (final a in ref.watch(assignmentControllerProvider).valueOrNull ?? [])
        if (a.subject.trim().isNotEmpty) a.subject.trim(),
    }.toList();

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.assignment == null
                    ? 'New assignment'
                    : 'Edit assignment',
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('assignment-title-field'),
                controller: _titleController,
                decoration: const InputDecoration(labelText: 'Title'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Title required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('assignment-subject-field'),
                controller: _subjectController,
                decoration: const InputDecoration(labelText: 'Subject'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Subject required' : null,
              ),
              if (existingSubjects.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final subject in existingSubjects)
                      ActionChip(
                        label: Text(subject),
                        onPressed: () => setState(() {
                          _subjectController.text = subject;
                        }),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Text('Due', style: theme.textTheme.labelLarge),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('assignment-due-date'),
                      onPressed: _pickDate,
                      child: Text(formatDate(_dueDate)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('assignment-due-time'),
                      onPressed: _pickTime,
                      child: Text(formatTime(_dueDate)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<Duration>(
                key: const Key('assignment-reminder-dropdown'),
                initialValue: reminderOffsetOptions.contains(_reminderOffset)
                    ? _reminderOffset
                    : const Duration(days: 1),
                decoration: const InputDecoration(labelText: 'Remind me'),
                items: [
                  for (final offset in reminderOffsetOptions)
                    DropdownMenuItem(
                      value: offset,
                      child: Text(reminderOffsetLabel(offset)),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _reminderOffset = v);
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<AssignmentStatus>(
                key: const Key('assignment-status-dropdown'),
                initialValue: _status,
                decoration: const InputDecoration(labelText: 'Status'),
                items: const [
                  DropdownMenuItem(
                    value: AssignmentStatus.pending,
                    child: Text('Pending'),
                  ),
                  DropdownMenuItem(
                    value: AssignmentStatus.inProgress,
                    child: Text('In progress'),
                  ),
                  DropdownMenuItem(
                    value: AssignmentStatus.done,
                    child: Text('Done'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _status = v);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('assignment-notes-field'),
                controller: _notesController,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                ),
                maxLines: 3,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    key: const Key('assignment-save-button'),
                    onPressed: _saving ? null : _save,
                    child: const Text('Save'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
