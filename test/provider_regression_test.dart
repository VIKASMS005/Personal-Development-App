import 'package:flutter_test/flutter_test.dart';
import 'package:grow_personal_dev/models/calendar_event.dart';
import 'package:grow_personal_dev/models/finance_transaction.dart';
import 'package:grow_personal_dev/models/reminder.dart';
import 'package:grow_personal_dev/models/todo.dart';
import 'package:grow_personal_dev/providers/calendar_provider.dart';
import 'package:grow_personal_dev/providers/finance_provider.dart';
import 'package:grow_personal_dev/providers/reminder_provider.dart';
import 'package:grow_personal_dev/services/database_service.dart';

class _Store extends Fake implements DatabaseService {
  final tasks = <Todo>[];
  final saved = <Reminder>[];
  @override
  Future<void> upsertTransaction(FinanceTransaction tx) async {}
  @override
  Future<void> upsertCalendarEvent(CalendarEvent event) async {}
  @override
  Future<List<Todo>> getTodos(String uid) async => tasks;
  @override
  Future<void> upsertTodo(Todo todo) async => tasks[0] = todo;
  @override
  Future<void> updateReminder(Reminder r) async => saved.add(r);
}

void main() {
  test('reschedule saves the moved row and sends one alert, never a stale one',
      () async {
    final db = _Store();
    final alerts = <Reminder>[];
    final provider =
        ReminderProvider(database: db, syncAlert: (r) async => alerts.add(r));
    final future = DateTime.now().add(const Duration(days: 1));
    final first = Reminder(id: 'a', title: 'First', dateTime: future);
    final second = Reminder(
        id: 'b',
        title: 'Second',
        dateTime: future.add(const Duration(hours: 1)));
    provider.reminders.addAll([first, second]);
    final moved = future.add(const Duration(hours: 2));
    expect(await provider.rescheduleReminder(first, moved), isTrue);
    expect(provider.reminders.last.id, 'a');
    expect(db.saved.single.id, 'a');
    expect(alerts.single.dateTime, moved);
    expect(await provider.rescheduleReminder(first, future), isFalse);
    provider.reminders.clear();
    expect(await provider.rescheduleReminder(second, moved), isFalse);
    expect(alerts, hasLength(1));
    expect(db.saved, hasLength(1));
  });
  test(
      'rescheduling a linked reminder updates the task and preserves its description',
      () async {
    final db = _Store();
    final future = DateTime.now().add(const Duration(days: 1));
    final r = Reminder(id: 'task_1', title: 'Call', dateTime: future);
    db.tasks.add(Todo(
        id: '1',
        title: 'Call',
        description: 'Client',
        reminderDateTime: future));
    final provider = ReminderProvider(database: db, syncAlert: (_) async {});
    provider.reminders.add(r);
    final moved = future.add(const Duration(hours: 1));
    expect(await provider.rescheduleReminder(r, moved), isTrue);
    expect(db.tasks.single.reminderDateTime, moved);
    expect(db.tasks.single.description, 'Client');
  });
  final morning = DateTime(2026, 1, 8, 9);
  final evening = DateTime(2026, 1, 8, 18);
  test('calendar sorts events added out of order', () async {
    final calendar = CalendarProvider(database: _Store());
    for (final time in [evening, morning]) {
      await calendar.addEvent(CalendarEvent(title: 'Event', dateTime: time));
    }
    expect(calendar.getEventsForDay(morning).first.dateTime, morning);
  });
  test('backdated transactions stay below newer entries', () async {
    final finance = FinanceProvider(database: _Store());
    for (final time in [evening, morning]) {
      await finance.addTransaction(
          FinanceTransaction(title: 'Coffee', amount: -2, date: time));
    }
    expect(finance.transactions.first.date, evening);
  });
  test('changing transaction date moves the correct row', () async {
    final finance = FinanceProvider(database: _Store());
    for (final time in [morning, evening]) {
      await finance.addTransaction(
          FinanceTransaction(title: 'Coffee', amount: -2, date: time));
    }
    final changed =
        finance.transactions.last.copyWith(date: DateTime(2026, 1, 9));
    await finance.updateTransaction(changed);
    expect(finance.transactions.first.id, changed.id);
  });
  test('missed tasks and their reminders agree after a completion attempt',
      () async {
    final db = _Store();
    final past = DateTime.now().subtract(const Duration(days: 2));
    db.tasks.add(
        Todo(id: '1', title: 'Call', dueDate: past, reminderDateTime: past));
    final provider = ReminderProvider(
        database: db, syncAlert: (_) async => fail("Should not touch alerts"));
    final r = Reminder(id: 'task_1', title: 'Call', dateTime: past);
    provider.reminders.add(r);
    await provider.toggleCompleted(r);
    expect(provider.reminders.single.isCompleted, isFalse);
    expect(db.saved.any((r) => r.isCompleted), isFalse);
    expect(db.tasks.single.completed, isFalse);
  });
}
