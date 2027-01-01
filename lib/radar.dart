import 'dart:math' as math;

import 'package:flutter/services.dart';

import 'catalog.dart';
import 'location_service.dart';
import 'main.dart';
import 'more_screens3.dart';
import 'ui.dart';

/// Asks for my place in plain words, before the phone shows its own question.
class PlacePrompt extends StatefulWidget {
  const PlacePrompt({super.key});

  @override
  State<PlacePrompt> createState() => _PlacePromptState();
}

class _PlacePromptState extends State<PlacePrompt> {
  @override
  Widget build(BuildContext context) => CardBox(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('How far is the next game?', style: display(17)),
        const SizedBox(height: 5),
        Text(
          'Share your location and every game and court shows its distance and the time to get there.',
          style: TextStyle(color: AppColors.muted, height: 1.45),
        ),
        const SizedBox(height: 14),
        const LocateButton(),
        Center(
          child: TextButton(
            onPressed: () => openPage(context, const LocationPickerScreen()),
            child: const Text('Choose my area instead'),
          ),
        ),
      ],
    ),
  );
}

/// Reads the phone's place and says what to do when that is not possible.
class LocateButton extends StatefulWidget {
  const LocateButton({super.key, this.onFound, this.ask});
  final ValueChanged<AppLocation>? onFound;

  /// A question to show on a lighter button, for the top of a list.
  final String? ask;

  @override
  State<LocateButton> createState() => _LocateButtonState();
}

class _LocateButtonState extends State<LocateButton> {
  LocationProblem? _problem;
  bool _busy = false;

  Future<void> _find() async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final place = await LocationService.instance.useCurrentLocation();
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      widget.onFound?.call(place);
    } on LocationProblem catch (problem) {
      if (mounted) setState(() => _problem = problem);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (widget.ask != null)
        SecondaryButton(
          label: _busy ? 'Finding you…' : widget.ask!,
          icon: Icons.near_me_rounded,
          onPressed: _busy ? null : _find,
        )
      else
        PrimaryButton(
          label: 'Use my location',
          icon: Icons.near_me_rounded,
          busy: _busy,
          onPressed: _find,
        ),
      if (_problem != null) ...[
        const SizedBox(height: 10),
        ErrorBanner(message: _problem!.message),
        if (_problem!.settings != null)
          TextButton(
            onPressed: _problem!.settings,
            child: const Text('Open phone settings'),
          ),
        if (widget.ask != null)
          TextButton(
            onPressed: () => openPage(context, const LocationPickerScreen()),
            child: const Text('Choose my area instead'),
          ),
      ],
    ],
  );
}

/// Where the distances start from, and the way to change it.
class DistancesFrom extends StatelessWidget {
  const DistancesFrom({super.key});

  @override
  Widget build(BuildContext context) => WithPlace(
    builder: (context, place) => place == null
        ? const SizedBox.shrink()
        : InkWell(
            borderRadius: BorderRadius.circular(courtRadius),
            onTap: () => openPage(context, const LocationPickerScreen()),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  Icon(
                    place.fromDevice
                        ? Icons.near_me_rounded
                        : Icons.place_rounded,
                    size: 16,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      place.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text('Change', style: TextStyle(color: AppColors.muted)),
                ],
              ),
            ),
          ),
  );
}

/// One thing on the radar: a game as its ball, a court as a small court.
class _Blip {
  const _Blip({
    required this.id,
    required this.sport,
    required this.label,
    required this.km,
    required this.bearing,
    required this.cards,
  });
  final String id, sport, label;
  final double km, bearing;

  /// Everything at this place; the first one gives the ball.
  final List<Widget> cards;
}

/// Everything around me: north is up, the rings are kilometres.
class RadarScreen extends StatefulWidget {
  const RadarScreen({
    super.key,
    this.games,
    this.courts,
    this.showCourts = false,
  });

  /// Opens on the courts instead of the games.
  final bool showCourts;

  /// Given by tests; the live lists otherwise.
  final Stream<List<OpenMatch>>? games;
  final Stream<List<Court>>? courts;

  @override
  State<RadarScreen> createState() => _RadarScreenState();
}

