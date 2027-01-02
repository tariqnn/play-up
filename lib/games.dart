import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'booking_domain.dart';
import 'catalog.dart';
import 'games_domain.dart';
import 'location_service.dart';
import 'main.dart';
import 'more_screens3.dart';
import 'ui.dart';

String? get myId {
  final user = FirebaseAuth.instance.currentUser;
  return user == null || user.isAnonymous ? null : user.uid;
}

/// Calls the PlayUp server and turns its errors into plain sentences.
Future<Map<String, dynamic>> callServer(
  String name,
  Map<String, dynamic> data,
) async {
  if (myId == null) {
    throw const DomainValidationException('Sign in to continue.');
  }
  try {
    final response = await FirebaseFunctions.instanceFor(
      region: 'me-central1',
    ).httpsCallable(name).call<Map<Object?, Object?>>(data);
    return Map<String, dynamic>.from(response.data);
  } on FirebaseFunctionsException catch (error) {
    throw DomainValidationException(
      error.code == 'unavailable' || error.code == 'internal'
          ? 'No answer from PlayUp. Check your connection and try again.'
          // The server does not know this action yet.
          : error.message == 'NOT_FOUND'
          ? 'This is not open yet. Please try again in a few days.'
          : error.message ?? 'Something went wrong. Please try again.',
    );
  }
}

/// A game someone can join: on a booked court, or a run or ride outdoors.
class OpenMatch {
  OpenMatch.fromMap(Map<String, dynamic> d, {this.id})
    : title = (d['title'] ?? 'Game').toString(),
      sport = (d['sport'] ?? 'Sport').toString(),
      host = (d['hostName'] ?? 'Player').toString(),
      hostId = (d['hostId'] ?? '').toString(),
      hostReliability = (d['hostReliability'] as num?)?.toInt(),
      court = (d['courtName'] ?? 'Court').toString(),
      skill = (d['skillRange'] ?? 'Open to all').toString(),
      type = (d['type'] ?? 'Casual').toString(),
      ranked = d['ranked'] == true,
      playerIds = _strings(d['players']),
      playerNames = _strings(d['playerNames']),
      waitlist = _strings(d['waitlist']),
      teamA = _strings(d['teamA']),
      teamB = _strings(d['teamB']),
      capacity =
          (d['capacity'] as num?)?.toInt() ??
          _strings(d['players']).length +
              ((d['neededPlayers'] as num?)?.toInt() ?? 0),
      totalMinor = (d['totalMinor'] as num?)?.toInt() ?? 0,
      currency = (d['currency'] ?? 'JOD').toString(),
      bookingId = (d['bookingId'] ?? '').toString(),
      startUtc = (d['startUtc'] as Timestamp?)?.toDate().toLocal(),
      endUtc = (d['endUtc'] as Timestamp?)?.toDate().toLocal(),
      latitude = (d['latitude'] as num?)?.toDouble(),
      longitude = (d['longitude'] as num?)?.toDouble(),
      status = (d['status'] ?? 'open').toString(),
      source = (d['source'] ?? '').toString(),
      declineReason = (d['declineReason'] ?? '').toString(),
      groupId = (d['communityGroupId'] ?? '').toString(),
      activityDistance = (d['activityDistance'] ?? '').toString(),
      activityNotes = (d['activityNotes'] ?? '').toString(),
      audience = (d['audience'] ?? 'everyone').toString(),
      lookingFor = (d['lookingFor'] ?? '').toString(),
      scoreStatus = (d['scoreStatus'] ?? 'none').toString(),
      scoreSubmittedBy = (d['scoreSubmittedBy'] ?? '').toString(),
      score = d['score'] is Map
          ? Map<String, dynamic>.from(d['score'] as Map)
          : null,
      ratingChanges = {
        for (final entry in (d['ratingChanges'] as Map? ?? const {}).entries)
          entry.key.toString(): (entry.value as num).toDouble(),
      },
      mvpVotes = {
        for (final entry in (d['mvpVotes'] as Map? ?? const {}).entries)
          entry.key.toString(): entry.value.toString(),
      };

