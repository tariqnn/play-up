import 'package:flutter_test/flutter_test.dart';
import 'package:playup/games_domain.dart';

void main() {
  double total(List<String> team, Map<String, double> ratings) =>
      team.fold(0, (sum, id) => sum + ratings[id]!);

  test('teams are even in size and as close as they can be', () {
    final ratings = {'a': 5.0, 'b': 4.0, 'c': 3.0, 'd': 2.0};
    final (a, b) = fairTeams(ratings);
    expect(a.length, 2);
    expect(b.length, 2);
    expect(total(a, ratings), total(b, ratings));
  });

  test('one star against many is balanced better than dealing in turns', () {
    final ratings = {
      'star': 6.5,
      'b': 3.0,
      'c': 3.0,
      'd': 2.9,
      'e': 1.5,
      'f': 1.2,
    };
    final (a, b) = fairTeams(ratings);
    expect({...a, ...b}, ratings.keys.toSet());
    expect((total(a, ratings) - total(b, ratings)).abs(), lessThan(.9));
  });

  test('odd and large games still place everyone once', () {
    for (final count in [3, 5, 9, 14, 15, 22, 30]) {
      final ratings = {for (var i = 0; i < count; i++) 'p$i': 1 + i * 7 % 6.0};
      final (a, b) = fairTeams(ratings);
      expect((a.length - b.length).abs(), lessThanOrEqualTo(1));
      expect({...a, ...b}.length, count);
    }
  });

  test('a game at the right level beats the same game at the wrong one', () {
    int fit(String skill, {int hours = 24, double km = 3}) => gameFit(
      rating: 3.3,
      skill: skill,
      startsIn: Duration(hours: hours),
      joined: 6,
      capacity: 10,
      distanceKm: km,
    );
    expect(fit('Intermediate'), greaterThan(fit('Competitive')));
    expect(fit('Intermediate'), greaterThan(fit('Intermediate', hours: 120)));
    expect(fit('Intermediate'), greaterThan(fit('Intermediate', km: 18)));
    expect(fit('Open to all'), greaterThan(fit('Competitive')));
    expect(fit('Intermediate'), inInclusiveRange(0, 100));
  });

  test('the weekly streak survives until the week is over', () {
    final now = DateTime(2027, 1, 6, 12); // Wednesday
    expect(weekStreak([], now), 0);
    expect(weekStreak([DateTime(2027, 1, 4)], now), 1);
    expect(weekStreak([DateTime(2026, 12, 30)], now), 1);
    expect(weekStreak([DateTime(2026, 12, 20)], now), 0);
    expect(
      weekStreak([
        DateTime(2027, 1, 3), // Sunday, this week
        DateTime(2027, 1, 2), // Saturday, last week
        DateTime(2026, 12, 22),
      ], now),
      3,
    );
    expect(weekStreak([DateTime(2027, 2, 1)], now), 0);
  });

  test('start times land on the half hour the server accepts', () {
    expect(
      nextHalfHour(DateTime(2027, 1, 1, 9, 5)),
      DateTime(2027, 1, 1, 9, 30),
    );
    expect(nextHalfHour(DateTime(2027, 1, 1, 9, 30)), DateTime(2027, 1, 1, 10));
    expect(nextHalfHour(DateTime(2027, 1, 1, 23, 45)), DateTime(2027, 1, 2));
  });

  test('countdowns read naturally', () {
    expect(startsInLabel(const Duration(minutes: 45)), 'in 45 min');
    expect(
      startsInLabel(const Duration(hours: 2, minutes: 10)),
      'in 2 h 10 min',
    );
    expect(startsInLabel(const Duration(hours: 30)), 'in 1 day');
    expect(startsInLabel(const Duration(days: 3)), 'in 3 days');
  });

  test('levels follow the rating', () {
    expect(levelName(0), 'New');
    expect(levelName(2), 'Beginner');
    expect(levelName(3.9), 'Intermediate');
    expect(levelName(4.4), 'Advanced');
    expect(levelName(6), 'Competitive');
  });

  test('the calendar link carries the time in UTC', () {
    final link = calendarLink(
      title: 'Padel',
      place: 'Khalda',
      start: DateTime.utc(2027, 1, 8, 16),
      end: DateTime.utc(2027, 1, 8, 17),
    );
    expect(link.queryParameters['dates'], '20270108T160000Z/20270108T170000Z');
  });
}
