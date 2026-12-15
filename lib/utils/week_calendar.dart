/// Calendar helper using Monday–Sunday weeks where each week belongs to the
/// month that contains the majority of its days (>= 4 days).
///
/// Since a week has 7 days (Mon..Sun), Thursday (`start + 3 days`) always falls
/// in the month that holds at least 4 days of that week.
class CalendarWeek {
  const CalendarWeek({
    required this.index,
    required this.start,
    required this.end,
    required this.ownerYear,
    required this.ownerMonth,
  });

  /// 1-based week number within [ownerMonth] (1..4 or 1..5).
  final int index;

  /// Monday at 00:00.
  final DateTime start;

  /// Sunday at 00:00.
  final DateTime end;

  final int ownerYear;
  final int ownerMonth;

  bool contains(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    return !day.isBefore(start) && !day.isAfter(end);
  }

  String get shortRangeLabel {
    String fmt(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
    return '${fmt(start)} a ${fmt(end)}';
  }
}

class WeekCalendar {
  const WeekCalendar._();

  /// Returns the Monday of the week containing [date].
  static DateTime mondayOf(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    return day.subtract(Duration(days: day.weekday - DateTime.monday));
  }

  /// Returns `(year, month)` that owns the week containing [date]
  /// (determined by the majority-of-days rule, i.e., Thursday's month).
  static ({int year, int month}) ownerMonthOf(DateTime date) {
    final thursday = mondayOf(date).add(const Duration(days: 3));
    return (year: thursday.year, month: thursday.month);
  }

  /// Returns all Monday–Sunday weeks belonging to `(year, month)`.
  /// Depending on the calendar, a month has 4 or 5 weeks.
  static List<CalendarWeek> weeksOfMonth(int year, int month) {
    final firstOfMonth = DateTime(year, month, 1);
    var monday = mondayOf(firstOfMonth);
    final weeks = <CalendarWeek>[];

    // Advance if this week's Thursday belongs to the previous month.
    if (monday.add(const Duration(days: 3)).month != month) {
      monday = monday.add(const Duration(days: 7));
    }

    var idx = 1;
    while (true) {
      final thursday = monday.add(const Duration(days: 3));
      if (thursday.year != year || thursday.month != month) {
        break;
      }
      weeks.add(
        CalendarWeek(
          index: idx++,
          start: monday,
          end: monday.add(const Duration(days: 6)),
          ownerYear: year,
          ownerMonth: month,
        ),
      );
      monday = monday.add(const Duration(days: 7));
    }
    return weeks;
  }

  /// Returns the 0-based index of the week containing [date], or -1 if none.
  static int weekIndexForDate(List<CalendarWeek> weeks, DateTime date) {
    for (var i = 0; i < weeks.length; i++) {
      if (weeks[i].contains(date)) {
        return i;
      }
    }
    return -1;
  }
}