  static List<String> _strings(Object? value) =>
      (value as List? ?? const []).map((item) => item.toString()).toList();

  final String? id;
  final String title, sport, host, hostId, court, skill, type, currency;
  final String bookingId, status, source, groupId, declineReason;
  final String activityDistance, activityNotes, audience, lookingFor;
  final String scoreStatus, scoreSubmittedBy;
  final int? hostReliability;
  final int capacity, totalMinor;
  final bool ranked;
  final List<String> playerIds, playerNames, waitlist, teamA, teamB;
  final DateTime? startUtc, endUtc;
  final double? latitude, longitude;
  final Map<String, dynamic>? score;
  final Map<String, double> ratingChanges;
  final Map<String, String> mvpVotes;

  int get joined => playerIds.length;
  int get needed => math.max(0, capacity - joined);
  bool get full => needed == 0;
  bool get started => startUtc != null && !startUtc!.isAfter(DateTime.now());
  bool get cancelled => status == 'cancelled' || status == 'declined';

  /// Posted by an organiser and not yet checked by PlayUp.
  bool get pending => status == 'pending';
  bool get declined => status == 'declined';
  bool get onCourt => bookingId.isNotEmpty;
  bool get hasTeams => teamA.isNotEmpty && teamB.isNotEmpty;
  bool has(String? uid) => uid != null && playerIds.contains(uid);

  String nameOf(String uid) {
    final index = playerIds.indexOf(uid);
    return index >= 0 && index < playerNames.length
        ? playerNames[index]
        : 'Player';
  }

  String get time => startUtc == null
      ? 'Time pending'
      : DateFormat('EEE, d MMM · h:mm a').format(startUtc!);

  String get pricePerPlayer => totalMinor > 0
      ? money((totalMinor / capacity).round(), currency)
      : onCourt
      ? 'Pay at venue'
      : 'Free';

  double? distanceKmFrom(AppLocation? location) =>
      location == null || !realPlace(latitude, longitude)
      ? null
      : location.kmTo(latitude!, longitude!);
}

/// "Tonight", "Tomorrow", or the day itself.
String dayWord(DateTime start, [DateTime? today]) {
  final now = today ?? DateTime.now();
  final days = DateUtils.dateOnly(
    start,
  ).difference(DateUtils.dateOnly(now)).inHours;
  // Compared in hours, because a day with a clock change is not 24 of them.
  if (days.abs() < 12) return start.hour >= 17 ? 'Tonight' : 'Today';
  if (days > 12 && days < 36) return 'Tomorrow';
  return DateFormat('EEE, d MMM').format(start);
}

/// Games that have not started, full ones included so people can wait for a
/// spot. Soonest first.
Stream<List<OpenMatch>> openMatchesStream() => FirebaseFirestore.instance
    .collection('matches')
    .where('status', whereIn: const ['open', 'full'])
    .limit(150)
    .snapshots()
    .map((snapshot) {
      final games = [
        for (final doc in snapshot.docs)
          OpenMatch.fromMap(doc.data(), id: doc.id),
      ].where((game) => game.startUtc != null && !game.started).toList();
      games.sort((a, b) => a.startUtc!.compareTo(b.startUtc!));
      return games;
    });

/// Every game I played or will play, soonest first.
Stream<List<OpenMatch>> myGamesStream() {
  if (myId == null) return Stream.value(const []);
  return AppRepository.instance.myMatches().map((snapshot) {
    final games = [
      for (final doc in snapshot.docs)
        OpenMatch.fromMap(doc.data(), id: doc.id),
    ].where((game) => game.startUtc != null).toList();
    games.sort((a, b) => a.startUtc!.compareTo(b.startUtc!));
    return games;
  });
}

