import 'package:grow_personal_dev/models/reminder.dart';
import 'package:grow_personal_dev/models/alarm_model.dart';
import 'package:grow_personal_dev/models/habit.dart';
import 'package:grow_personal_dev/services/chat_items.dart';
import 'package:grow_personal_dev/providers/app_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grow_personal_dev/models/chat_message.dart';
import 'package:grow_personal_dev/models/timetable_slot.dart';
import 'package:grow_personal_dev/models/todo.dart';
import 'package:grow_personal_dev/services/chat_intent.dart';
import 'package:grow_personal_dev/services/database_service.dart';

class _Store extends Fake implements DatabaseService {
  final saved = <ChatMessage>[];
  final applied = <String>[];
  @override
  Future<void> insertChatMessage(ChatMessage msg) async => saved.add(msg);
  @override
  Future<void> markChatActionApplied(String id) async => applied.add(id);
}

class _Tasks extends TodoProvider {
  @override
  Future<void> updateTodo(Todo item) async {
    todos[todos.indexWhere((r) => r.id == item.id)] = item;
  }

  bool fail = false;
  @override
  Future<void> addTodo(Todo todo) async {
    if (fail) throw StateError('save failed');
    todos.add(todo);
  }

  @override
  Future<void> deleteTodo(String id) async {
    todos.removeWhere((t) => t.id == id);
  }
}

class _Table extends TimetableProvider {
  @override
  Future<void> updateSlot(TimetableSlot item) async {
    slots[slots.indexWhere((r) => r.id == item.id)] = item;
  }

  @override
  Future<void> addSlot(TimetableSlot item) async => slots.add(item);

  @override
  Future<void> deleteSlot(String id) async {
    slots.removeWhere((s) => s.id == id);
  }
}

class _Habits extends HabitProvider {
  @override
  Future<void> updateHabit(Habit item) async {
    habits[habits.indexWhere((r) => r.id == item.id)] = item;
  }

  @override
  Future<void> addHabit(Habit item) async => habits.add(item);
  @override
  final List<Habit> habits = [];
  @override
  Future<void> deleteHabit(String id) async =>
      habits.removeWhere((r) => r.id == id);
}

class _Alarms extends AlarmProvider {
  @override
  Future<void> updateAlarm(AlarmModel item) async {
    alarms[alarms.indexWhere((r) => r.id == item.id)] = item;
  }

  @override
  Future<void> addAlarm(AlarmModel item) async => alarms.add(item);
  @override
  final List<AlarmModel> alarms = [];
  @override
  Future<void> deleteAlarm(String id) async =>
      alarms.removeWhere((r) => r.id == id);
}

class _Reminders extends ReminderProvider {
  @override
  Future<bool> updateReminder(Reminder item) async {
    reminders[reminders.indexWhere((r) => r.id == item.id)] = item;
    return true;
  }

  @override
  Future<void> addReminder(Reminder item) async => reminders.add(item);
  @override
  final List<Reminder> reminders = [];
  @override
  Future<void> deleteReminder(String id) async =>
      reminders.removeWhere((r) => r.id == id);
}

Future<bool> remove(ChatbotProvider chat, ChatMessage msg, Set<String> ids,
    TodoProvider tasks, TimetableProvider table) {
  final store = ChatItems(tasks, table, _Habits(), _Reminders(), _Alarms());
  final items = store.entries(msg.actionType!.split('_').last, msg.uid);
  return chat.applySelection(
      msg, store, {for (final id in ids) id: items[id] ?? items.values.first});
}

