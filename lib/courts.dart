import 'booking_domain.dart' show DomainValidationException;
import 'catalog.dart';
import 'leaderboard_domain.dart';
import 'location_service.dart';
import 'main.dart';
import 'map_links.dart';
import 'more_screens.dart';
import 'more_screens3.dart';
import 'ui.dart';

/// All courts, nearest first.
class BookScreen extends StatefulWidget {
  const BookScreen({super.key, this.initialSport});
  final String? initialSport;

  @override
  State<BookScreen> createState() => _BookScreenState();
}

class _BookScreenState extends State<BookScreen> {
  final _search = TextEditingController();
  late Stream<List<Court>> _courts = CatalogService.instance.courts();
  late String _sport = widget.initialSport ?? 'All';
  bool _bookable = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppScrollPage(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageTopBar(
          title: 'Courts',
          action: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: tr('Around you'),
                onPressed: () =>
                    openPage(context, const RadarScreen(showCourts: true)),
                icon: const Icon(Icons.radar_rounded),
              ),
              IconButton(
                tooltip: tr('Map'),
                onPressed: () => openPage(context, const MapViewScreen()),
                icon: const Icon(Icons.map_outlined),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _search,
          onChanged: (_) => setState(() {}),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: tr('Court or area'),
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: tr('Clear'),
                    onPressed: () => setState(_search.clear),
                    icon: const Icon(Icons.close_rounded),
                  ),
          ),
        ),
        const SizedBox(height: 14),
        EdgeStrip(
          height: 44,
          children: [
            SportChip(
              label: 'Book in the app',
              icon: Icons.bolt_rounded,
              selected: _bookable,
              onTap: () => setState(() => _bookable = !_bookable),
            ),
            for (final sport in const ['All', ...kGameSports])
              SportChip(
                label: sport,
                icon: sport == 'All' ? null : sportIcon(sport),
                selected: _sport == sport,
                onTap: () => setState(() => _sport = sport),
              ),
          ],
        ),
        const SizedBox(height: 18),
        StreamBuilder<List<Court>>(
          stream: _courts,
          builder: (context, snapshot) => ValueListenableBuilder<AppLocation?>(
            valueListenable: LocationService.instance.current,
            builder: (context, location, _) {
              if (!snapshot.hasData && !snapshot.hasError) {
                return const LoadingBlock(height: 340);
              }
              final courts = CatalogService.instance
                  .nearbyCourts(
                    snapshot.data ?? const [],
                    location,
                    sport: _sport,
                    query: _search.text,
                  )
                  .where((court) => !_bookable || court.bookable)
                  .toList();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (snapshot.hasError) ...[
                    const ErrorBanner(
                      message: 'Courts could not load. Check your connection.',
                    ),
                    const SizedBox(height: 10),
                    SecondaryButton(
                      label: 'Try again',
                      onPressed: () => setState(
                        () => _courts = CatalogService.instance.courts(),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (location == null && courts.isNotEmpty) ...[
                    const LocateButton(ask: 'How far is each court?'),
                    const SizedBox(height: 18),
                  ],
                  if (courts.isNotEmpty) const DistancesFrom(),
                  for (final (i, court) in courts.indexed)
                    Padding(
                      key: ValueKey(court.id),
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Rise(
                        index: i,
                        child: CourtListCard(court: court),
                      ),
                    ),
                  if (courts.isEmpty && !snapshot.hasError)
                    EmptyState(
                      icon: Icons.stadium_rounded,
                      title: 'No courts found',
                      message: 'Try another sport or clear your search.',
                      action: 'Show all courts',
                      onTap: () => setState(() {
                        _search.clear();
                        _sport = 'All';
                        _bookable = false;
                      }),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    ),
  );
}

/// One court: pictures, facts, games played there and the way to book it.
class CourtDetailsScreen extends StatelessWidget {
  const CourtDetailsScreen({super.key, required this.court});
  final Court court;

  Future<void> _train(BuildContext context) async {
    Academy? academy;
    if (court.academyId.isNotEmpty) {
      try {
        academy = (await CatalogService.instance.academies().first)
            .where((item) => item.id == court.academyId)
            .firstOrNull;
      } catch (_) {
        // The list for this sport opens instead.
      }
    }
    if (!context.mounted) return;
    await openPage(
      context,
      academy == null
          ? AcademiesListScreen(initialSport: court.sport)
          : AcademyProfileScreen(academy: academy),
    );
  }

  /// The server only counts people who have really played here.
  Future<void> _rate(BuildContext context) async {
    if (myId == null) return askToSignIn(context);
    final stars = await showModalBottomSheet<int>(
      context: context,
      builder: (_) => _StarSheet(court.name),
    );
    if (stars == null || !context.mounted) return;
    try {
      await callServer('rateCourt', {'courtId': court.id, 'rating': stars});
      if (context.mounted) showNote(context, 'Thanks. Your rating counts now.');
    } on DomainValidationException catch (error) {
      if (context.mounted) showNote(context, error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    String hour(int value) =>
        '${(value + 11) % 12 + 1}:00 ${value % 24 < 12 ? 'AM' : 'PM'}';
    return Scaffold(
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          _Photos(court: court),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(court.name, style: display(26, weight: FontWeight.w800)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        BallDot(sport: court.sport, size: 18),
                        const SizedBox(width: 6),
                        Tag(court.sport, color: AppColors.ink),
                      ],
                    ),
                    if (court.rating.isNotEmpty)
                      Tag(
                        court.rating,
                        icon: Icons.star_rounded,
                        color: AppColors.gold,
                      ),
                    if (court.google case final google?)
                      GestureDetector(
                        onTap: () => openLink(context, google.url),
                        child: Tag(
                          'Google ${google.label}',
                          icon: Icons.star_rounded,
                          color: AppColors.gold,
                        ),
                      ),
                    if (court.bookable)
                      Tag(
                        'Open ${hour(court.openingHour)} - ${hour(court.closingHour)}',
                        icon: Icons.schedule_rounded,
                        color: AppColors.green,
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                WithPlace(
                  builder: (context, place) {
                    final km = court.distanceKmFrom(place);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (km != null) ...[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                kmLabel(km).split(' ').first,
                                style: digits(44),
                              ),
                              const SizedBox(width: 5),
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(
                                  kmLabel(km).split(' ').last,
                                  style: display(18),
                                ),
                              ),
                              if (tripLabel(km).isNotEmpty) ...[
                                const SizedBox(width: 12),
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Text(
                                    tripLabel(km),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 6),
                        ],
                        if (court.address.isNotEmpty)
                          Text(
                            court.address,
                            style: TextStyle(color: AppColors.muted),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),
                PrimaryButton(
                  label: 'Directions',
                  icon: Icons.directions_rounded,
                  onPressed: () {
                    final link = MapLinks.googleDirections(
                      name: court.name,
                      address: court.address,
                      latitude: court.latitude,
                      longitude: court.longitude,
                    );
                    if (link != null) openLink(context, link);
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: SecondaryButton(
                        label: 'Call',
                        icon: Icons.call_outlined,
                        onPressed: () => callVenue(context, court.phone),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SecondaryButton(
                        label: 'Training',
                        icon: Icons.school_outlined,
                        onPressed: () => _train(context),
                      ),
                    ),
                  ],
                ),
                if (court.id.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SecondaryButton(
                    label: 'Rate this court',
                    icon: Icons.star_outline_rounded,
                    onPressed: () => _rate(context),
                  ),
                ],
                if (court.description.trim().isNotEmpty) ...[
                  const SizedBox(height: 22),
                  Text('About', style: display(18)),
                  const SizedBox(height: 7),
                  Text(
                    court.description.trim(),
                    style: TextStyle(color: AppColors.muted, height: 1.55),
                  ),
                ],
                const SizedBox(height: 22),
                StreamBuilder<List<OpenMatch>>(
                  stream: openMatchesStream(),
                  builder: (context, snapshot) {
                    final games = (snapshot.data ?? const <OpenMatch>[])
                        .where((game) => game.court == court.name && !game.full)
                        .take(3)
                        .toList();
                    return Column(
                      children: [
                        const SectionHeader(title: 'Games here'),
                        const SizedBox(height: 10),
                        for (final game in games) OpenMatchCard(match: game),
                        if (games.isEmpty)
                          CardBox(
                            onTap: () => startGame(context, sport: court.sport),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.add_circle_outline_rounded,
                                  color: AppColors.violet,
                                ),
                                const SizedBox(width: 12),
                                const Expanded(
                                  child: Text(
                                    'No open game here yet. Start the first one.',
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomBar(
        title: court.bookable
            ? '${court.currency} ${(court.basePriceMinor / 100).toStringAsFixed(0)}'
            : null,
        subtitle: 'per hour',
        child: court.bookable
            ? PrimaryButton(
                label: 'Choose a time',
                onPressed: () => myId == null
                    ? askToSignIn(context)
                    : openPage(context, SlotSelectionScreen(court: court)),
              )
            : PrimaryButton(
                label: 'Call to book',
                icon: Icons.call_rounded,
                onPressed: () => callVenue(context, court.phone),
              ),
      ),
    );
  }
}

class _StarSheet extends StatelessWidget {
  const _StarSheet(this.name);
  final String name;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      0,
      20,
      24 + MediaQuery.paddingOf(context).bottom,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('How was the court?', style: display(20)),
        const SizedBox(height: 6),
        Text(
          name,
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var stars = 1; stars <= 5; stars++)
              IconButton(
                tooltip: '$stars / 5',
                iconSize: 38,
                onPressed: () => Navigator.pop(context, stars),
                icon: Icon(Icons.star_outline_rounded, color: AppColors.ink),
              ),
          ],
        ),
      ],
    ),
  );
}

class _Photos extends StatefulWidget {
  const _Photos({required this.court});
  final Court court;

  @override
  State<_Photos> createState() => _PhotosState();
}

class _PhotosState extends State<_Photos> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final court = widget.court;
    final images = court.galleryImages.isEmpty
        ? [courtImage(court)]
        : court.galleryImages;
    return SizedBox(
      height: 340,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(30),
            ),
            child: PageView(
              onPageChanged: (page) => setState(() => _page = page),
              children: [
                for (final image in images)
                  TweenAnimationBuilder(
                    // The picture wakes up from black and white.
                    tween: Tween(begin: 0.0, end: 1.0),
                    duration: const Duration(milliseconds: 900),
                    curve: const Interval(.25, 1, curve: Curves.easeInOut),
                    builder: (_, value, _) => Stack(
                      fit: StackFit.expand,
                      children: [
                        SportPicture(url: image, sport: court.sport),
                        Opacity(
                          opacity: value,
                          child: SportPicture(
                            url: image,
                            sport: court.sport,
                            inColour: true,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          PositionedDirectional(
            start: 14,
            end: 14,
            top: 6,
            child: SafeArea(
              bottom: false,
              child: Row(
                children: [
                  CircleIconButton(
                    icon: Icons.arrow_back_rounded,
                    tooltip: tr('Back'),
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  const Spacer(),
                  if (myId != null && court.id.isNotEmpty)
                    StreamBuilder<bool>(
                      stream: AppRepository.instance.isFavorite(court.id),
                      builder: (context, snapshot) {
                        final saved = snapshot.data ?? false;
                        return CircleIconButton(
                          icon: saved
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          tooltip: tr(saved ? 'Saved' : 'Save'),
                          onTap: () => AppRepository.instance.toggleFavorite(
                            court,
                            !saved,
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
          if (images.length > 1)
            Positioned(
              bottom: 14,
              left: 0,
              right: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < images.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: i == _page ? 22 : 7,
                      height: 7,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(
                          alpha: i == _page ? 1 : .55,
                        ),
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Everyone by experience, in my city or in my sports.
class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  int _tab = 0;
  late final _players = CatalogService.instance.topPlayers();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: AppScrollPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageTopBar(
            title: 'Ranking',
            onBack: () => Navigator.of(context).pop(),
          ),
          const SizedBox(height: 12),
          SegmentBar(
            labels: const ['Everyone', 'My city', 'My sports'],
            index: _tab,
            onChanged: (i) => setState(() => _tab = i),
          ),
          const SizedBox(height: 18),
          StreamBuilder(
            stream: _players,
            builder: (context, snapshot) {
              if (!snapshot.hasData && !snapshot.hasError) {
                return const LoadingBlock(height: 320);
              }
              final all = [
                for (final doc in snapshot.data?.docs ?? const [])
                  if (isLeaderboardProfileEligible(doc.data()))
                    (doc.id as String, doc.data() as Map<String, dynamic>),
              ];
              final me = all.where((player) => player.$1 == myId).firstOrNull;
              final mySports = me?.$2['sports'] as List? ?? const [];
              final players = [
                for (final player in all)
                  if (_tab == 0 ||
                      _tab == 1 &&
                          me != null &&
                          '${me.$2['city'] ?? ''}'.isNotEmpty &&
                          player.$2['city'] == me.$2['city'] ||
                      _tab == 2 &&
                          (player.$2['sports'] as List? ?? const []).any(
                            mySports.contains,
                          ))
                    player,
              ];
              if (players.isEmpty) {
                return EmptyState(
                  icon: Icons.leaderboard_rounded,
                  title: 'No ranking yet',
                  message: _tab == 0
                      ? 'Play a game to be the first one here.'
                      : 'Add your city and sports to your profile first.',
                  action: _tab == 0 ? 'Go back' : 'Edit profile',
                  onTap: () => _tab == 0
                      ? Navigator.of(context).pop()
                      : openPage(context, const EditProfileScreen()),
                );
              }
              return Column(
                children: [
                  for (var i = 0; i < players.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 9),
                      child: _Rank(
                        place: i + 1,
                        profile: players[i].$2,
                        mine: players[i].$1 == myId,
                        onTap: () => PlayerSheet.show(
                          context,
                          players[i].$1,
                          (players[i].$2['displayName'] ?? 'Player').toString(),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}

class _Rank extends StatelessWidget {
  const _Rank({
    required this.place,
    required this.profile,
    required this.mine,
    required this.onTap,
  });
  final int place;
  final Map<String, dynamic> profile;
  final bool mine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = (profile['displayName'] ?? 'Player').toString();
    final first = place == 1;
    final text = first ? Colors.white : AppColors.ink;
    return CardBox(
      color: first ? AppColors.dark : null,
      borderColor: mine ? AppColors.violet : null,
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: first ? 18 : 11),
      onTap: onTap,
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Text(
              '$place',
              style: display(
                first ? 26 : 17,
                color: first ? Colors.white : text,
              ),
            ),
          ),
          Avatar(
            name: name,
            size: first ? 56 : 42,
            photoUrl: (profile['photoUrl'] ?? '').toString(),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: display(first ? 17 : 14.5, color: text),
                ),
                Text(
                  'Level ${profile['level'] ?? 1}',
                  style: TextStyle(
                    color: first ? AppColors.onDark : AppColors.muted,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '${formatThousands((profile['xp'] as num?)?.toInt() ?? 0)} XP',
            textDirection: TextDirection.ltr,
            style: TextStyle(color: text, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
