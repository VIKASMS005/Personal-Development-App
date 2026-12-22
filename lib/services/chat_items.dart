import 'package:uuid/uuid.dart';
import '../models/alarm_model.dart';
import '../models/habit.dart';
import '../models/reminder.dart';
import '../models/timetable_slot.dart';
import '../models/todo.dart';
import '../providers/alarm_provider.dart';
import '../providers/habit_provider.dart';
import '../providers/reminder_provider.dart';
import '../providers/timetable_provider.dart';
import '../providers/todo_provider.dart';
import 'chat_intent.dart';

typedef Fields = Map<String, String>;

class ChatItem {
  final Object? source;
  final Fields fields;
  final Future<void> Function(Fields) save;
  ChatItem(this.source, this.fields, this.save);
  String get label => fields.values.where((s) => s.isNotEmpty).join(' · ');
}

final choices = <String, List<String>>{
  'Day': ['Daily', ...weekdays],
  'Frequency': ['daily', 'weekly'],
  'Enabled': ['Yes', 'No'],
  'Repeat': ['Once', 'Daily', 'Weekdays', 'Weekends', ...weekdays],
  'Priority': ['1', '2', '3', '4'],
};
String? validateFields(Fields f, String kind, DateTime now) {
  if ((f['Title'] ?? '').trim().isEmpty) return 'Enter a title.';
  for (final key in ['Time', 'Start', 'End']) {
    final t = f[key];
    if (t == null ||
        (t.isEmpty && key == 'Time' && (kind == 'task' || kind == 'goal'))) {
      continue;
    }
    if (!RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(t)) {
      return 'Use 24-hour HH:mm for $key.';
    }
  }
  if (f.containsKey('Date')) {
    final d = f['Date']!;
    if (d.isEmpty && kind != 'reminder' && f['Time'] == '') return null;
    final parsed = DateTime.tryParse(d);
    if (parsed == null || dateOf(parsed) != d) {
      return 'Enter a valid YYYY-MM-DD date.';
    }
    if (kind == 'reminder' && !deadline(f)!.isAfter(now)) {
      return 'Choose a future reminder time.';
    }
  }
  if (kind == 'timetable' && f['Start'] == f['End']) {
    return 'Choose different start and end times.';
  }
  return null;
}

DateTime? deadline(Fields f) => f['Date'] == ''
    ? null
    : DateTime.parse("${f['Date']} ${f['Time'] == '' ? '23:59' : f['Time']}");
String normalized(String s) => timesIn(s).firstOrNull ?? s;

class ChatItems {
  final TodoProvider todos;
  final TimetableProvider table;
  final HabitProvider habits;
  final ReminderProvider reminders;
  final AlarmProvider alarms;
  ChatItems(this.todos, this.table, this.habits, this.reminders, this.alarms);

