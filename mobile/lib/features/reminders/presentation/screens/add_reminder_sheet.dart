import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:birrmetrics/core/theme/app_spacing.dart';
import 'package:birrmetrics/features/reminders/domain/entities/reminder.dart';
import 'package:birrmetrics/features/reminders/presentation/providers/reminder_providers.dart';

class AddReminderSheet extends ConsumerStatefulWidget {
  final Reminder? existing;

  const AddReminderSheet({super.key, this.existing});

  @override
  ConsumerState<AddReminderSheet> createState() => _AddReminderSheetState();
}

class _AddReminderSheetState extends ConsumerState<AddReminderSheet> {
  final _titleController = TextEditingController();
  final _bodyController = TextEditingController();
  DateTime _selectedDate = DateTime.now().add(const Duration(days: 1));
  String _recurrence = 'none';
  bool _isSaving = false;
  String? _submissionError;

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      final r = widget.existing!;
      _titleController.text = r.title;
      _bodyController.text = r.body ?? '';
      _selectedDate = r.nextTriggerAt;
      _recurrence = r.recurrence;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final earliestAllowed = now.add(const Duration(minutes: 1));
    final initialDateTime = _selectedDate.isBefore(earliestAllowed)
        ? earliestAllowed
        : _selectedDate;
    final date = await showDatePicker(
      context: context,
      initialDate: initialDateTime,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initialDateTime),
    );
    if (time == null || !mounted) return;

    final selectedDateTime = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (selectedDateTime
        .isBefore(DateTime.now().add(const Duration(minutes: 1)))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Choose a time at least one minute from now'),
        ),
      );
      return;
    }

    setState(() => _selectedDate = selectedDateTime);
  }

  Future<void> _submit() async {
    if (_titleController.text.trim().isEmpty) {
      setState(() => _submissionError = 'Enter a reminder title.');
      return;
    }
    if (_selectedDate
        .isBefore(DateTime.now().add(const Duration(minutes: 1)))) {
      setState(() => _submissionError = 'Choose a future date and time.');
      return;
    }

    final reminder = Reminder(
      id: widget.existing?.id,
      title: _titleController.text.trim(),
      body: _bodyController.text.trim().isEmpty
          ? null
          : _bodyController.text.trim(),
      nextTriggerAt: _selectedDate,
      recurrence: _recurrence,
    );

    setState(() {
      _isSaving = true;
      _submissionError = null;
    });

    try {
      if (widget.existing == null) {
        await ref.read(remindersProvider.notifier).addReminder(reminder);
      } else {
        await ref.read(remindersProvider.notifier).updateReminder(reminder);
      }

      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        setState(() => _submissionError = error.toString());
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existing != null;

    return SingleChildScrollView(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.xl,
        left: AppSpacing.lg,
        right: AppSpacing.lg,
        top: AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(isEditing ? 'Edit Reminder' : 'New Reminder',
              style: Theme.of(context).textTheme.headlineMedium,
              textAlign: TextAlign.center),
          const SizedBox(height: AppSpacing.lg),
          TextField(
            controller: _titleController,
            decoration: const InputDecoration(
              labelText: 'Title (e.g., Pay Rent)',
              prefixIcon: Icon(Icons.title),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _bodyController,
            decoration: const InputDecoration(
              labelText: 'Notes (Optional)',
              prefixIcon: Icon(Icons.notes),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          InkWell(
            onTap: _pickDate,
            child: InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Date & Time',
                prefixIcon: Icon(Icons.alarm),
              ),
              child: Text(DateFormat.yMMMd().add_jm().format(_selectedDate)),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          DropdownButtonFormField<String>(
            initialValue: _recurrence,
            decoration: const InputDecoration(
              labelText: 'Repeat',
              prefixIcon: Icon(Icons.repeat),
            ),
            items: const [
              DropdownMenuItem(value: 'none', child: Text('Once')),
              DropdownMenuItem(value: 'daily', child: Text('Daily')),
              DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
              DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
            ],
            onChanged: (val) => setState(() => _recurrence = val ?? 'none'),
          ),
          const SizedBox(height: AppSpacing.xl),
          if (_submissionError != null) ...[
            Text(
              _submissionError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          FilledButton(
            onPressed: _isSaving ? null : _submit,
            child: _isSaving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(isEditing ? 'Save Changes' : 'Save Reminder'),
          ),
        ],
      ),
    );
  }
}
