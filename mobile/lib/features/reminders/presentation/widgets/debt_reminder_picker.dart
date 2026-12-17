import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class DebtReminderPicker extends StatelessWidget {
  final DateTime? reminderAt;
  final ValueChanged<DateTime?> onChanged;

  const DebtReminderPicker({
    super.key,
    required this.reminderAt,
    required this.onChanged,
  });

  static DateTime earliestAllowedTime({DateTime? now}) {
    return (now ?? DateTime.now()).add(const Duration(minutes: 1));
  }

  Future<void> _pickDateTime(BuildContext context) async {
    final now = DateTime.now();
    final current = reminderAt ?? earliestAllowedTime(now: now);
    final date = await showDatePicker(
      context: context,
      initialDate: current.isBefore(now) ? now : current,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(2100),
    );
    if (date == null || !context.mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (time == null || !context.mounted) return;

    final selected = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (selected.isBefore(earliestAllowedTime())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Choose a time at least one minute from now'),
        ),
      );
      return;
    }

    onChanged(selected);
  }

  @override
  Widget build(BuildContext context) {
    final selected = reminderAt;
    final theme = Theme.of(context);
    final accent = theme.colorScheme.secondary;
    final background = accent.withValues(alpha: 0.08);

    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeInOut,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: selected == null ? () => _pickDateTime(context) : null,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: accent.withValues(alpha: 0.2)),
            ),
            child: selected == null
                ? Row(
                    children: [
                      _ReminderIcon(accent: accent),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Add a debt reminder',
                              style: theme.textTheme.titleSmall,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Choose when you want to follow up',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.add_circle_outline, color: accent),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _ReminderIcon(accent: accent),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Debt reminder',
                                  style: theme.textTheme.titleSmall,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  DateFormat.yMMMd().add_jm().format(selected),
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Remove reminder',
                            onPressed: () => onChanged(null),
                            icon: const Icon(Icons.close),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: ActionChip(
                          avatar: Icon(
                            Icons.calendar_month_outlined,
                            size: 18,
                            color: accent,
                          ),
                          label: const Text('Choose date & time'),
                          onPressed: () => _pickDateTime(context),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Choose any date and time at least one minute from now.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _ReminderIcon extends StatelessWidget {
  final Color accent;

  const _ReminderIcon({required this.accent});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(Icons.notifications_active_outlined, color: accent),
    );
  }
}
