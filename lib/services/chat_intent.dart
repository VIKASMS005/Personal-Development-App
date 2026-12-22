// Removal always opens a review step. Never accept record IDs from AI output.
enum ChatIntent { normal, readOnly, removeTask, removeTimetable, clarify }

ChatIntent chatIntent(String input) {
  final text = input.toLowerCase().replaceAll(
    RegExp(r'\btask\s+(?=(?:time[ -]?)?tables?\b)'),
    '',
  );
  bool has(String pattern) => RegExp('\\b(?:$pattern)\\b').hasMatch(text);
  final task = has(r'tasks?|to[ -]?dos?');
  final table = has(r'time[ -]?tables?|tables?|routines?|schedules?|slots?');
  final removal = has(
    r'remove|delete|clear|erase|discard|drop|cancel|get rid of|wipe',
  );
  // Verbs in a new item's title (e.g. "remove weeds") are content.
  if (RegExp(
    r'^(?:please\s+)?(?:add|create|make|set)\s+(?:a |an |new )?(?:task|habit|reminder)\b',
  ).hasMatch(text.trim())) {
    return ChatIntent.normal;
  }
  if (has("do not|don['’]?t|never|how (?:do|can|would) i|how to") ||
      (!removal &&
          has(r'edit|rename|update|reschedule|modify|mark|move|change') &&
          (task || table))) {
    return ChatIntent.readOnly;
  }
  if (!removal) return ChatIntent.normal;
  if (task && table) return ChatIntent.clarify;
  if (task) return ChatIntent.removeTask;
  if (table) return ChatIntent.removeTimetable;
  return ChatIntent.readOnly;
}
