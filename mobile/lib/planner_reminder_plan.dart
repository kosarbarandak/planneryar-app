import 'planner_models.dart';
import 'planner_notifications.dart';

enum PlannerReminderTopic {
  general,
  today,
  goals,
  finance,
  period,
  challenge,
}

String _reminderText(
  String value,
  int maximum,
) {
  if (value.trim().isEmpty ||
      value.length > maximum ||
      value.contains('\u0000')) {
    throw const FormatException(
      'Invalid contextual reminder text.',
    );
  }

  return value;
}

String _dayKey(DateTime localDay) {
  return '${localDay.year.toString().padLeft(4, '0')}'
      '${localDay.month.toString().padLeft(2, '0')}'
      '${localDay.day.toString().padLeft(2, '0')}';
}

class PlannerReminderContext {
  final String id;
  final DateTime localDay;
  final PlannerReminderTopic topic;
  final int priority;
  final String title;
  final String body;

  PlannerReminderContext({
    required String id,
    required DateTime localDay,
    required this.topic,
    required this.priority,
    required String title,
    required String body,
  }) : id = PlannerRecordKey(
         'reminder_context',
         id,
       ).id,
       localDay = _localDate(localDay),
       title = _reminderText(title, 120),
       body = _reminderText(body, 1000) {
    if (priority < 0 || priority > 100) {
      throw const FormatException(
        'Reminder priority must be zero to 100.',
      );
    }
  }

  static DateTime _localDate(DateTime value) {
    // This is a local calendar date, not a UTC instant.
    if (value.isUtc ||
        value.year < 1970 ||
        value.year > 9998) {
      throw const FormatException(
        'A supported local reminder date is required.',
      );
    }

    return DateTime(
      value.year,
      value.month,
      value.day,
    );
  }

  @override
  String toString() {
    return 'PlannerReminderContext(redacted)';
  }
}

// Pure plan builder: no permission dialog, network, storage or clock reads.
// Callers supply the current instant and ONLY explicit dated contexts.
//
// Feature switches filter topics without deleting underlying user data.
// Period contexts must use manual dates/reminders, not inferred cycles.
//
// Larger priority wins.
// Ties are stable by topic, then context identifier.
class PlannerReminderPlan {
  static List<PlannerReminder> build({
    required bool enabled,
    required DateTime now,
    required int hour,
    required int minute,
    required Set<PlannerReminderTopic> enabledTopics,
    required List<PlannerReminderContext> contexts,
    required String Function(DateTime localDay) generalText,
    int days = 365,
    String generalTitle = 'پلنر',
  }) {
    if (hour < 0 ||
        hour > 23 ||
        minute < 0 ||
        minute > 59 ||
        days < 1 ||
        days > 365) {
      throw const FormatException(
        'Invalid daily reminder time/horizon.',
      );
    }

    if (!enabled) {
      return const <PlannerReminder>[];
    }

    final localNow = now.toLocal();

    if (localNow.year < 1970 ||
        localNow.year > 9997) {
      throw const FormatException(
        'Unsupported reminder planning year.',
      );
    }

    final topics =
        Set<PlannerReminderTopic>.unmodifiable(
          enabledTopics,
        );

    final frozen =
        List<PlannerReminderContext>.unmodifiable(
          contexts,
        );

    final byDay =
        <String, List<PlannerReminderContext>>{};

    final contextKeys = <String>{};

    for (final context in frozen) {
      final day = _dayKey(context.localDay);

      final identity =
          '$day/${context.topic.name}/${context.id}';

      if (!contextKeys.add(identity)) {
        throw const FormatException(
          'Duplicate dated reminder context.',
        );
      }

      if (!topics.contains(context.topic)) {
        continue;
      }

      byDay
          .putIfAbsent(
            day,
            () => <PlannerReminderContext>[],
          )
          .add(context);
    }

    for (final candidates in byDay.values) {
      candidates.sort((a, b) {
        final priority = b.priority.compareTo(
          a.priority,
        );

        if (priority != 0) {
          return priority;
        }

        final topic = a.topic.index.compareTo(
          b.topic.index,
        );

        return topic != 0
            ? topic
            : a.id.compareTo(b.id);
      });
    }

    var first = DateTime(
      localNow.year,
      localNow.month,
      localNow.day,
    );

    final todayAt = DateTime(
      first.year,
      first.month,
      first.day,
      hour,
      minute,
    );

    if (!todayAt.isAfter(localNow)) {
      first = DateTime(
        first.year,
        first.month,
        first.day + 1,
      );
    }

    final result = <PlannerReminder>[];
    final seenDates = <String>{};
    final seenTimes = <int>{};

    for (
      var offset = 0;
      offset < days;
      offset++
    ) {
      // Calendar construction preserves the selected local hour
      // across ordinary daylight-saving changes.
      final date = DateTime(
        first.year,
        first.month,
        first.day + offset,
      );

      final key = _dayKey(date);

      if (!seenDates.add(key)) {
        continue;
      }

      final at = DateTime(
        date.year,
        date.month,
        date.day,
        hour,
        minute,
      );

      // A nonexistent DST time may normalize to a valid local time.
      // Never create a second reminder for an already used local date.
      if (_dayKey(at) != key ||
          !at.isAfter(localNow)) {
        continue;
      }

      final candidates = byDay[key];

      final selected =
          candidates == null || candidates.isEmpty
          ? null
          : candidates.first;

      if (selected == null &&
          !topics.contains(
            PlannerReminderTopic.general,
          )) {
        continue;
      }

      final millis = at.millisecondsSinceEpoch;

      if (!seenTimes.add(millis)) {
        continue;
      }

      result.add(
        PlannerReminder(
          id: 'daily.$key',
          atUtc: at.toUtc(),
          title: selected?.title ?? generalTitle,
          body: selected?.body ?? generalText(date),
        ),
      );
    }

    return List<PlannerReminder>.unmodifiable(
      result,
    );
  }
}