void main() {
  for (final kind in kinds) {
    test('create, rename, list and remove a $kind', () async {
      final store =
          ChatItems(_Tasks(), _Table(), _Habits(), _Reminders(), _Alarms());
      final chat = ChatbotProvider(database: _Store());
      Future<ChatMessage> ask(String input) async {
        await chat.sendMessage(uid: 'me', userText: input);
        return chat.messages.last;
      }

      final create = await ask('create a $kind called Read');
      expect(create.actionType, 'create_$kind');
      final draft = store.entries(kind, 'me', create: true);
      final fields = {
        ...draft.values.single.fields,
        ...suggestions(create.actionData!, kind, false, DateTime.now())
      };
      if (kind == 'alarm' || kind == 'reminder') fields['Time'] = '08:00';
      if (kind == 'reminder') fields['Date'] = '2099-12-31';
      if (kind == 'timetable') {
        fields['Start'] = '08:00';
        fields['End'] = '09:00';
      }
      expect(await chat.applySelection(create, store, draft, fields: fields),
          isTrue);
      final items = store.entries(kind, 'me');
      expect(items.values.single.fields['Title'], 'Read');
      expect(store.entries(kind, 'other'), isEmpty);
      if (kind == 'goal') expect(store.todos.tasks, isEmpty);
      final edit = await ask('rename my $kind to Study');
      expect(edit.actionType, 'edit_$kind');
      expect(
          await chat.applySelection(edit, store, items, fields: {
            ...items.values.single.fields,
            ...suggestions(edit.actionData!, kind, true, DateTime.now())
          }),
          isTrue);
      final updated = store.entries(kind, 'me');
      expect(updated.keys.single, items.keys.single);
      expect(updated.values.single.fields['Title'], 'Study');
      expect((await ask('list my $kind')).actionType, 'list_$kind');
      final del = await ask('delete my $kind');
      expect(await chat.applySelection(del, store, items), isFalse);
      expect(await chat.applySelection(del, store, updated), isTrue);
      expect(store.entries(kind, 'me'), isEmpty);
    });
  }
  test('time parsing, recurrence and validation', () {
    final now = DateTime(2026, 12, 31, 17);
    expect(
        suggestions(
            'remind me to call tomorrow at 8 pm', 'reminder', false, now),
        {'Title': 'call', 'Time': '20:00', 'Date': '2027-01-01'});
    expect(suggestions('set alarm for 12 am weekdays', 'alarm', false, now),
        {'Time': '00:00', 'Repeat': 'Weekdays'});
    expect(validateFields({'Title': 'A', 'Time': '25:00'}, 'alarm', now),
        isNotNull);
    expect(
        validateFields({'Title': 'A', 'Time': '12:00', 'Date': '2026-12-31'},
            'reminder', now),
        isNotNull);
  });

  test('relative time crosses midnight and existing alarms are edited', () {
    expect(commandFor('set my alarm to 6 am'), 'edit_alarm');
    expect(commandFor('disable alarm'), 'edit_alarm');
    expect(commandFor('remove my remainder'), 'remove_reminder');
    expect(
        suggestions('remind me to call in 15 minutes', 'reminder', false,
            DateTime(2026, 12, 31, 23, 50)),
        {'Title': 'call', 'Time': '00:05', 'Date': '2027-01-01'});
  });
  test('distinguishes requests without turning edits into creates', () {
    expect(commandFor('Please remove a table'), 'remove_timetable');
    expect(commandFor('DELETE my time table'), 'remove_timetable');
    expect(commandFor('remove a to-do'), 'remove_task');
    expect(commandFor('delete a task and a table'), 'clarify');
    expect(commandFor("Don't delete this task"), 'read');
    expect(commandFor('rename my task'), 'edit_task');
    expect(commandFor('remove my task table'), 'remove_timetable');
    expect(commandFor('create a task to remove weeds'), 'create_task');
    expect(commandFor('create a task'), 'create_task');
    expect(commandFor('build a study schedule'), isNull);
  });

  test('remove only confirmed IDs once, without calling Gemini', () async {
    final db = _Store();
    final chat = ChatbotProvider(database: db);
    final tasks = _Tasks();
    final table = _Table();
    tasks.todos.addAll([
      for (final id in ['a', 'b']) Todo(id: id, uid: 'me', title: 'Read'),
    ]);
    await chat.sendMessage(uid: 'me', userText: 'delete task Read');
    final msg = db.saved.last;
    expect(msg.actionType, 'remove_task');
    expect(tasks.tasks, hasLength(2));
    expect(
      await remove(chat, msg, {'a', 'missing'}, tasks, table),
      isFalse,
    );
    expect(await remove(chat, msg, {'b'}, tasks, table), isTrue);
    expect(await remove(chat, msg, {'a'}, tasks, table), isFalse);
    expect(tasks.tasks.single.id, 'a');
    expect(db.applied, [msg.id]);
  });

  test('clear a timetable without touching another user', () async {
    final chat = ChatbotProvider(database: _Store());
    final tasks = _Tasks();
    final table = _Table();
    for (final id in ['a', 'b', 'c']) {
      table.slots.add(
        TimetableSlot(
          id: id,
          uid: id == 'c' ? 'other' : 'me',
          title: 'Study',
          startTime: '08:00',
          endTime: '09:00',
        ),
      );
    }
    await chat.sendMessage(uid: 'me', userText: 'clear my timetable');
    final msg = chat.messages.last;
    expect(msg.actionType, 'remove_timetable');
    expect(await remove(chat, msg, {'c'}, tasks, table), isFalse);
    expect(await remove(chat, msg, {'a', 'b'}, tasks, table), isTrue);
    expect(table.slots.single.id, 'c');
  });
  test('failed saves can be retried and double taps only save once', () async {
    final db = _Store();
    final chat = ChatbotProvider(database: db);
    final tasks = _Tasks()..fail = true;
    final msg = ChatMessage(
      uid: 'me',
      sender: 'bot',
      text: 'Add task',
      actionType: 'task_generated',
      actionData: '{"title":"Read"}',
    );
    chat.messages.add(msg);
    expect(await chat.applyTaskAction(msg, tasks), isFalse);
    expect(db.applied, isEmpty);
    tasks.fail = false;
    final results = await Future.wait([
      chat.applyTaskAction(msg, tasks),
      chat.applyTaskAction(msg, tasks),
    ]);
    expect(results, [true, false]);
    expect(tasks.tasks.single.title, 'Read');
    expect(db.applied, [msg.id]);
  });
}
