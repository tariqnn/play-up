import 'package:cloud_firestore/cloud_firestore.dart';

import 'catalog.dart';
import 'design_system.dart';
import 'game_screen.dart';
import 'games.dart';
import 'games_domain.dart';
import 'home.dart';
import 'kit.dart';
import 'leaderboard_domain.dart';
import 'main.dart';
import 'more_screens.dart';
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
                const LanguageButton(onDark: false),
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
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: PastGameTile(game: game),
              ),
          ],
          const SizedBox(height: 14),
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
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: AppColors.nightGradient,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Stack(
        children: [
          const PositionedDirectional(
            end: -40,
            top: -20,
            child: Opacity(opacity: .28, child: PlayUpMark(size: 220)),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Avatar(
                      name: name,
                      size: 74,
                      photoUrl: (me['photoUrl'] ?? '').toString(),
                      ring: Colors.white,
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
                            style: display(21, color: Colors.white),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            (me['city'] ?? '').toString(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Color(0xFFCBD2EE)),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      children: [
                        Text(
                          rating <= 0 ? '-' : rating.toStringAsFixed(1),
                          style: display(
                            38,
                            color: AppColors.lime,
                            weight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          levelName(rating),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                if (sports.length > 1) ...[
                  const SizedBox(height: 16),
                  EdgeStrip(
                    height: 44,
                    children: [
                      for (final value in sports)
                        SportChip(
                          label: value,
                          icon: sportIcon(value),
                          dark: true,
                          selected: value == sport,
                          onTap: () => onSport(value),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  children: [
                    for (final (value, label) in [
                      ('${number('matches')}', 'Games'),
                      ('${number('winRate')}%', 'Won'),
                      (
                        '$streak',
                        streak == 1 ? 'Week in a row' : 'Weeks in a row',
                      ),
                      ('${number('reliability')}%', 'Shows up'),
                    ])
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              value,
                              style: display(19, color: Colors.white),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              label,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              style: const TextStyle(
                                color: Color(0xFFCBD2EE),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                InkWell(
                  onTap: () => openPage(context, const LevelDetailScreen()),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Level ${number('level')}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Text(
                            '${formatThousands(xp)} / ${formatThousands(goal)} XP',
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                              color: Color(0xFFCBD2EE),
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: LinearProgressIndicator(
                          minHeight: 8,
                          value: (xp / goal).clamp(0, 1).toDouble(),
                          color: AppColors.lime,
                          backgroundColor: Colors.white.withValues(alpha: .16),
                        ),
                      ),
                    ],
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
                        child: Text('${i + 1}', style: display(16)),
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
