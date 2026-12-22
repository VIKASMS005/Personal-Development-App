import 'package:flutter_test/flutter_test.dart';
import 'package:grow_personal_dev/models/chat_message.dart';
import 'package:grow_personal_dev/models/timetable_slot.dart';
import 'package:grow_personal_dev/models/todo.dart';
import 'package:grow_personal_dev/providers/chatbot_provider.dart';
import 'package:grow_personal_dev/providers/timetable_provider.dart';
import 'package:grow_personal_dev/providers/todo_provider.dart';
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
  Future<void> deleteSlot(String id) async {
    slots.removeWhere((s) => s.id == id);
  }
}

void main() {
  test('distinguishes requests without turning edits into creates', () {
    expect(chatIntent('Please remove a table'), ChatIntent.removeTimetable);
    expect(chatIntent('DELETE my time table'), ChatIntent.removeTimetable);
    expect(chatIntent('remove a to-do'), ChatIntent.removeTask);
    expect(chatIntent('delete a task and a table'), ChatIntent.clarify);
    expect(chatIntent("Don't delete this task"), ChatIntent.readOnly);
    expect(chatIntent('rename my task'), ChatIntent.readOnly);
    expect(chatIntent('remove my task table'), ChatIntent.removeTimetable);
    expect(chatIntent('create a task to remove weeds'), ChatIntent.normal);
    expect(chatIntent('create a task'), ChatIntent.normal);
    expect(chatIntent('build a study schedule'), ChatIntent.normal);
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
      await chat.removeSelected(msg, {'a', 'missing'}, tasks, table),
      isFalse,
    );
    expect(await chat.removeSelected(msg, {'b'}, tasks, table), isTrue);
    expect(await chat.removeSelected(msg, {'a'}, tasks, table), isFalse);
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
    expect(await chat.removeSelected(msg, {'c'}, tasks, table), isFalse);
    expect(await chat.removeSelected(msg, {'a', 'b'}, tasks, table), isTrue);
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