/// Games I posted without playing in them, for example for my own court.
Stream<List<OpenMatch>> myPostedGamesStream() {
  if (myId == null) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection('matches')
      .where('hostId', isEqualTo: myId)
      .limit(100)
      .snapshots()
      .map(
        (snapshot) =>
            [
                for (final doc in snapshot.docs)
                  OpenMatch.fromMap(doc.data(), id: doc.id),
              ].where((game) => !game.has(myId) && !game.started).toList()
              ..sort((a, b) => a.startUtc!.compareTo(b.startUtc!)),
      );
}

double ratingIn(Map<String, dynamic> profile, String sport) {
  final bySport = profile['ratings'];
  final value = bySport is Map ? bySport[sport] : null;
  return ((value ?? profile['rating'] ?? 0) as num).toDouble();
}

Future<void> openLink(BuildContext context, Uri link) async {
  final opened = await launchUrl(
    link,
    mode: LaunchMode.externalApplication,
  ).catchError((_) => false);
  if (!opened && context.mounted) {
    showNote(context, 'This could not be opened on your phone.');
  }
}

Future<void> shareGame(OpenMatch game) {
  final spots = game.full
      ? ''
      : '${tr(game.needed == 1 ? '1 spot left' : '${game.needed} spots left')}\n';
  return SharePlus.instance.share(
    ShareParams(
      subject: gameName(game.title),
      text:
          '${gameName(game.title)} 🏟️\n${tr(game.sport)} · ${game.court}\n'
          '${tr(game.time)}\n${tr(game.pricePerPlayer)}\n$spots'
          'https://play-up.fit/join/match/${game.id}',
    ),
  );
}

List<Widget> gameTags(OpenMatch game, {bool onDark = false}) => [
  Tag(game.skill, icon: Icons.equalizer_rounded, onDark: onDark),
  if (game.ranked)
    Tag(
      'Ranked',
      icon: Icons.emoji_events_rounded,
      color: AppColors.violet,
      onDark: onDark,
    ),
  if (game.audience == 'women')
    Tag(
      'Women only',
      icon: Icons.female_rounded,
      color: AppColors.ink,
      onDark: onDark,
    ),
  if (game.audience == 'mixed')
    Tag('Mixed', icon: Icons.wc_rounded, onDark: onDark),
  if (game.lookingFor.isNotEmpty)
    Tag(
      'Needs: ${tr(game.lookingFor)}',
      icon: Icons.person_search_rounded,
      color: AppColors.green,
      onDark: onDark,
    ),
];

