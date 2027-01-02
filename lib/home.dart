import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:url_launcher/url_launcher.dart';

import 'catalog.dart';
import 'location_service.dart';
import 'main.dart';
import 'more_screens.dart';
import 'review_games.dart';
import 'more_screens2.dart';
import 'more_screens3.dart';
import 'profile_screen.dart';
import 'sport_activities_screen.dart';
import 'tournament_screens.dart';
import 'ui.dart';

/// The tabs of the app, with the game button in the middle.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;
  late final bool _guest = myId == null;
  late final List<Widget> _pages = _guest
      ? const [BookScreen(), PlayScreen(), GuestExitScreen()]
      : [
          HomeScreen(onTabChange: _select),
          const BookScreen(),
          const PlayScreen(),
          const CommunityScreen(),
          const ProfileOverviewScreen(),
        ];

  List<(IconData, IconData, String)> get _tabs => _guest
      ? const [
          (Icons.stadium_outlined, Icons.stadium_rounded, 'Courts'),
          (Icons.sports_outlined, Icons.sports_rounded, 'Games'),
          (Icons.login_rounded, Icons.login_rounded, 'Sign in'),
        ]
      : const [
          (Icons.home_outlined, Icons.home_rounded, 'Home'),
          (Icons.stadium_outlined, Icons.stadium_rounded, 'Courts'),
          (Icons.sports_outlined, Icons.sports_rounded, 'Games'),
          (Icons.groups_outlined, Icons.groups_rounded, 'Community'),
          (Icons.person_outline_rounded, Icons.person_rounded, 'Me'),
        ];

  final _pushes = <StreamSubscription<RemoteMessage>>[];

  /// Phone notifications open the game or booking they are about.
  Future<void> _listenForPushes() async {
    try {
      _pushes.add(FirebaseMessaging.onMessageOpenedApp.listen(_openPush));
      _pushes.add(
        FirebaseMessaging.onMessage.listen((message) {
          final title = message.notification?.title ?? '';
          if (!mounted || title.isEmpty) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(title),
              action: SnackBarAction(
                label: tr('Open'),
                onPressed: () => _openPush(message),
              ),
            ),
          );
        }),
      );
      final first = await FirebaseMessaging.instance.getInitialMessage();
      if (first != null) _openPush(first);
    } catch (_) {
      // Notifications are not available on every device.
    }
  }

  /// Phone notifications arrive in the language of the app.
  Future<void> _saveLanguage() async {
    try {
      final user = FirebaseFirestore.instance.collection('users').doc(myId);
      final saved = (await user.get()).data()?['language'];
      if (saved != AppLang.code.value) {
        await user.update({'language': AppLang.code.value});
      }
    } catch (_) {
      // Tried again the next time the app opens.
    }
  }

  void _openPush(RemoteMessage message) {
    if (mounted) openFromAlert(Navigator.of(context), message.data);
  }

  @override
  void dispose() {
    AppLang.code.removeListener(_saveLanguage);
    for (final push in _pushes) {
      push.cancel();
    }
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (!_guest) {
      unawaited(_listenForPushes());
      _saveLanguage();
      AppLang.code.addListener(_saveLanguage);
    }
    unawaited(DeepLinkService.consumePending());
  }

  void _select(int index) {
    if (_index != index) setState(() => _index = index);
  }

  @override
  Widget build(BuildContext context) {
    // Kept alive, so search, filters and scrolling survive changing tabs.
    final content = IndexedStack(
      index: _index,
      children: [
        for (var i = 0; i < _pages.length; i++)
          TickerMode(enabled: i == _index, child: _pages[i]),
      ],
    );
    return PopScope(
      // The back button goes home first, and only then leaves the app.
      canPop: _index == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _select(0);
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 760;
          return Scaffold(
            body: wide
                ? Row(
                    children: [
                      NavigationRail(
                        selectedIndex: _index,
                        onDestinationSelected: _select,
                        labelType: NavigationRailLabelType.all,
                        leading: const Padding(
                          padding: EdgeInsets.symmetric(vertical: 14),
                          child: PlayUpMark(size: 42),
                        ),
                        destinations: [
                          for (final (icon, active, label) in _tabs)
                            NavigationRailDestination(
                              icon: Icon(icon),
                              selectedIcon: Icon(active),
                              label: Text(label),
                            ),
                        ],
                      ),
                      Expanded(child: content),
                    ],
                  )
                : content,
            bottomNavigationBar: wide
                ? null
                : _TabBar(tabs: _tabs, index: _index, onSelect: _select),
          );
        },
      ),
    );
  }
}

