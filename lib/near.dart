/// How far, which way and how long: everything about places that needs no
/// screen and no phone sensor, so it can be tested.
library;

import 'dart:math' as math;

const _earthKm = 6371.0088;
double _rad(double degrees) => degrees * math.pi / 180;

/// Whether these coordinates can be a real venue. Nothing is booked at 0, 0.
bool realPlace(double? latitude, double? longitude) =>
    latitude != null &&
    longitude != null &&
    latitude.isFinite &&
    longitude.isFinite &&
    latitude.abs() <= 90 &&
    longitude.abs() <= 180 &&
    (latitude.abs() > .0001 || longitude.abs() > .0001);

/// Kilometres between two points in a straight line.
double kmBetween(double lat1, double lon1, double lat2, double lon2) {
  final a =
      math.pow(math.sin(_rad(lat2 - lat1) / 2), 2) +
      math.cos(_rad(lat1)) *
          math.cos(_rad(lat2)) *
          math.pow(math.sin(_rad(lon2 - lon1) / 2), 2);
  return _earthKm * 2 * math.asin(math.min(1, math.sqrt(a)));
}

/// The direction from the first point to the second, in radians clockwise from
/// north.
double bearingTo(double lat1, double lon1, double lat2, double lon2) {
  final dLon = _rad(lon2 - lon1);
  final y = math.sin(dLon) * math.cos(_rad(lat2));
  final x =
      math.cos(_rad(lat1)) * math.sin(_rad(lat2)) -
      math.sin(_rad(lat1)) * math.cos(_rad(lat2)) * math.cos(dLon);
  return (math.atan2(y, x) + 2 * math.pi) % (2 * math.pi);
}

/// How long the phone's last place still counts as where I am.
const placeLasts = Duration(minutes: 30);

/// Whether a place the phone gave at [readAt] is too old to measure from. An
/// area I chose myself never gets old.
bool placeIsOld({
  required bool fromDevice,
  required DateTime? readAt,
  required DateTime now,
}) =>
    fromDevice &&
    (readAt == null ||
        readAt.isAfter(now.add(const Duration(minutes: 5))) ||
        now.difference(readAt) > placeLasts);

/// "350 m", "4.2 km", "18 km".
String kmLabel(double km) {
  if (km < .975) return '${math.max(1, (km * 1000 / 50).round()) * 50} m';
  if (km < 9.95) return '${km.toStringAsFixed(1)} km';
  final whole = km.round().toString();
  return '${whole.length > 3 ? '${whole.substring(0, whole.length - 3)},${whole.substring(whole.length - 3)}' : whole} km';
}

/// Streets are longer than the straight line between two points.
const _roads = 1.35;

/// Close enough to go on foot.
bool walkable(double km) => km < .8;

/// Beyond this the trip is a journey, and a guess would be worth nothing.
const farKm = 120.0;

/// About how many minutes it takes to get there: on foot when it is close,
/// otherwise by car through a city, with time to park.
int? minutesTo(double km) {
  if (km > farKm) return null;
  final road = km * _roads;
  final raw = walkable(km)
      ? road / 4.8 * 60
      : math.min(road, 12) / 34 * 60 + math.max(0, road - 12) / 65 * 60 + 2;
  final minutes = math.max(1, raw.ceil());
  return minutes <= 15 ? minutes : (minutes / 5).round() * 5;
}

/// "~6 min" or "~7 min walk"; empty when it is too far to say.
String tripLabel(double km) {
  final minutes = minutesTo(km);
  if (minutes == null) return '';
  if (walkable(km)) return '~$minutes min walk';
  if (minutes < 60) return '~$minutes min';
  final rest = minutes % 60;
  return rest == 0 ? '~${minutes ~/ 60} h' : '~${minutes ~/ 60} h $rest min';
}

/// "1.2 km · ~6 min", or nothing when my own place is unknown.
String nearLabel(double? km) => km == null
    ? ''
    : [kmLabel(km), tripLabel(km)].where((part) => part.isNotEmpty).join(' · ');

/// When to set off to be there ten minutes early. Null when it is too far, or
/// when the game is not in the next day.
DateTime? leaveBy(DateTime start, double? km, DateTime now) {
  final minutes = km == null ? null : minutesTo(km);
  if (minutes == null ||
      !start.isAfter(now) ||
      start.difference(now) > const Duration(hours: 24)) {
    return null;
  }
  return start.subtract(Duration(minutes: minutes + 10));
}

/// Where something lies on a round map with me in the middle. [x] grows to the
/// east and [y] to the south; 1 is the edge. The square root gives the near
/// things, which matter most, more room.
({double x, double y}) radarSpot({
  required double km,
  required double bearing,
  required double rangeKm,
}) {
  final r = math.sqrt((km / rangeKm).clamp(0.0, 1.0));
  return (x: r * math.sin(bearing), y: -r * math.cos(bearing));
}

/// The smallest round range that still shows the things worth showing.
double radarRange(Iterable<double> distances) {
  final near = distances.where((km) => km <= farKm).toList()..sort();
  if (near.isEmpty) return 10;
  // One far court does not push everything else into the middle.
  final reach = near[((near.length - 1) * .9).floor()];
  for (final range in const [2.0, 5.0, 10.0, 20.0, 50.0]) {
    if (reach <= range) return range;
  }
  return farKm;
}

/// Moves dots apart that would cover each other, keeping them inside the
/// circle and as near to their true place as possible. Sizes are in the same
/// unit as the spots.
List<({double x, double y})> spread(
  List<({double x, double y})> spots,
  double gap,
) {
  final xs = [for (final spot in spots) spot.x];
  final ys = [for (final spot in spots) spot.y];
  for (var round = 0; round < 60; round++) {
    var moved = false;
    for (var i = 0; i < xs.length; i++) {
      // Nothing may sit on top of me in the middle.
      final fromMe = math.sqrt(xs[i] * xs[i] + ys[i] * ys[i]);
      if (fromMe < gap * .9) {
        final angle = fromMe < 1e-6 ? i * 2.4 : math.atan2(ys[i], xs[i]);
        xs[i] = math.cos(angle) * gap * .91;
        ys[i] = math.sin(angle) * gap * .91;
        moved = true;
      }
      for (var j = i + 1; j < xs.length; j++) {
        var dx = xs[j] - xs[i], dy = ys[j] - ys[i];
        var d = math.sqrt(dx * dx + dy * dy);
        if (d >= gap) continue;
        if (d < 1e-6) {
          final angle = (i + j) * 2.4;
          dx = math.cos(angle);
          dy = math.sin(angle);
          d = 1;
          final push = gap / 2 + .001;
          xs[i] -= dx * push;
          ys[i] -= dy * push;
          xs[j] += dx * push;
          ys[j] += dy * push;
        } else {
          final push = (gap - d) / 2 + .001;
          xs[i] -= dx / d * push;
          ys[i] -= dy / d * push;
          xs[j] += dx / d * push;
          ys[j] += dy / d * push;
        }
        moved = true;
      }
    }
    for (var i = 0; i < xs.length; i++) {
      final r = math.sqrt(xs[i] * xs[i] + ys[i] * ys[i]);
      if (r > 1) {
        xs[i] /= r;
        ys[i] /= r;
      }
    }
    if (!moved) break;
  }
  return [for (var i = 0; i < xs.length; i++) (x: xs[i], y: ys[i])];
}
