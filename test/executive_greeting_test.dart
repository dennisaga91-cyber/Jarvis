import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:private_agent/services/calendar_reminder_service.dart';
import 'package:private_agent/services/hermes_evolution_service.dart';
import 'package:private_agent/services/personality_service.dart';
import 'package:private_agent/services/todo_service.dart';

import 'support/localized_app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(installPlatformChannelMocks);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final at = DateTime(2026, 12, 20, 9, 0);

  Future<void> resetAgenda() async {
    await CalendarReminderService.instance.init();
    await TodoService.instance.init();
    for (final item in CalendarReminderService.instance.items) {
      await CalendarReminderService.instance.deleteItem(item.id);
    }
    for (final task in TodoService.instance.items) {
      await TodoService.instance.deleteTask(task.id);
    }
    await HermesEvolutionService.instance.updateUser(
      '# User Profile\n- Name: Dennis\n- Identity: Primary Operator\n',
    );
  }

  Future<void> addMeeting(String title, DateTime when) =>
      CalendarReminderService.instance.addItem(
        title: title,
        description: 'Meeting with $title',
        dateTime: when,
        durationMinutes: 30,
        isReminder: false,
      );

  Future<String> greet(DateTime now) =>
      PersonalityService.instance.generateExecutiveGreeting(at: now);

  group('Executive greeting', () {
    test('reports an upcoming meeting and open tasks together', () async {
      await resetAgenda();
      final meeting = at.add(const Duration(hours: 2));
      await addMeeting('Jack', meeting);
      await TodoService.instance
          .addTask('Prepare quarterly analysis', priority: TodoPriority.high);

      final greeting = await greet(at);
      expect(greeting, contains('Dennis'));
      expect(greeting.toLowerCase(), contains('meeting is with jack'));
      expect(greeting, contains(DateFormat('h:mm a').format(meeting)));
      expect(greeting, contains('Prepare quarterly analysis'));
      expect(greeting, contains('to-do'));
    });

    test('reports a meeting that starts after midnight within 24 hours',
        () async {
      await resetAgenda();
      final lateEvening = DateTime(2026, 12, 20, 22, 30);
      await addMeeting('Jack', lateEvening.add(const Duration(hours: 2)));

      final greeting = await greet(lateEvening);
      expect(greeting.toLowerCase(), contains('meeting is with jack'));
      expect(greeting, contains('tomorrow'));
    });

    test('mentions no meeting when none is upcoming', () async {
      await resetAgenda();
      await addMeeting('Old', at.subtract(const Duration(days: 3)));
      await addMeeting('Later', at.add(const Duration(days: 3)));
      await TodoService.instance.addTask('Write report');

      final greeting = await greet(at);
      expect(greeting.toLowerCase(), isNot(contains('meeting')));
      expect(greeting, contains('Write report'));
    });

    test('counts several upcoming meetings', () async {
      await resetAgenda();
      await addMeeting('Jack', at.add(const Duration(hours: 2)));
      await addMeeting('Mia', at.add(const Duration(hours: 5)));

      final greeting = await greet(at);
      expect(greeting, contains('2 meetings'));
      expect(greeting, contains('Jack'));
    });

    test('reports a clear agenda without meetings or tasks', () async {
      await resetAgenda();

      final greeting = await greet(at);
      expect(greeting.toLowerCase(), isNot(contains('meeting')));
      expect(greeting, isNot(contains('to-do')));
      expect(greeting, contains('agenda is completely clear'));
    });

    test('reports tasks only when there is no meeting', () async {
      await resetAgenda();
      await TodoService.instance.addTask('Water the plants');

      final greeting = await greet(at);
      expect(greeting.toLowerCase(), isNot(contains('meeting')));
      expect(greeting, contains('Water the plants'));
    });
  });
}