  Map<String, ChatItem> entries(String kind, String uid,
      {bool create = false}) {
    final items = <String, ChatItem>{};
    void add(String id, String owner, ChatItem item) {
      if (owner == uid) items[id] = item;
    }

    switch (kind) {
      case 'task':
      case 'goal':
        final rows = create
            ? [Todo(uid: uid, type: kind, title: '', createdAt: DateTime.now())]
            : kind == 'task'
                ? todos.tasks
                : todos.goals;
        for (final t in rows) {
          final d = t.dueDate;
          add(
              t.id,
              t.uid,
              ChatItem(create ? null : t, {
                'Title': t.title,
                'Date': d == null ? '' : dateOf(d),
                'Time': d == null ? '' : clock(d.hour, d.minute),
                'Priority': '${t.priority}',
                'Description': t.description
              }, (f) {
                final updated = t.copyWith(
                    title: f['Title'],
                    description: f['Description'],
                    priority: int.parse(f['Priority']!));
                updated.dueDate = deadline(f);
                return create
                    ? todos.addTodo(updated)
                    : todos.updateTodo(updated);
              }));
        }
        break;
      case 'habit':
        for (final h in create
            ? [Habit(uid: uid, title: '', frequency: HabitFrequency.daily)]
            : habits.habits) {
          add(
              h.id,
              h.uid,
              ChatItem(create ? null : h,
                  {'Title': h.title, 'Frequency': h.frequency.name}, (f) {
                final updated = h.copyWith(
                    title: f['Title'],
                    frequency: HabitFrequency.values.byName(f['Frequency']!));
                return create
                    ? habits.addHabit(updated)
                    : habits.updateHabit(updated);
              }));
        }
        break;
      case 'reminder':
        for (final r in create
            ? [Reminder(uid: uid, title: '', dateTime: DateTime.now())]
            : reminders.reminders) {
          add(
              r.id,
              r.uid,
              ChatItem(create ? null : r, {
                'Title': r.title,
                'Date': create ? '' : dateOf(r.dateTime),
                'Time': create ? '' : clock(r.dateTime.hour, r.dateTime.minute),
                'Description': r.description
              }, (f) async {
                final updated = r.copyWith(
                    title: f['Title'],
                    description: f['Description'],
                    dateTime: deadline(f),
                    isCompleted: r.id.startsWith('task_') && r.isCompleted);
                if (create) {
                  await reminders.addReminder(updated);
                } else if (!await reminders.updateReminder(updated)) {
                  throw StateError('Reminder could not be updated');
                }
              }));
        }
        break;
      case 'alarm':
        for (final a in create
            ? [AlarmModel(id: const Uuid().v4(), uid: uid, hour: 0, minute: 0)]
            : alarms.alarms) {
          final days = a.daysOfWeek;
          final repeat = days.length == 7
              ? 'Daily'
              : days.length == 1
                  ? weekdays[days.single - 1]
                  : a.daysSummary;
          add(
              a.id,
              a.uid,
              ChatItem(create ? null : a, {
                'Title': a.label,
                'Time': create ? '' : clock(a.hour, a.minute),
                'Repeat': repeat,
                'Enabled': a.isEnabled ? 'Yes' : 'No'
              }, (f) {
                final time = f['Time']!.split(':');
                final value = f['Repeat']!;
                final updated = a.copyWith(
                    label: f['Title'],
                    hour: int.parse(time.first),
                    minute: int.parse(time.last),
                    isEnabled: f['Enabled'] == 'Yes',
                    daysOfWeek: switch (value) {
                      'Once' => <int>[],
                      'Daily' => [1, 2, 3, 4, 5, 6, 7],
                      'Weekdays' => [1, 2, 3, 4, 5],
                      'Weekends' => [6, 7],
                      _ => weekdays.contains(value)
                          ? [weekdays.indexOf(value) + 1]
                          : days,
                    });
                return create
                    ? alarms.addAlarm(updated)
                    : alarms.updateAlarm(updated);
              }));
        }
        break;
      case 'timetable':
        for (final s in create
            ? [TimetableSlot(uid: uid, title: '', startTime: '', endTime: '')]
            : table.slots) {
          add(
              s.id,
              s.uid,
              ChatItem(create ? null : s, {
                'Title': s.title,
                'Day': s.dayOfWeek,
                'Start': normalized(s.startTime),
                'End': normalized(s.endTime),
                'Description': s.description
              }, (f) {
                final updated = s.copyWith(
                    title: f['Title'],
                    dayOfWeek: f['Day'],
                    startTime: f['Start'],
                    endTime: f['End'],
                    description: f['Description']);
                return create
                    ? table.addSlot(updated)
                    : table.updateSlot(updated);
              }));
        }
    }
    return items;
  }

  Future<void> remove(String kind, String id) => switch (kind) {
        'task' || 'goal' => todos.deleteTodo(id),
        'habit' => habits.deleteHabit(id),
        'alarm' => alarms.deleteAlarm(id),
        'reminder' => reminders.deleteReminder(id),
        'timetable' => table.deleteSlot(id),
        _ => throw ArgumentError(kind),
      };
}
