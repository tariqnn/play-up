import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:playup/near.dart';

void main() {
  // Real places, checked against a map.
  const abdali = (31.9632, 35.9106), swefieh = (31.9558, 35.8615);
  const aqaba = (29.5321, 35.0063), irbid = (32.5568, 35.8469);

  test('distances between real places are right', () {
    expect(
      kmBetween(abdali.$1, abdali.$2, swefieh.$1, swefieh.$2),
      closeTo(4.7, .1),
    );
    expect(
      kmBetween(abdali.$1, abdali.$2, irbid.$1, irbid.$2),
      closeTo(66.3, .5),
    );
    expect(
      kmBetween(abdali.$1, abdali.$2, aqaba.$1, aqaba.$2),
      closeTo(283.5, 2),
    );
    expect(kmBetween(31.9, 35.9, 31.9, 35.9), 0);
    // Across the date line and to the other side of the world.
    expect(kmBetween(0.1, 179.9, 0.1, -179.9), closeTo(22.2, .1));
    expect(kmBetween(10, 20, -10, -160), closeTo(20015, 2));
  });

  test('the distance is the same there and back', () {
    final random = math.Random(4);
    for (var i = 0; i < 500; i++) {
      double lat() => random.nextDouble() * 178 - 89;
      double lon() => random.nextDouble() * 358 - 179;
      final (a, b, c, d) = (lat(), lon(), lat(), lon());
      final there = kmBetween(a, b, c, d);
      expect(there, closeTo(kmBetween(c, d, a, b), 1e-6));
      expect(there.isFinite && there >= 0 && there < 20038, isTrue);
    }
  });

  test('directions point the right way', () {
    double degrees(double lat, double lon) =>
        bearingTo(31.95, 35.9, lat, lon) * 180 / math.pi;
    expect(degrees(32.95, 35.9), closeTo(0, .1));
    expect(degrees(31.95, 36.9), closeTo(90, .5));
    expect(degrees(30.95, 35.9), closeTo(180, .1));
    expect(degrees(31.95, 34.9), closeTo(270, .5));
  });

  test('places that cannot be real are not used', () {
    expect(realPlace(31.9, 35.9), isTrue);
    expect(realPlace(null, 35.9), isFalse);
    expect(realPlace(31.9, null), isFalse);
    expect(realPlace(0, 0), isFalse);
    expect(realPlace(95, 35), isFalse);
    expect(realPlace(31, 200), isFalse);
    expect(realPlace(double.nan, 35), isFalse);
  });

  test('distances read well', () {
    expect(kmLabel(0), '50 m');
    expect(kmLabel(.04), '50 m');
    expect(kmLabel(.349), '350 m');
    expect(kmLabel(.97), '950 m');
    expect(kmLabel(.98), '1.0 km');
    expect(kmLabel(4.24), '4.2 km');
    expect(kmLabel(9.94), '9.9 km');
    expect(kmLabel(9.96), '10 km');
    expect(kmLabel(283.6), '284 km');
    expect(kmLabel(11280), '11,280 km');
  });

  test('the trip time grows with the distance and stays sensible', () {
    var last = 0;
    for (var km = .8; km <= farKm; km += .1) {
      final minutes = minutesTo(km)!;
      expect(minutes, greaterThanOrEqualTo(last));
      last = minutes;
    }
    expect(minutesTo(4.7), inInclusiveRange(12, 20));
    expect(minutesTo(66.3), inInclusiveRange(75, 110));
    expect(minutesTo(300), isNull);
    expect(tripLabel(.3), '~6 min walk');
    expect(tripLabel(1.2), '~5 min');
    expect(tripLabel(66.3), startsWith('~1 h'));
    expect(tripLabel(300), '');
    expect(nearLabel(null), '');
    expect(nearLabel(300), '300 km');
    expect(nearLabel(1.2), '1.2 km · ~5 min');
  });

  test('leave by gets me there ten minutes early', () {
    final now = DateTime(2027, 1, 2, 17);
    final start = DateTime(2027, 1, 2, 20);
    expect(leaveBy(start, 1.2, now), DateTime(2027, 1, 2, 19, 45));
    expect(leaveBy(start, null, now), isNull);
    expect(leaveBy(start, 500, now), isNull);
    expect(leaveBy(start.add(const Duration(days: 2)), 1, now), isNull);
    expect(leaveBy(now.subtract(const Duration(hours: 1)), 1, now), isNull);
  });

  test('the radar puts north up and near things near the middle', () {
    final north = radarSpot(km: 5, bearing: 0, rangeKm: 10);
    expect(north.x, closeTo(0, 1e-9));
    expect(north.y, lessThan(0));
    final east = radarSpot(km: 10, bearing: math.pi / 2, rangeKm: 10);
    expect(east.x, closeTo(1, 1e-9));
    final far = radarSpot(km: 400, bearing: math.pi, rangeKm: 10);
    expect(far.y, closeTo(1, 1e-9));
    expect(radarRange([]), 10);
    expect(radarRange([.4, 1.1]), 2);
    expect(radarRange([1, 2, 3, 4, 4, 4, 4, 4, 4, 4, 48]), 5);
    expect(radarRange([900]), 10);
  });

  test('dots on the radar never cover each other or leave the circle', () {
    final random = math.Random(8);
    for (var round = 0; round < 40; round++) {
      final spots = [
        for (var i = 0; i < 14; i++)
          radarSpot(
            km: random.nextDouble() * (round.isEven ? 1 : 12),
            bearing: round % 5 == 0 ? 1 : random.nextDouble() * 6.28,
            rangeKm: 10,
          ),
      ];
      final placed = spread(spots, .17);
      for (var i = 0; i < placed.length; i++) {
        final a = placed[i];
        expect(math.sqrt(a.x * a.x + a.y * a.y), lessThan(1.001));
        for (var j = i + 1; j < placed.length; j++) {
          final b = placed[j];
          final gap = math.sqrt(
            math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2),
          );
          expect(gap, greaterThan(.1));
        }
      }
    }
    // The same court three times.
    expect(spread(List.filled(3, (x: .5, y: .5)), .17).toSet().length, 3);
  });
}
