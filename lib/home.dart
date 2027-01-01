import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:url_launcher/url_launcher.dart';

import 'catalog.dart';
import 'design_system.dart';
import 'game_screen.dart';
import 'games.dart';
import 'games_domain.dart';
import 'kit.dart';
import 'location_service.dart';
import 'main.dart';
import 'more_screens.dart';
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

class _TabBar extends StatelessWidget {
  const _TabBar({
    required this.tabs,
    required this.index,
    required this.onSelect,
  });
  final List<(IconData, IconData, String)> tabs;
  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: AppColors.surface,
      border: Border(top: BorderSide(color: AppColors.line)),
    ),
    child: SafeArea(
      top: false,
      child: SizedBox(
        height: 66,
        child: Row(
          children: [
            for (var i = 0; i < tabs.length; i++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: i == index,
                  child: InkResponse(
                    onTap: () => onSelect(i),
                    radius: 44,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOut,
                          width: 52,
                          height: 31,
                          decoration: BoxDecoration(
                            color: i == index
                                ? AppColors.violetFill
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Icon(
                            i == index ? tabs[i].$2 : tabs[i].$1,
                            size: 23,
                            color: i == index ? Colors.white : AppColors.muted,
                          ),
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
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: i == index ? AppColors.ink : AppColors.muted,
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
            const SizedBox(height: 24),
            _games(profile),
            const SizedBox(height: 24),
            _courtStrip(),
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
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _Action(
                icon: next != null ? Icons.bolt_rounded : Icons.add_rounded,
                label: next != null ? 'Find a game' : 'Create a game',
                onTap: () => next != null
                    ? FindGameSheet.show(context, profile)
                    : startGame(context),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _Action(
                icon: Icons.stadium_rounded,
                label: 'Book a court',
                onTap: () => widget.onTabChange(1),
              ),
            ),
          ],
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
            children: [
              for (final game in games)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: OpenMatchCard(match: game),
                ),
            ],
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
            title: 'Courts near you',
            onSeeAll: () => widget.onTabChange(1),
          ),
          const SizedBox(height: 12),
          EdgeStrip(
            height: 196,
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
    borderRadius: BorderRadius.circular(22),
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
                colors: [Color(0x000B1230), Color(0xF20B1230)],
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
                  style: const TextStyle(color: Color(0xFFCBD2EE)),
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
        GestureDetector(
          onTap: onProfile,
          child: Avatar(
            name: name.isEmpty ? 'P' : name,
            size: 50,
            photoUrl: (profile['photoUrl'] ?? '').toString(),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ValueListenableBuilder<AppLocation?>(
            valueListenable: LocationService.instance.current,
            builder: (context, location, _) => InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => openPage(context, const LocationPickerScreen()),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    first.isEmpty ? 'Hello' : 'Hi, $first',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: display(20),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(
                        Icons.place_rounded,
                        size: 15,
                        color: AppColors.violet,
                      ),
                      const SizedBox(width: 3),
                      Flexible(
                        child: Text(
                          location?.label ??
                              (profile['city'] ?? 'Choose your area')
                                  .toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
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
              style: IconButton.styleFrom(backgroundColor: AppColors.surface),
              onPressed: () => openPage(context, const NotificationsScreen()),
              icon: Badge(
                isLabelVisible: unread > 0,
                backgroundColor: AppColors.violetFill,
                label: Text(unread > 9 ? '9+' : '$unread'),
                child: const Icon(Icons.notifications_none_rounded),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _FindGame extends StatelessWidget {
  const _FindGame({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      gradient: AppColors.nightGradient,
      borderRadius: BorderRadius.circular(28),
    ),
    child: Stack(
      children: [
        const PositionedDirectional(
          end: -34,
          top: -8,
          child: Opacity(opacity: .9, child: PlayUpMark(size: 176)),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 210,
                child: Text(
                  'Want to play?',
                  style: display(
                    29,
                    color: Colors.white,
                    weight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              const SizedBox(
                width: 210,
                child: Text(
                  'We find the game that fits your level, time and place.',
                  style: TextStyle(color: Color(0xFFCBD2EE), height: 1.45),
                ),
              ),
              const SizedBox(height: 20),
              PrimaryButton(
                go: true,
                icon: Icons.bolt_rounded,
                label: 'Find me a game',
                onPressed: onTap,
              ),
            ],
          ),
        ),
      ],
    ),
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
    return Material(
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: AlignmentDirectional.topEnd,
            end: AlignmentDirectional.bottomStart,
            colors: [
              Color.lerp(AppColors.dark2, sportColor(game.sport), .45)!,
              AppColors.dark,
            ],
            stops: const [0, .7],
          ),
        ),
        child: InkWell(
          onTap: () => openPage(context, MatchDetailsScreen(match: game)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(sportIcon(game.sport), color: Colors.white, size: 20),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Your next game',
                        style: TextStyle(
                          color: Color(0xFFCBD2EE),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      startsInLabel(game.startUtc!.difference(DateTime.now())),
                      style: display(14, color: AppColors.lime),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text.asWritten(
                  game.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: display(
                    25,
                    color: Colors.white,
                    weight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${DateFormat('EEE, d MMM · h:mm a').format(game.startUtc!)}\n${game.court}',
                  style: const TextStyle(color: Colors.white, height: 1.55),
                ),
                const SizedBox(height: 16),
                SpotMeter(
                  joined: game.joined,
                  capacity: game.capacity,
                  onDark: true,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    AvatarStack(
                      names: game.playerNames,
                      size: 34,
                      max: 5,
                      ring: AppColors.dark,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        game.full
                            ? 'Everyone is in'
                            : game.needed == 1
                            ? '1 spot left'
                            : '${game.needed} spots left',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    CircleIconButton(
                      icon: Icons.ios_share_rounded,
                      dark: true,
                      tooltip: tr('Share'),
                      onTap: () => shareGame(game),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => CardBox(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
    onTap: onTap,
    child: Row(
      children: [
        Icon(icon, color: AppColors.violet, size: 23),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            label,
            maxLines: 2,
            style: display(13.5, weight: FontWeight.w600),
          ),
        ),
      ],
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
        Row(
          children: [
            for (final (icon, label, page) in const [
              (Icons.group_add_rounded, 'Friends', FriendsScreen()),
              (Icons.emoji_events_rounded, 'Tournaments', TournamentsScreen()),
              (Icons.leaderboard_rounded, 'Ranking', LeaderboardScreen()),
            ])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: CardBox(
                    padding: const EdgeInsets.symmetric(
                      vertical: 18,
                      horizontal: 6,
                    ),
                    onTap: () => openPage(context, page),
                    child: Column(
                      children: [
                        Icon(icon, color: AppColors.violet, size: 27),
                        const SizedBox(height: 8),
                        FittedBox(
                          child: Text(
                            label,
                            style: display(13, weight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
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
  final Widget? page = matchId.isNotEmpty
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
              decoration: const BoxDecoration(
                color: AppColors.violetFill,
                shape: BoxShape.circle,
              ),
            ),
        ],
      ),
    );
  }
}

/// The first page: what PlayUp is, and the two ways in.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.dark,
    body: Stack(
      fit: StackFit.expand,
      children: [
        const Align(
          alignment: Alignment.topCenter,
          child: FractionallySizedBox(
            heightFactor: .62,
            widthFactor: 1,
            child: Image(
              image: AssetImage('assets/images/auth_hero.jpg'),
              fit: BoxFit.cover,
            ),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0, .28, .56, 1],
              colors: [
                Color(0x990B1230),
                Color(0x330B1230),
                Color(0xFF0B1230),
                Color(0xFF0B1230),
              ],
            ),
          ),
        ),
        SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              // Scrolls only when a small phone or large text needs it.
              child: CustomScrollView(
                slivers: [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(22, 10, 22, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              PlayUpMark(size: 40),
                              SizedBox(width: 8),
                              Expanded(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: AlignmentDirectional.centerStart,
                                  child: PlayUpName(size: 23, onDark: true),
                                ),
                              ),
                              LanguageButton(),
                            ],
                          ),
                          const Spacer(),
                          Text(
                            'Your next game is one tap away.',
                            style: display(
                              34,
                              color: Colors.white,
                              weight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 18),
                          for (final (icon, text) in const [
                            (
                              Icons.bolt_rounded,
                              'Join games that match your level',
                            ),
                            (Icons.stadium_rounded, 'Book courts around Amman'),
                            (
                              Icons.trending_up_rounded,
                              'Every result moves your rating',
                            ),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(bottom: 11),
                              child: Row(
                                children: [
                                  Icon(icon, color: AppColors.lime, size: 22),
                                  const SizedBox(width: 11),
                                  Expanded(
                                    child: Text(
                                      text,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 15.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          const SizedBox(height: 16),
                          PrimaryButton(
                            go: true,
                            label: 'Create account',
                            onPressed: () => openPage(
                              context,
                              const AuthScreen(signUp: true),
                            ),
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                backgroundColor: Colors.white.withValues(
                                  alpha: .1,
                                ),
                                foregroundColor: Colors.white,
                                side: BorderSide.none,
                              ),
                              onPressed: () =>
                                  openPage(context, const AuthScreen()),
                              child: const Text('I have an account'),
                            ),
                          ),
                          Center(
                            child: TextButton(
                              style: TextButton.styleFrom(
                                foregroundColor: const Color(0xFFCBD2EE),
                              ),
                              onPressed: () => enterAsGuest(context),
                              child: const Text('Look around first'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Switches between Arabic and English at once.
class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key, this.onDark = true});
  final bool onDark;

  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(
      foregroundColor: onDark ? Colors.white : AppColors.ink,
      backgroundColor: onDark
          ? Colors.white.withValues(alpha: .14)
          : AppColors.raised,
    ),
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
