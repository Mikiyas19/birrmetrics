import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:birrmetrics/features/reminders/presentation/widgets/debt_reminder_picker.dart';

void main() {
  testWidgets('opens the date picker instead of choosing a quick reminder',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DebtReminderPicker(
            reminderAt: null,
            onChanged: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('Choose when you want to follow up'), findsOneWidget);
    expect(find.text('In 1 minute'), findsNothing);

    await tester.tap(find.text('Add a debt reminder'));
    await tester.pumpAndSettle();

    expect(find.byType(DatePickerDialog), findsOneWidget);
  });
}