/// The tabs. A ball rolls along the line to the one that is open.
class _TabBar extends StatelessWidget {
  const _TabBar({
    required this.tabs,
    required this.index,
    required this.onSelect,
  });
  final List<(IconData, IconData, String)> tabs;
  final int index;
  final ValueChanged<int> onSelect;

  static const _ball = 15.0;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppColors.background,
    child: SafeArea(
      top: false,
      child: SizedBox(
        height: 72,
        child: LayoutBuilder(
          builder: (context, box) {
            final part = box.maxWidth / tabs.length;
            final ltr = Directionality.of(context) == TextDirection.ltr;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: _ball - 1,
                  child: Container(height: 1, color: AppColors.line),
                ),
                TweenAnimationBuilder<double>(
                  tween: Tween(end: index.toDouble()),
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 620),
                  curve: Curves.easeOutCubic,
                  builder: (context, at, child) {
                    final x = part * (at + .5);
                    return PositionedDirectional(
                      start: x - _ball / 2,
                      top: 0,
                      child: Transform.rotate(
                        // A ball turns as far as it travels.
                        angle: x / (_ball / 2) * (ltr ? 1 : -1),
                        child: child,
                      ),
                    );
                  },
                  child: const BallDot(sport: 'Basketball', size: _ball),
                ),
                Positioned.fill(
                  top: _ball,
                  child: Row(
                    children: [
                      for (var i = 0; i < tabs.length; i++)
                        Expanded(
                          child: Semantics(
                            button: true,
                            selected: i == index,
                            child: InkResponse(
                              onTap: () => onSelect(i),
                              radius: 40,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    i == index ? tabs[i].$2 : tabs[i].$1,
                                    size: 24,
                                    color: i == index
                                        ? AppColors.ink
                                        : AppColors.muted,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    tabs[i].$3,
                                    textScaler: MediaQuery.textScalerOf(
                                      context,
                                    ).clamp(maxScaleFactor: 1.15),
                                    maxLines: 1,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: i == index
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: i == index
                                          ? AppColors.ink
                                          : AppColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

/// Starts with the next thing to do: my next game, a score to confirm, or a
/// game to join.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.onTabChange});
  final ValueChanged<int> onTabChange;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final _profile = AppRepository.instance
      .currentUserDoc()
      .asBroadcastStream();
  late final _open = openMatchesStream();
  late final _mine = myGamesStream();
  late final _courts = CatalogService.instance.courts();
  late final _events = CatalogService.instance.events();
  late final _academies = CatalogService.instance.academies();
  String? _sport;

  @override
  Widget build(BuildContext context) => StreamBuilder<Map<String, dynamic>>(
    stream: _profile,
    builder: (context, snapshot) {
      final profile = snapshot.data ?? const <String, dynamic>{};
      return AppScrollPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Greeting(profile: profile, onProfile: () => widget.onTabChange(4)),
            const SizedBox(height: 16),
            StreamBuilder<List<OpenMatch>>(
              stream: _mine,
              builder: (context, mine) =>
                  _nextThing(profile, mine.data ?? const []),
            ),
            WithPlace(
              builder: (_, place) => place != null
                  ? const SizedBox.shrink()
                  : const Padding(
                      padding: EdgeInsets.only(top: 22),
                      child: PlacePrompt(),
                    ),
            ),
            const SizedBox(height: 30),
            Rise(index: 2, child: _games(profile)),
            const SizedBox(height: 32),
            WithPlace(builder: (_, _) => _courtStrip()),
            _eventStrip(),
            _academyStrip(),
          ],
        ),
      );
    },
  );

  Widget _nextThing(Map<String, dynamic> profile, List<OpenMatch> games) {
    final now = DateTime.now();
    final live = games.where((game) => !game.cancelled);
    final next = live.where((game) => !game.started).firstOrNull;
    final toScore = live
        .where(
          (game) =>
              game.started &&
              now.difference(game.startUtc!).inDays < 7 &&
              now.difference(game.startUtc!).inMinutes > 40 &&
              !const ['Running', 'Cycling'].contains(game.sport) &&
              (game.scoreStatus == 'none' && game.joined > 1 ||
                  game.scoreStatus == 'pendingConfirmation' &&
                      game.teamA.contains(game.scoreSubmittedBy) !=
                          game.teamA.contains(myId)),
        )
        .toList()
        .reversed
        .take(2);
    return Column(
      children: [
        if (next != null)
          _NextGame(game: next)
        else
          _FindGame(onTap: () => FindGameSheet.show(context, profile)),
        const SizedBox(height: 22),
        Rise(
          index: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.symmetric(
                horizontal: BorderSide(color: AppColors.line),
              ),
            ),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Action(
                    icon: Icons.radar_rounded,
                    label: 'Around you',
                    onTap: () => openPage(context, const RadarScreen()),
                  ),
                  VerticalDivider(width: 1, color: AppColors.line),
                  next != null
                      ? _Action(
                          icon: Icons.search_rounded,
                          label: 'Find a game',
                          onTap: () => FindGameSheet.show(context, profile),
                        )
                      : _Action(
                          icon: Icons.add_rounded,
                          label: 'Create a game',
                          onTap: () => startGame(context),
                        ),
                  VerticalDivider(width: 1, color: AppColors.line),
                  _Action(
                    icon: Icons.stadium_outlined,
                    label: 'Book a court',
                    onTap: () => widget.onTabChange(1),
                  ),
                ],
              ),
            ),
          ),
        ),
        for (final game in toScore) ...[
          const SizedBox(height: 12),
          CardBox(
            padding: const EdgeInsets.all(14),
            borderColor: AppColors.violet,
            onTap: () => openPage(context, MatchDetailsScreen(match: game)),
            child: Row(
              children: [
                Icon(Icons.scoreboard_rounded, color: AppColors.violet),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        game.scoreStatus == 'none'
                            ? 'How did it end?'
                            : 'Confirm the score',
                        style: display(14.5),
                      ),
                      Text.asWritten(
                        game.title,
                        style: TextStyle(color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _games(Map<String, dynamic> profile) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SectionHeader(
        title: 'Games you can join',
        onSeeAll: () => widget.onTabChange(2),
      ),
      const SizedBox(height: 10),
      EdgeStrip(
        height: 44,
        children: [
          SportChip(
            label: 'All',
            selected: _sport == null,
            onTap: () => setState(() => _sport = null),
          ),
          for (final sport in kGameSports)
            SportChip(
              label: sport,
              icon: sportIcon(sport),
              selected: _sport == sport,
              onTap: () => setState(() => _sport = sport),
            ),
        ],
      ),
      const SizedBox(height: 14),
      StreamBuilder<List<OpenMatch>>(
        stream: _open,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const ErrorBanner(
              message: 'Games could not load. Check your connection.',
            );
          }
          if (!snapshot.hasData) return const LoadingBlock(height: 170);
          final games = snapshot.data!
              .where(
                (game) =>
                    !game.full &&
                    !game.has(myId) &&
                    (_sport == null || game.sport == _sport) &&
                    (game.audience != 'women' || profile['gender'] == 'female'),
              )
              .take(3)
              .toList();
          if (games.isEmpty) {
            return EmptyState(
              icon: Icons.sports_rounded,
              title: 'No open games right now',
              message: 'Start one and invite your friends on WhatsApp.',
              action: 'Create a game',
              onTap: () => startGame(context, sport: _sport),
            );
          }
          return Column(
            children: [for (final game in games) OpenMatchCard(match: game)],
          );
        },
      ),
    ],
  );

  Widget _courtStrip() => StreamBuilder<List<Court>>(
    stream: _courts,
    builder: (context, snapshot) {
      final courts = CatalogService.instance.nearbyCourts(
        (snapshot.data ?? const <Court>[]).where((court) => court.bookable),
        LocationService.instance.current.value,
        sport: _sport ?? 'All',
      );
      if (courts.isEmpty) return const SizedBox.shrink();
      return Column(
        children: [
          SectionHeader(
            title: LocationService.instance.current.value == null
                ? 'Courts'
                : 'Courts near you',
            onSeeAll: () => widget.onTabChange(1),
          ),
          const SizedBox(height: 12),
          EdgeStrip(
            height: 216,
            children: [
              for (final court in courts.take(8))
                CourtCarouselCard(court: court),
            ],
          ),
          const SizedBox(height: 24),
        ],
      );
    },
  );

  Widget _eventStrip() => StreamBuilder<List<EventItem>>(
    stream: _events,
    builder: (context, snapshot) {
      final events = snapshot.data ?? const <EventItem>[];
      if (events.isEmpty) return const SizedBox.shrink();
      return Column(
        children: [
          SectionHeader(
            title: 'Events',
            onSeeAll: () => openPage(context, const TournamentsScreen()),
          ),
          const SizedBox(height: 12),
          for (final event in events.take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SizedBox(
                height: 150,
                child: _PictureCard(
                  url: event.imageUrl,
                  title: event.title,
                  text: [
                    event.date,
                    event.location,
                  ].where((part) => part.isNotEmpty).join(' · '),
                  onTap: () => openPage(context, const TournamentsScreen()),
                ),
              ),
            ),
          const SizedBox(height: 12),
        ],
      );
    },
  );

  Widget _academyStrip() => StreamBuilder<List<Academy>>(
    stream: _academies,
    builder: (context, snapshot) {
      final academies = snapshot.data ?? const <Academy>[];
      if (academies.isEmpty) return const SizedBox.shrink();
      return Column(
        children: [
          SectionHeader(
            title: 'Academies',
            onSeeAll: () => openPage(context, const AcademiesListScreen()),
          ),
          const SizedBox(height: 12),
          EdgeStrip(
            height: 150,
            children: [
              for (final academy in academies.take(8))
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 12),
                  child: SizedBox(
                    width: 240,
                    child: _PictureCard(
                      url: academy.imageUrl,
                      title: academy.name,
                      text: academy.sports,
                      onTap: () => openPage(
                        context,
                        AcademyProfileScreen(academy: academy),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      );
    },
  );
}

class _PictureCard extends StatelessWidget {
  const _PictureCard({
    required this.url,
    required this.title,
    required this.text,
    required this.onTap,
  });
  final String url;
  final String title;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.dark,
    borderRadius: BorderRadius.circular(courtRadius),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          SportPicture(url: url, sport: ''),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [.1, 1],
                colors: [Color(0x00000000), Color(0xE6000000)],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: display(17, color: Colors.white),
                ),
                const SizedBox(height: 3),
                Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.onDark),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Greeting extends StatelessWidget {
  const _Greeting({required this.profile, required this.onProfile});
  final Map<String, dynamic> profile;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) {
    final name = (profile['displayName'] ?? '').toString().trim();
    final first = name.split(' ').first;
    return Row(
      children: [
        Expanded(
          child: WithPlace(
            builder: (context, location) => InkWell(
              borderRadius: BorderRadius.circular(courtRadius),
              onTap: () => openPage(context, const LocationPickerScreen()),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      first.isEmpty ? 'Hello' : 'Hi, $first',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: display(18),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(
                          location?.fromDevice == true
                              ? Icons.near_me_rounded
                              : Icons.place_rounded,
                          size: 15,
                          color: AppColors.ink,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            location?.label ??
                                (profile['city'] ?? 'Choose your area')
                                    .toString(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.expand_more_rounded,
                          size: 17,
                          color: AppColors.muted,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('notifications')
              .where('userId', isEqualTo: myId ?? '-')
              .snapshots(),
          builder: (context, snapshot) {
            final unread = (snapshot.data?.docs ?? const [])
                .where((doc) => doc.data()['read'] != true)
                .length;
            return IconButton(
              tooltip: tr('Notifications'),
              onPressed: () => openPage(context, const NotificationsScreen()),
              icon: Badge(
                isLabelVisible: unread > 0,
                backgroundColor: AppColors.ink,
                textColor: AppColors.onInk,
                label: Text(unread > 9 ? '9+' : '$unread'),
                child: const Icon(Icons.notifications_none_rounded),
              ),
            );
          },
        ),
        const SizedBox(width: 6),
        Semantics(
          button: true,
          label: tr('Me'),
          child: GestureDetector(
            onTap: onProfile,
            child: Avatar(
              name: name.isEmpty ? 'P' : name,
              size: 44,
              photoUrl: (profile['photoUrl'] ?? '').toString(),
            ),
          ),
        ),
      ],
    );
  }
}

class _FindGame extends StatelessWidget {
  const _FindGame({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      PositionedDirectional(
        end: -62,
        top: -6,
        child: Rise(
          by: -160,
          child: Ball(sport: _sportNow(), size: 216, touch: true),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 64),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Rise(
              child: Text(
                'Want to play?',
                style: display(
                  46,
                  weight: FontWeight.w800,
                ).copyWith(height: 1.02),
              ).narrow(250),
            ),
            const SizedBox(height: 14),
            Text(
              'We find the game that fits your level, time and place.',
              style: TextStyle(
                color: AppColors.muted,
                fontSize: 15,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 20),
            PrimaryButton(label: 'Find me a game', onPressed: onTap),
          ],
        ),
      ),
    ],
  );

  /// A different ball each day.
  static String _sportNow() => const [
    'Basketball',
    'Football',
    'Padel',
    'Volleyball',
  ][DateTime.now().day % 4];
}

extension on Widget {
  Widget narrow(double width) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: width),
    child: this,
  );
}

/// My next game as a ticket, with the time left.
class _NextGame extends StatefulWidget {
  const _NextGame({required this.game});
  final OpenMatch game;

  @override
  State<_NextGame> createState() => _NextGameState();
}

class _NextGameState extends State<_NextGame> {
  late final Timer _tick = Timer.periodic(
    const Duration(seconds: 30),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _tick;
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    return Press(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openPage(context, MatchDetailsScreen(match: game)),
        child: GameHero(
          game: game,
          above: 'Your next game',
          below: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SpotMeter(joined: game.joined, capacity: game.capacity),
                    const SizedBox(height: 7),
                    Text(
                      game.full
                          ? 'Everyone is in'
                          : game.needed == 1
                          ? '1 spot left'
                          : '${game.needed} spots left',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              IconButton.filled(
                tooltip: tr('Share'),
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.ink,
                  foregroundColor: AppColors.onInk,
                  fixedSize: const Size.square(52),
                ),
                onPressed: () => shareGame(game),
                icon: const Icon(Icons.ios_share_rounded, size: 21),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A game told in the order people ask: when, what, where, how far.
class GameHero extends StatelessWidget {
  const GameHero({
    super.key,
    required this.game,
    required this.above,
    this.below,
  });
  final OpenMatch game;
  final String above;
  final Widget? below;

  @override
  Widget build(BuildContext context) {
    final start = game.startUtc;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        PositionedDirectional(
          end: -66,
          top: -4,
          child: Rise(
            by: -160,
            child: Ball(sport: game.sport, size: 212, touch: true),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 14, width: double.infinity),
            Text(
              above,
              style: TextStyle(
                color: AppColors.muted,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            if (start == null)
              Text('Time pending', style: display(34))
            else ...[
              Text(
                DateFormat('h:mm').format(start),
                textScaler: MediaQuery.textScalerOf(
                  context,
                ).clamp(maxScaleFactor: 1.15),
                style: digits(116),
              ),
              const SizedBox(height: 4),
              Text(
                '${DateFormat('a').format(start)} · ${dayWord(start)}',
                style: display(17),
              ),
            ],
            const SizedBox(height: 20),
            Text.asWritten(
              game.title,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: display(25, weight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              game.court,
              style: TextStyle(color: AppColors.muted, fontSize: 15),
            ),
            TripLine(game: game),
            if (below != null) ...[const SizedBox(height: 20), below!],
          ],
        ),
      ],
    );
  }
}

/// How far the game is and when to set off.
class TripLine extends StatelessWidget {
  const TripLine({super.key, required this.game});
  final OpenMatch game;

  @override
  Widget build(BuildContext context) => WithPlace(
    builder: (context, place) {
      final km = game.distanceKmFrom(place);
      if (km == null || game.cancelled) return const SizedBox.shrink();
      final now = DateTime.now();
      final start = game.startUtc;
      final off = start == null ? null : leaveBy(start, km, now);
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [
            _fact(Icons.near_me_rounded, nearLabel(km)),
            if (off != null)
              _fact(
                walkable(km)
                    ? Icons.directions_walk_rounded
                    : Icons.directions_car_rounded,
                off.isAfter(now)
                    ? 'Leave by ${DateFormat('h:mm a').format(off)}'
                    : 'Time to leave',
              ),
          ],
        ),
      );
    },
  );

  static Widget _fact(IconData icon, String text) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 18, color: AppColors.ink),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          text,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
    ],
  );
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 17, horizontal: 6),
          child: Column(
            children: [
              Icon(icon, color: AppColors.ink, size: 26),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 2,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Friends, groups, tournaments and the leaderboard in one place.
class CommunityScreen extends StatelessWidget {
  const CommunityScreen({super.key});

  @override
  Widget build(BuildContext context) => AppScrollPage(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PageTopBar(title: 'Community'),
        const SizedBox(height: 14),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.symmetric(
              horizontal: BorderSide(color: AppColors.line),
            ),
          ),
          child: Row(
            children: [
              for (final (icon, label, page) in const [
                (Icons.group_add_outlined, 'Friends', FriendsScreen()),
                (
                  Icons.emoji_events_outlined,
                  'Tournaments',
                  TournamentsScreen(),
                ),
                (Icons.leaderboard_outlined, 'Ranking', LeaderboardScreen()),
              ])
                _Action(
                  icon: icon,
                  label: label,
                  onTap: () => openPage(context, page),
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const CommunityGroupsSection(tall: true),
        // Real activities are not connected yet, so players do not see an empty
        // page; the test build keeps the samples.
        if (useFirebaseEmulators) ...[
          const SizedBox(height: 14),
          CardBox(
            onTap: () => openPage(context, const SportActivitiesScreen()),
            child: Row(
              children: [
                Icon(Icons.terrain_rounded, color: AppColors.violet, size: 30),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Outdoor adventures', style: display(16)),
                      Text(
                        'Sea, desert, air and canyons',
                        style: TextStyle(color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ],
        const SizedBox(height: 24),
        const SectionHeader(title: 'Top players'),
        const SizedBox(height: 10),
        const TopPlayers(),
      ],
    ),
  );
}

/// What happened, newest first. Tapping opens the game or booking.
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  static IconData _icon(String type) => switch (type) {
    'spotOpened' => Icons.event_seat_rounded,
    'scoreToConfirm' || 'scoreConfirmed' => Icons.scoreboard_rounded,
    'rematch' => Icons.replay_rounded,
    'gameReview' || 'gameApproved' => Icons.fact_check_rounded,
    _ when type.startsWith('match') => Icons.sports_rounded,
    _ when type.toLowerCase().contains('booking') => Icons.stadium_rounded,
    _ when type.toLowerCase().contains('friend') => Icons.group_add_rounded,
    _ => Icons.notifications_rounded,
  };

  static Future<void> _open(
    BuildContext context,
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) async {
    final item = doc.data()!;
    if (item['read'] != true) {
      unawaited(
        doc.reference
            .update({'read': true, 'readAt': FieldValue.serverTimestamp()})
            .catchError((_) {}),
      );
    }
    openFromAlert(Navigator.of(context), item);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: AppScrollPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageTopBar(
            title: 'Notifications',
            onBack: () => Navigator.of(context).pop(),
          ),
          const SizedBox(height: 14),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('notifications')
                .where('userId', isEqualTo: myId ?? '-')
                .snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData && !snapshot.hasError) {
                return const LoadingBlock(height: 220);
              }
              final docs = [...?snapshot.data?.docs]
                ..sort(
                  (a, b) =>
                      ((b.data()['createdAt'] as Timestamp?) ?? Timestamp.now())
                          .compareTo(
                            (a.data()['createdAt'] as Timestamp?) ??
                                Timestamp.now(),
                          ),
                );
              if (docs.isEmpty) {
                return EmptyState(
                  icon: Icons.notifications_none_rounded,
                  title: 'Nothing new',
                  message:
                      'Game invites, free spots and booking answers appear here.',
                  action: 'Go back',
                  onTap: () => Navigator.of(context).pop(),
                );
              }
              return Column(
                children: [
                  for (final doc in docs.take(60))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 9),
                      child: _AlertTile(
                        item: doc.data(),
                        icon: _icon((doc.data()['type'] ?? '').toString()),
                        onTap: () => _open(context, doc),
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

/// Opens what an alert is about, from the list or from a phone notification.
void openFromAlert(NavigatorState navigator, Map<String, dynamic> alert) {
  final matchId = (alert['matchId'] ?? '').toString();
  final Widget? page = alert['type'] == 'gameReview'
      ? const ReviewGamesScreen()
      : matchId.isNotEmpty
      ? MatchDetailsScreen(matchId: matchId)
      : (alert['bookingId'] ?? '').toString().isNotEmpty
      ? const MyBookingsScreen()
      : (alert['type'] ?? '').toString().toLowerCase().contains('friend')
      ? const FriendsScreen()
      : null;
  if (page != null) {
    navigator.push(MaterialPageRoute<void>(builder: (_) => page));
  }
}

class _AlertTile extends StatelessWidget {
  const _AlertTile({
    required this.item,
    required this.icon,
    required this.onTap,
  });
  final Map<String, dynamic> item;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final body = (item['body'] ?? '').toString();
    final when = (item['createdAt'] as Timestamp?)?.toDate().toLocal();
    return CardBox(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Row(
        children: [
          Icon(icon, color: AppColors.violet),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (item['title'] ?? 'PlayUp').toString(),
                  style: TextStyle(
                    fontWeight: item['read'] == true
                        ? FontWeight.w600
                        : FontWeight.w800,
                  ),
                ),
                if (body.isNotEmpty)
                  Text(body, style: TextStyle(color: AppColors.muted)),
                if (when != null)
                  Text(
                    DateFormat('EEE, d MMM · h:mm a').format(when),
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
              ],
            ),
          ),
          if (item['read'] != true)
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: AppColors.ink,
                shape: BoxShape.circle,
              ),
            ),
        ],
      ),
    );
  }
}

/// Switches between Arabic and English at once.
class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key});

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => AppLang.set(AppLang.ar ? 'en' : 'ar'),
    child: Text(AppLang.ar ? 'English' : 'عربي'),
  );
}

Future<void> callVenue(BuildContext context, String phone) async {
  if (phone.trim().isEmpty ||
      !await launchUrl(Uri(scheme: 'tel', path: phone.trim()))) {
    if (context.mounted) {
      showNote(context, 'This venue has not added a phone number.');
    }
  }
}

bool get signedOutGuest =>
    FirebaseAuth.instance.currentUser?.isAnonymous ?? true;
