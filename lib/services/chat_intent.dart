const kinds = ['task', 'goal', 'habit', 'reminder', 'alarm', 'timetable'];
const weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday'
];

String? commandFor(String input) {
  final text = input
      .toLowerCase()
      .replaceAll(RegExp(r'\btask\s+(?=(?:time[ -]?)?tables?\b)'), '');
  bool has(String p) => RegExp('\\b(?:$p)\\b').hasMatch(text);
  if (has(
      "do not|don['’]?t|never|how (?:do|can|would) i|how to|should i|what if")) {
    return 'read';
  }
  final verb = RegExp(
          r'\b(remove|delete|clear|erase|discard|drop|cancel|get rid of|wipe|edit|rename|update|reschedule|modify|move|change|disable|enable|turn off|turn on|set|create|add|make|schedule|remind me|wake me|show|list|view)\b')
      .firstMatch(text);
  if (verb == null) return has('mark|complete|finish|stop') ? 'read' : null;
  final v = verb[0]!;
  final op = v == 'set' && has(r'set (?:my|the|this|that)')
      ? 'edit'
      : RegExp(r'^(remove|delete|clear|erase|discard|drop|cancel|get rid of|wipe)$')
              .hasMatch(v)
          ? 'remove'
          : ['set', 'create', 'add', 'make', 'schedule', 'remind me', 'wake me']
                  .contains(v)
              ? 'create'
              : ['show', 'list', 'view'].contains(v)
                  ? 'list'
                  : 'edit';
  final types = [
    if (has(r'tasks?|to[ -]?dos?') && !has(r'task reminders?')) 'task',
    if (has('goals?')) 'goal',
    if (has('habits?')) 'habit',
    if (has('reminders?|remainders?|remind me')) 'reminder',
    if (has('alarms?|wake me')) 'alarm',
    if (has(r'time[ -]?tables?|tables?|routines?|slots?') ||
        (v != 'schedule' && has('schedules?')))
      'timetable',
  ];
  if (types.isEmpty) return op == 'remove' || op == 'edit' ? 'read' : null;
  if (types.length > 1) return 'clarify';
  final kind = types.single;
  // Keep Gemini's multi-slot routine planner.
  if (op == 'create' &&
      kind == 'timetable' &&
      !has('slots?|at|from') &&
      has('routine|plan|study|work|daily|weekly')) {
    return null;
  }
  return '${op}_$kind';
}

String clock(int h, int m) =>
    '${h.toString().padLeft(2, "0")}:${m.toString().padLeft(2, "0")}';
String dateOf(DateTime d) => d.toIso8601String().substring(0, 10);

List<String> timesIn(String text) {
  final matches = RegExp(r'\b(\d{1,2})(?::(\d\d)\s*(am|pm)?|\s*(am|pm))\b',
          caseSensitive: false)
      .allMatches(text);
  return [for (final m in matches) convertTime(m)];
}

String convertTime(RegExpMatch m) {
  final hour = int.parse(m[1]!);
  final minute = int.parse(m[2] ?? '0');
  final suffix = (m[3] ?? m[4])?.toLowerCase();
  if (minute > 59 || hour > 23 || (suffix != null && (hour < 1 || hour > 12))) {
    return '';
  }
  return clock(
      suffix == null ? hour : hour % 12 + (suffix == 'pm' ? 12 : 0), minute);
}

Map<String, String> suggestions(
    String input, String kind, bool edit, DateTime now) {
  final lower = input.toLowerCase();
  final relative = RegExp(r'\bin (\d{1,4}) (minutes?|mins?|hours?|hrs?)\b')
      .firstMatch(lower);
  final offset = relative == null
      ? null
      : now.add(Duration(
          minutes: int.parse(relative[1]!) *
              (relative[2]!.startsWith('h') ? 60 : 1)));
  final times =
      offset == null ? timesIn(input) : [clock(offset.hour, offset.minute)];
  final date = RegExp(r'\b\d{4}-\d\d-\d\d\b').stringMatch(input);
  final day =
      weekdays.where((d) => lower.contains(d.toLowerCase())).firstOrNull;
  final result = <String, String>{};
  final named = RegExp(
          r'\b(?:called|named|titled|rename .*? to|change .*? name to)\s+(.+)',
          caseSensitive: false)
      .firstMatch(input);
  if (named != null || !edit) {
    var title = named?[1] ??
        input.replaceFirst(
            RegExp(
                r'^.*?\b(?:task|goal|habit|reminder|remainder|alarm|slot|timetable|remind me|wake me)\b\s*(?:to |for |: *)?',
                caseSensitive: false),
            '');
    if (relative != null) {
      title =
          title.replaceFirst(RegExp(relative[0]!, caseSensitive: false), '');
    }
    title = title
        .replaceAll(
            RegExp(
                r'\b(?:at |from |to |by |due |on |for )?(?:\d{1,2}(?::\d\d\s*(?:am|pm)?|\s*(?:am|pm))|\d{4}-\d\d-\d\d|today|tomorrow|daily|weekly|weekdays|weekends)\b',
                caseSensitive: false),
            '')
        .trim();
    title =
        title.replaceFirst(RegExp(r'^to\s+', caseSensitive: false), '').trim();
    if (title.isNotEmpty) result['Title'] = title;
  }
  if (kind == 'habit') {
    if (lower.contains('weekly')) result['Frequency'] = 'weekly';
    if (lower.contains('daily')) result['Frequency'] = 'daily';
    return result;
  }
  if (kind == 'alarm') {
    if (times.isNotEmpty) result['Time'] = times.last;
    if (lower.contains('disable') || lower.contains('turn off')) {
      result['Enabled'] = 'No';
    }
    if (lower.contains('enable') || lower.contains('turn on')) {
      result['Enabled'] = 'Yes';
    }
    for (final value in [
      'Daily',
      'Weekdays',
      'Weekends',
      'Once',
      ...weekdays
    ]) {
      if (lower.contains(value.toLowerCase())) result['Repeat'] = value;
    }
    return result;
  }
  if (kind == 'timetable') {
    if (day != null || lower.contains('daily')) result['Day'] = day ?? 'Daily';
    if (times.isNotEmpty) result['Start'] = times.first;
    if (times.length > 1) result['End'] = times.last;
    return result;
  }
  if (times.isNotEmpty) result['Time'] = times.last;
  if (offset != null) {
    result['Date'] = dateOf(offset);
  } else if (date != null) {
    result['Date'] = date;
  } else if (lower.contains('tomorrow')) {
    result['Date'] = dateOf(DateTime(now.year, now.month, now.day + 1));
  } else if (lower.contains('today')) {
    result['Date'] = dateOf(now);
  } else if (day != null) {
    result['Date'] = dateOf(DateTime(now.year, now.month,
        now.day + 1 + (weekdays.indexOf(day) - now.weekday) % 7));
  } else if (!edit && times.isNotEmpty && times.last.isNotEmpty) {
    result['Date'] = dateOf(DateTime(
        now.year,
        now.month,
        now.day +
            (times.last.compareTo(clock(now.hour, now.minute)) <= 0 ? 1 : 0)));
  }
  return result;
}
