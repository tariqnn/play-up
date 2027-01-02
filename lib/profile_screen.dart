import 'package:cloud_firestore/cloud_firestore.dart';

import 'catalog.dart';
import 'games_domain.dart';
import 'leaderboard_domain.dart';
import 'main.dart';
import 'more_screens.dart';
import 'review_games.dart';
import 'ui.dart';

/// Me: my card, how my rating moves, and everything I own in the app.
class ProfileOverviewScreen extends StatefulWidget {
  const ProfileOverviewScreen({super.key});

  @override
  State<ProfileOverviewScreen> createState() => _ProfileOverviewScreenState();
}

class _ProfileOverviewScreenState extends State<ProfileOverviewScreen> {
  late final _profile = AppRepository.instance.currentUserDoc();
  late final _games = myGamesStream();
  late final _manager = AppRepository.instance.canCreateExternalMatches();
  String? _sport;

  @override
  Widget build(BuildContext context) => StreamBuilder<Map<String, dynamic>>(
    stream: _profile,
    builder: (context, snapshot) {
      final me = snapshot.data;
      if (me == null) {
        return const AppScrollPage(child: LoadingBlock(height: 320));
      }
      return StreamBuilder<List<OpenMatch>>(
        stream: _games,
        builder: (context, games) => _page(me, games.data ?? const []),
      );
    },
  );

