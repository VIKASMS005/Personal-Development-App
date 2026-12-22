import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grow_personal_dev/models/task_session.dart';
import 'package:grow_personal_dev/models/todo.dart';
import 'package:grow_personal_dev/providers/task_tracker_provider.dart';
import 'package:grow_personal_dev/providers/todo_provider.dart';
import 'package:grow_personal_dev/services/task_analytics.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('40 hours survive a reload with no live tasks, on the original dates',
      () {
    final now = DateTime(2026, 10, 7, 22);
    final provider = TodoProvider();
    for (var day = 1; day <= 5; day++) {
      final start = DateTime(2026, 10, day, 9);
      final session = TaskSession(
          uid: 'user',
          taskId: 'study',
          taskTitle: 'Overall Study',
          startTime: start,
          endTime: start.add(const Duration(hours: 8)),
          durationSeconds: 8 * 3600);
      provider.sessions.add(TaskSession.fromMap(session.toSqliteMap()));
    }
    final analytics = provider.analytics(now: now);
    for (final period in [
      AnalyticsPeriod.weekly,
      AnalyticsPeriod.monthly,
      AnalyticsPeriod.yearly
    ]) {
      final counts = analytics.report(period, now).current;
      expect(counts.focusSeconds, 40 * 3600);
      expect(counts.sessionCount, 5);
      expect(counts.total, 0);
    }
    expect(
        analytics
            .report(AnalyticsPeriod.daily, DateTime(2026, 10, 2))
            .current
            .focusSeconds,
        8 * 3600);
    expect(analytics.sessionsOnDay(now), isEmpty);
    final top =
        analytics.topTasksByTime(rangeFor(AnalyticsPeriod.yearly, now)).single;
    expect(top.title, 'Overall Study');
    expect(top.seconds, 40 * 3600);
    expect(provider.tasks, isEmpty);
  });

  testWidgets(
      'End and discard stop the Android notification before storage completes',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    const channel = MethodChannel('test/timer');
    final calls = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final tracker = TaskTrackerProvider(timerChannel: channel);
    addTearDown(tracker.dispose);
    final task = Todo(title: 'Overall Study');
    late BuildContext ctx;
    await tester.pumpWidget(ChangeNotifierProvider<TodoProvider>.value(
        value: TodoProvider()..todos.add(task),
        child: Builder(builder: (context) {
          ctx = context;
          return const SizedBox();
        })));
    await tester.pump();
    await tracker.startTracking(ctx, task);
    await tester.pump();
    expect(calls.last, 'syncTaskTimer');
    final saving = tracker.finish(ctx);
    expect(calls.last, 'stopTaskTimer');
    await saving;
    await tracker.startTracking(ctx, task);
    tracker.pause();
    tracker.cancelIfTracking(task.id);
    expect(calls.last, 'stopTaskTimer');
    await tester.pump();
    expect(calls.last, 'stopTaskTimer');
    expect(calls.where((c) => c == 'stopTaskTimer'), hasLength(2));
  });
}