/// A game in a list: when, where, who is in and how many places are free.
class OpenMatchCard extends StatelessWidget {
  const OpenMatchCard({
    super.key,
    required this.match,
    this.location,
    this.reason,
  });
  final OpenMatch match;
  final AppLocation? location;
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final game = match;
    final start = game.startUtc;
    return Press(
      child: InkWell(
        borderRadius: BorderRadius.circular(courtRadius),
        onTap: () => openPage(context, MatchDetailsScreen(match: game)),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 18),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.line)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // The hour and day are what people look for first.
              SizedBox(
                width: 84,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            start == null
                                ? '--'
                                : DateFormat('h:mm').format(start),
                            style: digits(41),
                          ),
                          const SizedBox(width: 4),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              start == null
                                  ? ''
                                  : DateFormat('a').format(start),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (start != null)
                      Text(
                        dayWord(start),
                        maxLines: 2,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.3,
                          color: AppColors.muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.asWritten(
                      game.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: display(15.5),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      game.court,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.muted, fontSize: 13.5),
                    ),
                    WithPlace(
                      builder: (context, place) {
                        final near = nearLabel(
                          game.distanceKmFrom(location ?? place),
                        );
                        return near.isEmpty
                            ? const SizedBox.shrink()
                            : Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Text(
                                  near,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              );
                      },
                    ),
                    const SizedBox(height: 9),
                    Wrap(spacing: 12, runSpacing: 6, children: gameTags(game)),
                    const SizedBox(height: 11),
                    SpotMeter(joined: game.joined, capacity: game.capacity),
                    const SizedBox(height: 7),
                    Text(
                      game.pending
                          ? 'Waiting for approval'
                          : game.declined
                          ? 'Not approved'
                          : game.has(myId)
                          ? 'You are in'
                          : game.full
                          ? 'Full, join the waiting list'
                          : game.needed == 1
                          ? '1 spot left'
                          : '${game.needed} spots left',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: game.full && !game.has(myId)
                            ? AppColors.muted
                            : AppColors.ink,
                      ),
                    ),
                    if (reason != null && reason!.isNotEmpty) ...[
                      const SizedBox(height: 7),
                      Text(
                        reason!,
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  BallDot(sport: game.sport, size: 34),
                  const SizedBox(height: 10),
                  Text(
                    game.pricePerPlayer,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const kGameSports = [
  'Basketball',
  'Football',
  'Padel',
  'Volleyball',
  'Tennis',
  'Running',
  'Cycling',
];

/// Nearest first; games without a place on the map come last, soonest first.
List<OpenMatch> nearestFirst(List<OpenMatch> games, AppLocation place) {
  final km = {
    for (final game in games) game: game.distanceKmFrom(place) ?? 1e9,
  };
  return [...games]..sort((a, b) {
    final order = km[a]!.compareTo(km[b]!);
    return order != 0 ? order : a.startUtc!.compareTo(b.startUtc!);
  });
}

/// The Games tab: open games with filters, and the games I am in.
class PlayScreen extends StatefulWidget {
  const PlayScreen({
    super.key,
    this.initialSport,
    this.initialCourt,
    this.onBack,
  });
  final String? initialSport;
  final String? initialCourt;
  final VoidCallback? onBack;

  @override
  State<PlayScreen> createState() => _PlayScreenState();
}

class _PlayScreenState extends State<PlayScreen> {
  late final _open = openMatchesStream();
  late final _mine = myGamesStream();
  late final _posted = myPostedGamesStream();
  late String _sport = widget.initialSport ?? 'All';
  String? get _court => widget.initialCourt;
  int _tab = 0;
  DateTime? _day;
  bool _spotsOnly = false;
  bool _womenOnly = false;
  bool _nearest = false;

  @override
  Widget build(BuildContext context) => AppScrollPage(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageTopBar(
          title: _court == null ? 'Games' : 'Games at $_court',
          onBack: widget.onBack,
          action: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: tr('Around you'),
                onPressed: () => openPage(context, const RadarScreen()),
                icon: const Icon(Icons.radar_rounded),
              ),
              const SizedBox(width: 4),
              IconButton.filled(
                tooltip: tr('Create a game'),
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.ink,
                  foregroundColor: AppColors.onInk,
                ),
                onPressed: () => startGame(context),
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SegmentBar(
          labels: const ['Open games', 'My games'],
          index: _tab,
          onChanged: (value) => setState(() => _tab = value),
        ),
        const SizedBox(height: 14),
        if (_tab == 0) ..._openGames() else _myGames(),
      ],
    ),
  );

  List<Widget> _openGames() {
    final today = DateUtils.dateOnly(DateTime.now());
    return [
      EdgeStrip(
        height: 44,
        children: [
          for (final sport in ['All', ...kGameSports])
            SportChip(
              label: sport,
              icon: sport == 'All' ? null : sportIcon(sport),
              selected: _sport == sport,
              onTap: () => setState(() => _sport = sport),
            ),
        ],
      ),
      const SizedBox(height: 10),
      EdgeStrip(
        height: 44,
        children: [
          SportChip(
            label: 'Any day',
            selected: _day == null,
            onTap: () => setState(() => _day = null),
          ),
          for (var i = 0; i < 7; i++)
            SportChip(
              label: i == 0
                  ? 'Today'
                  : i == 1
                  ? 'Tomorrow'
                  : DateFormat('EEE d').format(today.add(Duration(days: i))),
              selected: _day == today.add(Duration(days: i)),
              onTap: () => setState(() => _day = today.add(Duration(days: i))),
            ),
        ],
      ),
      const SizedBox(height: 10),
      EdgeStrip(
        height: 44,
        children: [
          SportChip(
            label: 'Nearest first',
            icon: Icons.near_me_rounded,
            selected: _nearest,
            onTap: () {
              if (LocationService.instance.current.value == null) {
                openPage(context, const LocationPickerScreen());
              }
              setState(() => _nearest = !_nearest);
            },
          ),
          SportChip(
            label: 'With free spots',
            icon: Icons.event_seat_rounded,
            selected: _spotsOnly,
            onTap: () => setState(() => _spotsOnly = !_spotsOnly),
          ),
          SportChip(
            label: 'Women only',
            icon: Icons.female_rounded,
            selected: _womenOnly,
            onTap: () => setState(() => _womenOnly = !_womenOnly),
          ),
        ],
      ),
      const SizedBox(height: 18),
      StreamBuilder<List<OpenMatch>>(
        stream: _open,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const ErrorBanner(
              message: 'Games could not load. Check your connection.',
            );
          }
          if (!snapshot.hasData) {
            return const Column(
              children: [LoadingBlock(height: 170), LoadingBlock(height: 170)],
            );
          }
          final games = snapshot.data!
              .where(
                (game) =>
                    (_sport == 'All' ||
                        game.sport.toLowerCase().contains(
                          _sport.toLowerCase(),
                        )) &&
                    (_court == null || game.court == _court) &&
                    (_day == null ||
                        DateUtils.isSameDay(game.startUtc, _day)) &&
                    (!_spotsOnly || !game.full) &&
                    (!_womenOnly || game.audience == 'women'),
              )
              .toList();
          if (games.isEmpty) {
            return EmptyState(
              icon: Icons.sports_rounded,
              title: 'No game like this yet',
              message:
                  'Start one. Players looking for this sport will see it here.',
              action: 'Create a game',
              onTap: () => startGame(
                context,
                sport: _sport == 'All' ? null : _sport,
                day: _day,
              ),
            );
          }
          return Column(
            children: [for (final game in games) OpenMatchCard(match: game)],
          );
        },
      ),
    ];
  }

  Widget _myGames() => StreamBuilder<List<OpenMatch>>(
    stream: _posted,
    builder: (context, snapshot) {
      final games = [...?snapshot.data?.where((g) => g.status != 'cancelled')];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (games.isNotEmpty) ...[
            const SectionHeader(title: 'Games you posted'),
            const SizedBox(height: 10),
            for (final game in games) OpenMatchCard(match: game),
            const SizedBox(height: 18),
          ],
          _joinedGames(posted: games.isNotEmpty),
        ],
      );
    },
  );

  Widget _joinedGames({required bool posted}) => StreamBuilder<List<OpenMatch>>(
    stream: _mine,
    builder: (context, snapshot) {
      if (!snapshot.hasData) return const LoadingBlock(height: 170);
      final games = snapshot.data!.where((game) => !game.cancelled).toList();
      final next = games.where((game) => !game.started).toList();
      final past = games.where((game) => game.started).toList().reversed;
      if (games.isEmpty && posted) return const SizedBox.shrink();
      if (games.isEmpty) {
        return EmptyState(
          icon: Icons.sports_rounded,
          title: 'You have no games yet',
          message: 'Join one that fits your level, or create your own.',
          action: 'See open games',
          onTap: () => setState(() => _tab = 0),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (next.isNotEmpty) ...[
            const SectionHeader(title: 'Coming up'),
            const SizedBox(height: 10),
            for (final game in next) OpenMatchCard(match: game),
            const SizedBox(height: 8),
          ],
          if (past.isNotEmpty) ...[
            const SectionHeader(title: 'Played'),
            const SizedBox(height: 10),
            for (final game in past) PastGameTile(game: game),
          ],
        ],
      );
    },
  );
}