  Widget _page(Map<String, dynamic> me, List<OpenMatch> games) {
    final played = games
        .where((game) => game.started && !game.cancelled)
        .toList();
    final ratings = <String, double>{
      for (final entry
          in (me['ratings'] is Map ? me['ratings'] as Map : const {}).entries)
        entry.key.toString(): (entry.value as num).toDouble(),
    };
    final sports = {
      for (final sport in me['sports'] as List? ?? const []) sport.toString(),
      ...ratings.keys,
    }.toList();
    final sport = _sport ?? sports.firstOrNull;
    final results = played.where((game) => game.sport == sport).toList();
    return AppScrollPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageTopBar(
            title: 'Me',
            action: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const LookButton(),
                const LanguageButton(),
                IconButton(
                  tooltip: tr('Settings'),
                  onPressed: () => openPage(context, const SettingsScreen()),
                  icon: const Icon(Icons.settings_outlined),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _Card(
            me: me,
            sports: sports,
            ratings: ratings,
            sport: sport,
            streak: weekStreak(
              played.map((game) => game.startUtc!),
              DateTime.now(),
            ),
            onSport: (value) => setState(() => _sport = value),
          ),
          if (sport != null) ...[
            const SizedBox(height: 22),
            SectionHeader(title: 'Your $sport rating'),
            const SizedBox(height: 10),
            _RatingChart(now: ratings[sport] ?? 0, games: results),
          ],
          if (played.isNotEmpty) ...[
            const SizedBox(height: 22),
            const SectionHeader(title: 'Last games'),
            const SizedBox(height: 10),
            for (final game in played.reversed.take(3))
              PastGameTile(game: game),
          ],
          const SizedBox(height: 14),
          FutureBuilder<bool>(
            future: _manager,
            builder: (context, manager) => manager.data == true
                ? SettingsTile(
                    icon: Icons.fact_check_rounded,
                    title: 'Games to approve',
                    onTap: () => openPage(context, const ReviewGamesScreen()),
                  )
                : const SizedBox.shrink(),
          ),
          for (final (icon, title, page) in <(IconData, String, Widget)>[
            (Icons.stadium_rounded, 'My bookings', const MyBookingsScreen()),
            (Icons.group_rounded, 'Friends', const FriendsScreen()),
            (
              Icons.card_giftcard_rounded,
              'Points and rewards',
              const Scaffold(body: RewardsScreen()),
            ),
            (
              Icons.military_tech_rounded,
              'Achievements',
              const AchievementsScreen(),
            ),
            (
              Icons.badge_rounded,
              'Share my player card',
              const PlayerCardScreen(),
            ),
            (Icons.edit_rounded, 'Edit profile', const EditProfileScreen()),
            (Icons.help_outline_rounded, 'Help', const HelpCenterScreen()),
          ])
            SettingsTile(
              icon: icon,
              title: title,
              onTap: () => openPage(context, page),
            ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.me,
    required this.sports,
    required this.ratings,
    required this.sport,
    required this.streak,
    required this.onSport,
  });
  final Map<String, dynamic> me;
  final List<String> sports;
  final Map<String, double> ratings;
  final String? sport;
  final int streak;
  final ValueChanged<String> onSport;

  @override
  Widget build(BuildContext context) {
    final name = (me['displayName'] ?? 'Player').toString();
    final rating = ratings[sport] ?? 0;
    int number(String key) => (me[key] as num?)?.toInt() ?? 0;
    final xp = number('xp');
    final goal = number('nextLevelXp') > 0 ? number('nextLevelXp') : 500;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Avatar(
              name: name,
              size: 64,
              photoUrl: (me['photoUrl'] ?? '').toString(),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: display(20),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    (me['city'] ?? '').toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        // My number, with the ball of the sport it belongs to.
        Stack(
          clipBehavior: Clip.none,
          children: [
            if (sport != null)
              PositionedDirectional(
                end: -60,
                top: -6,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 320),
                  child: Ball(
                    key: ValueKey(sport),
                    sport: sport!,
                    size: 196,
                    touch: true,
                  ),
                ),
              ),
            SizedBox(
              height: 184,
              width: double.infinity,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TweenAnimationBuilder(
                    tween: Tween(begin: 0.0, end: rating),
                    duration: const Duration(milliseconds: 900),
                    curve: Curves.easeOutCubic,
                    builder: (_, value, _) => Text(
                      rating <= 0 ? '-' : value.toStringAsFixed(1),
                      textScaler: TextScaler.noScaling,
                      style: digits(126),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    sport == null
                        ? levelName(rating)
                        : '$sport · ${levelName(rating)}',
                    style: display(15.5),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (sports.length > 1) ...[
          const SizedBox(height: 12),
          EdgeStrip(
            height: 44,
            children: [
              for (final value in sports)
                SportChip(
                  label: value,
                  selected: value == sport,
                  onTap: () => onSport(value),
                ),
            ],
          ),
        ],
        const SizedBox(height: 22),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 18),
          decoration: BoxDecoration(
            border: Border.symmetric(
              horizontal: BorderSide(color: AppColors.line),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (value, label) in [
                ('${number('matches')}', 'Games'),
                ('${number('winRate')}%', 'Won'),
                ('$streak', streak == 1 ? 'Week in a row' : 'Weeks in a row'),
                ('${number('reliability')}%', 'Shows up'),
              ])
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(child: Text(value, style: digits(34))),
                      const SizedBox(height: 4),
                      Text(
                        label,
                        maxLines: 2,
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: 12.5,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        InkWell(
          onTap: () => openPage(context, const LevelDetailScreen()),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Level ${number('level')}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    '${formatThousands(xp)} / ${formatThousands(goal)} XP',
                    textDirection: TextDirection.ltr,
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TweenAnimationBuilder(
                tween: Tween(
                  begin: 0.0,
                  end: (xp / goal).clamp(0, 1).toDouble(),
                ),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (_, value, _) => LinearProgressIndicator(
                  minHeight: 5,
                  value: value,
                  color: AppColors.ink,
                  backgroundColor: AppColors.raised,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// How the rating moved with each confirmed result, oldest to newest.
class _RatingChart extends StatelessWidget {
  const _RatingChart({required this.now, required this.games});
  final double now;
  final List<OpenMatch> games;

  @override
  Widget build(BuildContext context) {
    final changes = [for (final game in games) ?game.ratingChanges[myId]];
    final points = <double>[now];
    for (final change in changes.reversed) {
      points.insert(0, points.first - change);
    }
    return CardBox(
      child: changes.isEmpty
          ? Text(
              'Play a ranked game and confirm the score. Your rating will move here.',
              style: TextStyle(color: AppColors.muted),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(now.toStringAsFixed(2), style: display(25)),
                    const SizedBox(width: 10),
                    Tag(
                      '${changes.last >= 0 ? '+' : ''}${changes.last.toStringAsFixed(2)}',
                      color: changes.last >= 0
                          ? AppColors.green
                          : AppColors.muted,
                    ),
                    const SizedBox(width: 8),
                    Text('last game', style: TextStyle(color: AppColors.muted)),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 84,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _LinePainter(
                      points,
                      AppColors.violet,
                      AppColors.surface,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _LinePainter extends CustomPainter {
  const _LinePainter(this.points, this.color, this.surface);
  final List<double> points;
  final Color color;
  final Color surface;

  @override
  void paint(Canvas canvas, Size size) {
    final low = points.reduce((a, b) => a < b ? a : b) - .05;
    final high = points.reduce((a, b) => a > b ? a : b) + .05;
    Offset at(int i) => Offset(
      8 + (size.width - 16) * i / (points.length - 1),
      size.height - 8 - (size.height - 16) * (points[i] - low) / (high - low),
    );
    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(at(i).dx, at(i).dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas
      ..drawCircle(at(points.length - 1), 7, Paint()..color = surface)
      ..drawCircle(at(points.length - 1), 5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.points != points || old.color != color;
}

/// The three strongest players by experience.
class TopPlayers extends StatelessWidget {
  const TopPlayers({super.key});

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: CatalogService.instance.topPlayers(),
    builder: (context, snapshot) {
      final players = [
        for (final doc in snapshot.data?.docs ?? const [])
          if (isLeaderboardProfileEligible(doc.data())) doc,
      ].take(5).toList();
      if (players.isEmpty) {
        return CardBox(
          child: Text(
            'Play games to enter the ranking.',
            style: TextStyle(color: AppColors.muted),
          ),
        );
      }
      return CardBox(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          children: [
            for (var i = 0; i < players.length; i++)
              ListTile(
                onTap: () => PlayerSheet.show(
                  context,
                  players[i].id,
                  (players[i].data()['displayName'] ?? 'Player').toString(),
                ),
                leading: SizedBox(
                  width: 78,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 26,
                        child: Text('${i + 1}', style: digits(24)),
                      ),
                      Avatar(
                        name: (players[i].data()['displayName'] ?? '')
                            .toString(),
                        size: 40,
                        photoUrl: (players[i].data()['photoUrl'] ?? '')
                            .toString(),
                      ),
                    ],
                  ),
                ),
                title: Text(
                  (players[i].data()['displayName'] ?? 'Player').toString(),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'Level ${players[i].data()['level'] ?? 1}',
                  style: TextStyle(color: AppColors.muted),
                ),
                trailing: Text(
                  '${formatThousands((players[i].data()['xp'] as num?)?.toInt() ?? 0)} XP',
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
          ],
        ),
      );
    },
  );
}
