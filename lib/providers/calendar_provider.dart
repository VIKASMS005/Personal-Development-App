import 'package:flutter/material.dart';
import '../models/calendar_event.dart';
import '../services/database_service.dart';

class CalendarProvider extends ChangeNotifier {
  CalendarProvider({DatabaseService? database}) : _db = database ?? DatabaseService.instance;

  final DatabaseService _db;
  List<CalendarEvent> _events = [];

  List<CalendarEvent> get events => _events;

  void clear() {
    _events = [];
    notifyListeners();
  }

  Future<void> loadEvents(String uid) async {
    _events = await _db.getCalendarEvents(uid);
    notifyListeners();
  }

  List<CalendarEvent> getEventsForDay(DateTime day) {
    return _events.where((e) {
      final eLocal = e.dateTime.toLocal();
      return eLocal.year == day.year &&
          eLocal.month == day.month &&
          eLocal.day == day.day;
    }).toList();
  }

  Future<void> addEvent(CalendarEvent event) async {
    final target = _events;
    await _db.upsertCalendarEvent(event);
    if (!identical(target, _events)) return;
    _events.add(event);
    _events.sort((a, b) => a.dateTime.compareTo(b.dateTime));
    notifyListeners();
  }

  Future<void> deleteEvent(String id) async {
    _events.removeWhere((e) => e.id == id);
    notifyListeners();
    await _db.softDeleteCalendarEvent(id);
  }
}