/// Kept so that older links to "open matches" land on the new list.
class OpenMatchesScreen extends StatelessWidget {
  const OpenMatchesScreen({super.key, this.initialSport, this.initialCourt});
  final String? initialSport;
  final String? initialCourt;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: PlayScreen(
      initialSport: initialSport,
      initialCourt: initialCourt,
      onBack: () => Navigator.of(context).pop(),
    ),
  );
}

/// 1 when I won, 0 for a draw, -1 when I lost, null when there is no result.
int? myResult(OpenMatch game) {
  if (game.scoreStatus != 'confirmed' || game.score == null) return null;
  final gap =
      (game.score!['teamAScore'] as num).toInt() -
      (game.score!['teamBScore'] as num).toInt();
  return gap.sign * (game.teamA.contains(myId) ? 1 : -1);
}

class PastGameTile extends StatelessWidget {
  const PastGameTile({super.key, required this.game});
  final OpenMatch game;

  @override
  Widget build(BuildContext context) {
    final result = myResult(game);
    final change = game.ratingChanges[myId];
    final (label, color) = switch (result) {
      1 => ('Won', AppColors.green),
      0 => ('Draw', AppColors.muted),
      -1 => ('Lost', Theme.of(context).colorScheme.error),
      _ => (
        game.scoreStatus == 'pendingConfirmation'
            ? 'Score to confirm'
            : 'Add score',
        AppColors.violet,
      ),
    };
    return InkWell(
      onTap: () => openPage(context, MatchDetailsScreen(match: game)),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.line)),
        ),
        child: Row(
          children: [
            BallDot(sport: game.sport, size: 30),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.asWritten(
                    game.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    DateFormat('EEE, d MMM').format(game.startUtc!),
                    style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                  ),
                ],
              ),
            ),
            if (result != null)
              Text(
                // My own score first, so a win never looks like a loss.
                game.teamB.contains(myId)
                    ? '${game.score!['teamBScore']} - ${game.score!['teamAScore']}'
                    : '${game.score!['teamAScore']} - ${game.score!['teamBScore']}',
                textDirection: TextDirection.ltr,
                style: digits(24),
              ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  label,
                  style: TextStyle(color: color, fontWeight: FontWeight.w800),
                ),
                if (change != null)
                  Text(
                    '${change >= 0 ? '+' : ''}${change.toStringAsFixed(2)}',
                    textDirection: TextDirection.ltr,
                    style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens the create screen, or asks guests to make an account first.
void startGame(
  BuildContext context, {
  String? sport,
  DateTime? day,
  OpenMatch? again,
}) {
  if (myId == null) {
    askToSignIn(context);
    return;
  }
  openPage(context, CreateMatchScreen(sport: sport, day: day, again: again));
}

void askToSignIn(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  builder: (sheet) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      4,
      20,
      24 + MediaQuery.paddingOf(sheet).bottom,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Ball(sport: 'Basketball', size: 96, touch: true),
        const SizedBox(height: 10),
        Text('Join PlayUp to play', style: display(20)),
        const SizedBox(height: 6),
        Text(
          'You need an account to join games, book courts and keep your rating.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 18),
        PrimaryButton(
          label: 'Create account',
          onPressed: () {
            Navigator.pop(sheet);
            openPage(context, const AuthScreen(signUp: true));
          },
        ),
      ],
    ),
  ),
);