class _RadarScreenState extends State<RadarScreen>
    with SingleTickerProviderStateMixin {
  late final _games = widget.games ?? openMatchesStream();
  late final _courts = widget.courts ?? CatalogService.instance.courts();
  late final _sweep = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 5),
  );
  late int _tab = widget.showCourts ? 1 : 0;
  int _days = 7;
  String? _chosen;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _sweep.stop();
    } else if (!_sweep.isAnimating) {
      _sweep.repeat();
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: AppScrollPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageTopBar(
            title: 'Around you',
            onBack: () => Navigator.of(context).pop(),
          ),
          const SizedBox(height: 16),
          SegmentBar(
            labels: const ['Games', 'Courts'],
            index: _tab,
            onChanged: (i) => setState(() {
              _tab = i;
              _chosen = null;
            }),
          ),
          const SizedBox(height: 4),
          const DistancesFrom(),
          if (_tab == 0) ...[
            const SizedBox(height: 10),
            EdgeStrip(
              height: 44,
              children: [
                for (final (days, label) in const [
                  (1, 'Today'),
                  (2, 'By tomorrow'),
                  (7, 'This week'),
                ])
                  SportChip(
                    label: label,
                    selected: _days == days,
                    onTap: () => setState(() {
                      _days = days;
                      _chosen = null;
                    }),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 18),
          WithPlace(
            builder: (context, place) => _tab == 0
                ? StreamBuilder<List<OpenMatch>>(
                    stream: _games,
                    builder: (context, snapshot) => _view(
                      place,
                      snapshot.hasError,
                      snapshot.data == null ? null : _gameBlips(snapshot.data!),
                    ),
                  )
                : StreamBuilder<List<Court>>(
                    stream: _courts,
                    builder: (context, snapshot) => _view(
                      place,
                      snapshot.hasError,
                      snapshot.data == null
                          ? null
                          : _courtBlips(snapshot.data!),
                    ),
                  ),
          ),
        ],
      ),
    ),
  );

  (List<_Blip>, int) _gameBlips(List<OpenMatch> games) {
    final limit = DateUtils.dateOnly(DateTime.now()).add(Duration(days: _days));
    final shown = games.where((game) => game.startUtc!.isBefore(limit));
    return _blips(
      shown,
      (game) => (game.latitude, game.longitude),
      (game, km, bearing) => _Blip(
        id: game.id ?? game.title,
        sport: game.sport,
        label: '${gameName(game.title)}, ${tr(kmLabel(km))}',
        km: km,
        bearing: bearing,
        cards: [OpenMatchCard(match: game)],
      ),
    );
  }

  (List<_Blip>, int) _courtBlips(List<Court> courts) => _blips(
    courts.where((court) => court.active),
    (court) => (court.latitude, court.longitude),
    (court, km, bearing) => _Blip(
      id: court.id.isEmpty ? court.name : court.id,
      sport: court.sport,
      label: '${court.name}, ${tr(kmLabel(km))}',
      km: km,
      bearing: bearing,
      cards: [CourtListCard(court: court)],
    ),
  );

  /// The things with a real place, nearest first, and how many have none.
  (List<_Blip>, int) _blips<T>(
    Iterable<T> items,
    (double?, double?) Function(T item) where,
    _Blip Function(T item, double km, double bearing) make,
  ) {
    final me = LocationService.instance.current.value;
    var lost = 0;
    final blips = <_Blip>[];
    for (final item in items) {
      final (lat, lon) = where(item);
      if (!realPlace(lat, lon)) {
        lost++;
      } else if (me != null) {
        blips.add(
          make(
            item,
            me.kmTo(lat!, lon!),
            bearingTo(me.latitude, me.longitude, lat, lon),
          ),
        );
      }
    }
    blips.sort((a, b) => a.km.compareTo(b.km));
    // One venue is one ball with a number, never a crowd of balls that seem to
    // be at different distances.
    final places = <_Blip>[];
    for (final blip in blips) {
      final spot = Offset.fromDirection(blip.bearing, blip.km);
      final same = places.indexWhere(
        (other) =>
            (Offset.fromDirection(other.bearing, other.km) - spot).distance <
            .12,
      );
      if (same < 0) {
        places.add(blip);
      } else {
        final first = places[same];
        places[same] = _Blip(
          id: first.id,
          sport: first.sport,
          label: first.label,
          km: first.km,
          bearing: first.bearing,
          cards: [...first.cards, ...blip.cards],
        );
      }
    }
    return (places, lost);
  }

  Widget _view(AppLocation? place, bool failed, (List<_Blip>, int)? found) {
    if (place == null) {
      return Column(
        children: [
          _Dial(
            sweep: _sweep,
            rangeKm: 10,
            blips: const [],
            chosen: null,
            onTap: (_) {},
          ),
          const SizedBox(height: 18),
          const PlacePrompt(),
        ],
      );
    }
    if (failed) {
      return const ErrorBanner(
        message: 'This could not load. Check your connection.',
      );
    }
    if (found == null) return const LoadingBlock(height: 360);
    final (all, lost) = found;
    // More than this and the dots would only hide each other.
    final blips = all.take(14).toList();
    final chosen =
        blips.where((blip) => blip.id == _chosen).firstOrNull ??
        blips.firstOrNull;
    final rest = all.where((blip) => blip != chosen);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Dial(
          sweep: _sweep,
          rangeKm: radarRange(blips.map((blip) => blip.km)),
          blips: blips,
          chosen: chosen?.id,
          onTap: (blip) => setState(() => _chosen = blip.id),
        ),
        if (place.rough) ...[
          const SizedBox(height: 12),
          Text(
            'Your phone shares only a rough place. Turn on Precise Location for exact distances.',
            style: TextStyle(color: AppColors.muted, fontSize: 13),
          ),
        ],
        const SizedBox(height: 8),
        if (chosen == null)
          EmptyState(
            icon: Icons.radar_rounded,
            title: _tab == 0 ? 'No games around you yet' : 'No courts found',
            message: _tab == 0
                ? 'Start one and it lights up here for everyone nearby.'
                : 'Try again in a moment.',
            action: _tab == 0 ? 'Create a game' : 'Go back',
            onTap: () =>
                _tab == 0 ? startGame(context) : Navigator.of(context).pop(),
          )
        else ...[
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            child: Column(key: ValueKey(chosen.id), children: chosen.cards),
          ),
          if (rest.isNotEmpty) ...[
            const SizedBox(height: 24),
            const SectionHeader(title: 'Nearest first'),
            const SizedBox(height: 6),
            for (final card in rest.expand((blip) => blip.cards).take(20)) card,
          ],
        ],
        if (lost > 0) ...[
          const SizedBox(height: 14),
          Text(
            lost == 1
                ? '1 more has no place on the map yet.'
                : '$lost more have no place on the map yet.',
            style: TextStyle(color: AppColors.muted, fontSize: 13),
          ),
        ],
      ],
    );
  }
}

