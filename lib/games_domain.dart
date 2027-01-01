/// Rules for games that need no screen and no server, so they can be tested.
library;

/// Splits players into two even teams with the closest total rating.
///
/// Small games try every split. Bigger ones deal the players out from the
/// strongest down, always to the weaker team that still has room.
(List<String>, List<String>) fairTeams(Map<String, double> ratings) {
  final ids = ratings.keys.toList()
    ..sort((a, b) {
      final order = ratings[b]!.compareTo(ratings[a]!);
      return order != 0 ? order : a.compareTo(b);
    });
  if (ids.length < 2) return (ids, <String>[]);
  final half = (ids.length + 1) ~/ 2;
  double total(Iterable<String> team) =>
      team.fold(0, (sum, id) => sum + ratings[id]!);
  if (ids.length <= 14) {
    var best = <String>[];
    var bestGap = double.infinity;
    final all = total(ids);
    void choose(int from, List<String> team) {
      if (team.length == half) {
        // With an odd number of players, compare the average player instead.
        final gap = ids.length.isEven
            ? (all - 2 * total(team)).abs()
            : (total(team) / half - (all - total(team)) / (ids.length - half))
                  .abs();
        if (gap < bestGap - 1e-9) {
          bestGap = gap;
          best = [...team];
        }
        return;
      }
      for (var i = from; i <= ids.length - (half - team.length); i++) {
        choose(i + 1, [...team, ids[i]]);
      }
    }

    // The strongest player is always in team A: the other half is a mirror.
    choose(1, [ids.first]);
    return (best, ids.where((id) => !best.contains(id)).toList());
  }
  final a = <String>[], b = <String>[];
  for (final id in ids) {
    final toA =
        b.length >= ids.length - half ||
        (a.length < half && total(a) <= total(b));
    (toA ? a : b).add(id);
  }
  return (a, b);
}

/// The level a rating from 1 to 7 stands for.
String levelName(double rating) => rating <= 0
    ? 'New'
    : rating < 2.5
    ? 'Beginner'
    : rating < 4
    ? 'Intermediate'
    : rating < 5.5
    ? 'Advanced'
    : 'Competitive';

/// The middle of the range a game asks for, or null when everyone is welcome.
double? levelCentre(String skill) => switch (skill.toLowerCase()) {
  'beginner' => 1.8,
  'casual' => 2.4,
  'intermediate' => 3.3,
  'advanced' => 4.7,
  'competitive' => 5.8,
  _ => null,
};

/// How well a game suits a player, from 0 to 100. Level counts most, then how
/// soon it is, how near it is and how close it is to being full.
int gameFit({
  required double rating,
  required String skill,
  required Duration startsIn,
  required int joined,
  required int capacity,
  double? distanceKm,
}) {
  final centre = levelCentre(skill);
  final level = centre == null || rating <= 0
      ? 32.0
      : (40 - (centre - rating).abs() * 16).clamp(0, 40).toDouble();
  final soon = (25 - startsIn.inHours / 24 * 3.5).clamp(0, 25);
  final near = distanceKm == null
      ? 12.0
      : (20 - distanceKm * 1.1).clamp(0, 20).toDouble();
  final filling = capacity <= 0 ? 0 : 15 * (joined / capacity).clamp(0, 1);
  return (level + soon + near + filling).round();
}

/// Weeks in a row with at least one game, counting back from this week. A week
/// starts on Sunday. Not having played yet this week does not end the streak.
int weekStreak(Iterable<DateTime> played, DateTime now) {
  int week(DateTime day) {
    final date = DateTime.utc(day.year, day.month, day.day);
    return (date.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay + 4) ~/
        7;
  }

  final weeks = played.where((d) => !d.isAfter(now)).map(week).toSet();
  var current = week(now);
  if (!weeks.contains(current)) current--;
  var streak = 0;
  while (weeks.contains(current - streak)) {
    streak++;
  }
  return streak;
}

/// "in 2 h 10 min", "in 3 days" and so on.
String startsInLabel(Duration left) {
  if (left.isNegative) return 'Started';
  if (left.inMinutes < 60) return 'in ${left.inMinutes} min';
  if (left.inHours < 24) {
    final minutes = left.inMinutes % 60;
    return minutes == 0
        ? 'in ${left.inHours} h'
        : 'in ${left.inHours} h $minutes min';
  }
  return left.inDays == 1 ? 'in 1 day' : 'in ${left.inDays} days';
}

/// The next start time that the server accepts, on the hour or half hour.
DateTime nextHalfHour(DateTime time) {
  final base = DateTime(time.year, time.month, time.day, time.hour);
  return base.add(Duration(minutes: time.minute < 30 ? 30 : 60));
}

/// Full years between a birth year and now, using the lower possible age.
int youngestAge(int birthYear, DateTime now) => now.year - birthYear - 1;

/// A link that adds the game to Google Calendar.
Uri calendarLink({
  required String title,
  required String place,
  required DateTime start,
  required DateTime end,
  String details = '',
}) {
  String stamp(DateTime value) =>
      '${value.toUtc().toIso8601String().replaceAll(RegExp(r'[-:]'), '').split('.').first}Z';
  return Uri.https('calendar.google.com', '/calendar/render', {
    'action': 'TEMPLATE',
    'text': title,
    'dates': '${stamp(start)}/${stamp(end)}',
    'location': place,
    if (details.isNotEmpty) 'details': details,
  });
}