/// The best open games for me, or a new game when nothing fits.
class FindGameSheet extends StatefulWidget {
  const FindGameSheet({super.key, required this.profile});
  final Map<String, dynamic> profile;

  static Future<void> show(
    BuildContext context,
    Map<String, dynamic> profile,
  ) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => FindGameSheet(profile: profile),
  );

  @override
  State<FindGameSheet> createState() => _FindGameSheetState();
}

class _FindGameSheetState extends State<FindGameSheet> {
  late final _games = openMatchesStream();
  late final _sports = <String>{
    for (final sport in widget.profile['sports'] as List? ?? const [])
      if (kGameSports.contains(sport)) sport.toString(),
  };
  int _days = 7;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final location = LocationService.instance.current.value;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .88,
      maxChildSize: .95,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: EdgeInsets.fromLTRB(
          18,
          0,
          18,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Text('Find me a game', style: display(23)),
          const SizedBox(height: 4),
          Text(
            'We look at your level, the time and how near it is.',
            style: TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 16),
          Wrap(
            runSpacing: 8,
            children: [
              for (final sport in kGameSports)
                IntrinsicWidth(
                  child: SportChip(
                    label: sport,
                    icon: sportIcon(sport),
                    selected: _sports.contains(sport),
                    onTap: () => setState(
                      () => _sports.contains(sport)
                          ? _sports.remove(sport)
                          : _sports.add(sport),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          SegmentBar(
            labels: const ['Today', 'By tomorrow', 'This week'],
            index: _days == 1
                ? 0
                : _days == 2
                ? 1
                : 2,
            onChanged: (i) => setState(() => _days = const [1, 2, 7][i]),
          ),
          const SizedBox(height: 18),
          StreamBuilder<List<OpenMatch>>(
            stream: _games,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const ErrorBanner(
                  message: 'Games could not load. Check your connection.',
                );
              }
              if (!snapshot.hasData) return const LoadingBlock(height: 170);
              final limit = DateUtils.dateOnly(now).add(Duration(days: _days));
              final ranked = <(OpenMatch, int)>[];
              for (final game in snapshot.data!) {
                if (game.full ||
                    game.has(myId) ||
                    !game.startUtc!.isBefore(limit) ||
                    (_sports.isNotEmpty && !_sports.contains(game.sport)) ||
                    (game.audience == 'women' &&
                        widget.profile['gender'] != 'female')) {
                  continue;
                }
                ranked.add((
                  game,
                  gameFit(
                    rating: ratingIn(widget.profile, game.sport),
                    skill: game.skill,
                    startsIn: game.startUtc!.difference(now),
                    joined: game.joined,
                    capacity: game.capacity,
                    distanceKm: game.distanceKmFrom(location),
                  ),
                ));
              }
              ranked.sort((a, b) => b.$2.compareTo(a.$2));
              if (ranked.isEmpty) {
                return EmptyState(
                  icon: Icons.bolt_rounded,
                  title: 'Nothing fits right now',
                  message:
                      'Be the one who starts it. It takes less than a minute.',
                  action: 'Create a game',
                  onTap: () {
                    Navigator.pop(context);
                    startGame(context, sport: _sports.firstOrNull);
                  },
                );
              }
              return Column(
                children: [
                  for (final (game, _) in ranked.take(6))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: OpenMatchCard(
                        match: game,
                        reason: _why(game, now, location),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  String _why(OpenMatch game, DateTime now, AppLocation? location) {
    final centre = levelCentre(game.skill);
    final rating = ratingIn(widget.profile, game.sport);
    final km = game.distanceKmFrom(location);
    return [
      if (centre == null)
        'Open to every level'
      else if (rating > 0 && (centre - rating).abs() < 1)
        'Close to your level',
      if (km != null && km < 8) 'Near you',
      if (game.needed <= 2) 'Almost full',
      if (game.startUtc!.difference(now).inHours < 30) 'Starts soon',
    ].join(' · ');
  }
}

Future<List<Court>> courtsFor(String sport, DateTime start) async {
  final ids = await AppRepository.instance.availableCourtIds(
    sport: sport,
    startUtc: start,
  );
  final courts = await CatalogService.instance
      .courts()
      .firstWhere((list) => list.any((court) => ids.contains(court.id)))
      .timeout(const Duration(seconds: 8), onTimeout: () => const []);
  return courts.where((court) => ids.contains(court.id)).toList();
}