class _Dial extends StatelessWidget {
  const _Dial({
    required this.sweep,
    required this.rangeKm,
    required this.blips,
    required this.chosen,
    required this.onTap,
  });
  final Animation<double> sweep;
  final double rangeKm;
  final List<_Blip> blips;
  final String? chosen;
  final ValueChanged<_Blip> onTap;

  static const _ball = 32.0;

  static double _quietSide(List<({double x, double y})> spots) {
    double room(double angle) => [
      for (final spot in spots)
        for (final r in const [.3, .6, .95])
          (Offset(spot.x, spot.y) - Offset.fromDirection(angle, r)).distance,
    ].fold(9, math.min);
    return const [.25, .75, 1.25, 1.75]
        .map((part) => part * math.pi)
        .reduce((a, b) => room(b) > room(a) + .01 ? b : a);
  }

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: AspectRatio(
        aspectRatio: 1,
        child: LayoutBuilder(
          builder: (context, box) {
            final radius = box.maxWidth / 2 - _ball / 2 - 4;
            final centre = box.maxWidth / 2;
            final spots = spread([
              for (final blip in blips)
                radarSpot(km: blip.km, bearing: blip.bearing, rangeKm: rangeKm),
            ], (_ball + 6) / radius);
            return Directionality(
              // A map has no reading direction: east stays on the right.
              textDirection: TextDirection.ltr,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _DialPainter(
                          sweep: sweep,
                          rangeKm: rangeKm,
                          radius: radius,
                          ink: AppColors.ink,
                          line: AppColors.night
                              ? const Color(0xFF333333)
                              : const Color(0xFFD0D0D0),
                          muted: AppColors.muted,
                          labels: _quietSide(spots),
                          north: tr('N'),
                          unit: tr('km'),
                          still: MediaQuery.disableAnimationsOf(context),
                        ),
                      ),
                    ),
                  ),
                  for (var i = 0; i < blips.length; i++)
                    AnimatedPositioned(
                      key: ValueKey(blips[i].id),
                      duration: const Duration(milliseconds: 420),
                      curve: Curves.easeOutCubic,
                      left: centre + spots[i].x * radius - 24,
                      top: centre + spots[i].y * radius - 24,
                      child: _BlipButton(
                        blip: blips[i],
                        sweep: sweep,
                        angle: math.atan2(spots[i].x, -spots[i].y),
                        size: _ball,
                        chosen: blips[i].id == chosen,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onTap(blips[i]);
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
}

class _BlipButton extends StatelessWidget {
  const _BlipButton({
    required this.blip,
    required this.sweep,
    required this.angle,
    required this.size,
    required this.chosen,
    required this.onTap,
  });
  final _Blip blip;
  final Animation<double> sweep;
  final double angle;
  final double size;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: chosen,
    label: blip.label,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox.square(
        dimension: 48,
        child: Center(
          child: AnimatedBuilder(
            animation: sweep,
            builder: (_, child) {
              // The ball jumps a little as the beam passes over it.
              final behind = (sweep.value - angle / (2 * math.pi)) % 1.0;
              final hit = sweep.isAnimating
                  ? math.max(0.0, 1 - behind * 9)
                  : 0.0;
              return Transform.scale(scale: 1 + hit * .24, child: child);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: chosen ? AppColors.ink : Colors.transparent,
                  width: 2,
                ),
              ),
              child: Badge(
                isLabelVisible: blip.cards.length > 1,
                label: Text('${blip.cards.length}'),
                backgroundColor: AppColors.ink,
                textColor: AppColors.onInk,
                offset: const Offset(6, -6),
                child: BallDot(sport: blip.sport, size: size - 4),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _DialPainter extends CustomPainter {
  _DialPainter({
    required this.sweep,
    required this.rangeKm,
    required this.radius,
    required this.ink,
    required this.line,
    required this.muted,
    required this.north,
    required this.unit,
    required this.still,
    required this.labels,
  }) : super(repaint: sweep);
  final Animation<double> sweep;
  final double rangeKm, radius;
  final Color ink, line, muted;
  final String north, unit;
  final bool still;

  /// Where the kilometres are written, away from the balls.
  final double labels;

  void _write(Canvas canvas, String text, Offset at, Color color, double size) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: digits(size, color: color, weight: FontWeight.w700),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, at - Offset(painter.width / 2, painter.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    if (!still) {
      final turn = sweep.value * 2 * math.pi - math.pi / 2;
      canvas.drawCircle(
        c,
        radius,
        Paint()
          ..shader = SweepGradient(
            colors: [
              ink.withValues(alpha: 0),
              ink.withValues(alpha: 0),
              ink.withValues(alpha: .2),
            ],
            stops: const [0, .78, 1],
            transform: GradientRotation(turn),
          ).createShader(Rect.fromCircle(center: c, radius: radius)),
      );
      canvas.drawLine(
        c,
        c + Offset.fromDirection(turn, radius),
        Paint()
          ..color = ink.withValues(alpha: .55)
          ..strokeWidth = 1.2,
      );
    }
    final ring = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (final part in const [.1, .4, 1.0]) {
      final km = rangeKm * part;
      final r = radius * math.sqrt(part);
      canvas.drawCircle(c, r, ring);
      _write(
        canvas,
        '${km == km.roundToDouble() ? km.round() : km.toStringAsFixed(1)} $unit',
        c + Offset.fromDirection(labels, r - 11),
        muted,
        13,
      );
    }
    for (final angle in const [0.0, .5, 1.0, 1.5]) {
      final way = Offset.fromDirection(angle * math.pi);
      canvas.drawLine(c + way * radius, c + way * (radius - 9), ring);
    }
    _write(canvas, north, c + Offset(0, -radius + 18), ink, 15);
    canvas
      ..drawCircle(c, 10, Paint()..color = ink.withValues(alpha: .18))
      ..drawCircle(c, 5.5, Paint()..color = ink);
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      old.rangeKm != rangeKm ||
      old.radius != radius ||
      old.labels != labels ||
      old.ink != ink ||
      old.still != still;
}
