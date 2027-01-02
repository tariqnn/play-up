import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/cupertino.dart' hide Text;
import 'ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import 'catalog.dart';
import 'design_system.dart';
import 'location_service.dart';
import 'main.dart';
import 'ratings.dart';

// ---------------------------------------------------------------------------
// Shared data
// ---------------------------------------------------------------------------

class SportOption {
  const SportOption(this.label, this.icon);
  final String label;
  final IconData icon;
}

const kSportOptions = <SportOption>[
  SportOption('Basketball', Icons.sports_basketball),
  SportOption('3x3 Basketball', CupertinoIcons.person_3_fill),
  SportOption('Padel', Icons.sports_tennis),
  SportOption('Volleyball', Icons.sports_volleyball),
  SportOption('Football', Icons.sports_soccer),
  SportOption('Tennis', CupertinoIcons.circle_grid_hex),
  SportOption('Cycling', Icons.directions_bike_rounded),
  SportOption('Running', Icons.directions_run_rounded),
  SportOption('Other', CupertinoIcons.sportscourt),
];

const kSkillLevels = <String>[
  'Beginner',
  'Casual',
  'Intermediate',
  'Advanced',
  'Competitive',
];

/// A tappable pill used across the setup and filter flows.
class SelectablePill extends StatelessWidget {
  const SelectablePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(courtRadius),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: selected ? AppColors.purple : scheme.surface,
            borderRadius: BorderRadius.circular(courtRadius),
            border: Border.all(
              color: selected ? AppColors.purple : scheme.outlineVariant,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 16,
                  color: selected ? Colors.white : scheme.onSurface,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : scheme.onSurface,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Player setup: sports selection -> skill level -> complete
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// Gamification: leaderboard, achievements, level detail
// ---------------------------------------------------------------------------

class Achievement {
  const Achievement(
    this.id,
    this.title,
    this.description,
    this.icon,
    this.color,
    this.progress,
    this.goal,
  );
  final String id;
  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final int progress;
  final int goal;
}

List<Achievement> buildAchievements({
  required Map<String, dynamic> profile,
  required List<QueryDocumentSnapshot<Map<String, dynamic>>> bookings,
  required List<QueryDocumentSnapshot<Map<String, dynamic>>> matches,
  required List<QueryDocumentSnapshot<Map<String, dynamic>>> definitions,
}) {
  final uid = FirebaseAuth.instance.currentUser?.uid;
  final bookingRows = bookings.map((doc) => doc.data()).toList();
  final matchRows = matches.map((doc) => doc.data()).toList();
  final validBookings = bookingRows
      .where((row) => row['status']?.toString() != 'cancelled')
      .toList();
  final completedMatches = matchRows
      .where(
        (row) => const {
          'completed',
          'finished',
        }.contains(row['status']?.toString().toLowerCase()),
      )
      .length;
  final rating = (profile['rating'] as num?)?.toDouble() ?? 0;
  final tournamentWins =
      (profile['tournamentWins'] as num?)?.toInt() ??
      (profile['tournamentsWon'] as num?)?.toInt() ??
      0;
  final hostedMatches = matchRows.where((row) => row['hostId'] == uid).length;
  final loyalty = <String, int>{};
  for (final booking in validBookings) {
    final academyId = booking['academyId']?.toString() ?? '';
    if (academyId.isNotEmpty) {
      loyalty[academyId] = (loyalty[academyId] ?? 0) + 1;
    }
  }
  final noCancellationStreak = _noCancellationStreak(bookingRows);
  final weekendStreak = _weekendStreak(validBookings);
  final progressByMetric = <String, int>{
    'bookings': validBookings.length,
    'matchesPlayed': completedMatches,
    'rating5': rating >= 5 ? 1 : 0,
    'weekendStreak': weekendStreak,
    'noCancellationStreak': noCancellationStreak,
    'tournamentWins': tournamentWins,
    'matchesHosted': hostedMatches,
    'academyLoyalty': loyalty.values.fold<int>(0, math.max),
  };
  final fallback = [
    Achievement(
      'first-booking',
      'First Booking',
      'Book your first court',
      CupertinoIcons.calendar,
      AppColors.green,
      validBookings.length,
      1,
    ),
    Achievement(
      'matches-10',
      '10 Matches Played',
      'Play 10 matches',
      CupertinoIcons.sportscourt,
      AppColors.purple,
      completedMatches,
      10,
    ),
    Achievement(
      'five-star',
      '5-Star Player',
      'Earn a 5-star rating',
      CupertinoIcons.star_fill,
      AppColors.gold,
      rating >= 5 ? 1 : 0,
      1,
    ),
    Achievement(
      'weekend-warrior',
      'Weekend Warrior',
      'Play 3 weekends in a row',
      CupertinoIcons.flame_fill,
      Color(0xFFFF7A45),
      weekendStreak,
      3,
    ),
    Achievement(
      'reliable-player',
      'No Cancellation Streak',
      '10 games with no cancels',
      CupertinoIcons.shield_lefthalf_fill,
      Color(0xFF3B82F6),
      noCancellationStreak,
      10,
    ),
    Achievement(
      '3x3-champion',
      '3x3 Champion',
      'Win a 3x3 tournament',
      CupertinoIcons.rosette,
      Color(0xFFEC4899),
      tournamentWins,
      1,
    ),
    Achievement(
      'team-captain',
      'Team Captain',
      'Host 5 matches',
      CupertinoIcons.person_2_fill,
      AppColors.purple,
      hostedMatches,
      5,
    ),
    Achievement(
      'academy-loyal',
      'Academy Loyal',
      'Book same academy 8 times',
      CupertinoIcons.building_2_fill,
      AppColors.green,
      progressByMetric['academyLoyalty']!,
      8,
    ),
  ];
  final activeDefinitions = definitions
      .where((doc) => doc.data()['active'] != false)
      .toList();
  if (activeDefinitions.isEmpty) return fallback;
  return activeDefinitions.map((doc) {
    final data = doc.data();
    final metric = data['metric']?.toString() ?? 'bookings';
    final color = switch (data['color']?.toString()) {
      'gold' => AppColors.gold,
      'green' => AppColors.green,
      'blue' => const Color(0xFF3B82F6),
      'orange' => const Color(0xFFFF7A45),
      'pink' => const Color(0xFFEC4899),
      _ => AppColors.purple,
    };
    final icon = switch (metric) {
      'bookings' => CupertinoIcons.calendar,
      'matchesPlayed' => CupertinoIcons.sportscourt,
      'rating5' => CupertinoIcons.star_fill,
      'weekendStreak' => CupertinoIcons.flame_fill,
      'noCancellationStreak' => CupertinoIcons.shield_lefthalf_fill,
      'tournamentWins' => CupertinoIcons.rosette,
      'matchesHosted' => CupertinoIcons.person_2_fill,
      'academyLoyalty' => CupertinoIcons.building_2_fill,
      _ => CupertinoIcons.checkmark_seal_fill,
    };
    return Achievement(
      doc.id,
      (data['title'] ?? 'Achievement').toString(),
      (data['description'] ?? 'Keep playing to unlock this achievement.')
          .toString(),
      icon,
      color,
      progressByMetric[metric] ?? 0,
      math.max(1, (data['goal'] as num?)?.toInt() ?? 1),
    );
  }).toList();
}

DateTime? _achievementDate(Map<String, dynamic> row) {
  for (final key in const ['startUtc', 'completedAt', 'createdAt']) {
    final value = row[key];
    if (value is Timestamp) return value.toDate().toLocal();
  }
  return null;
}

int _noCancellationStreak(List<Map<String, dynamic>> bookings) {
  final sorted = [...bookings]
    ..sort(
      (a, b) => (_achievementDate(b) ?? DateTime(1970)).compareTo(
        _achievementDate(a) ?? DateTime(1970),
      ),
    );
  var streak = 0;
  for (final booking in sorted) {
    if (booking['status']?.toString() == 'cancelled') break;
    streak++;
  }
  return streak;
}

int _weekendStreak(List<Map<String, dynamic>> bookings) {
  final weekends =
      bookings
          .map(_achievementDate)
          .whereType<DateTime>()
          .where((date) => date.weekday >= DateTime.friday)
          .map((date) {
            final monday = date.subtract(Duration(days: date.weekday - 1));
            return DateTime(monday.year, monday.month, monday.day);
          })
          .toSet()
          .toList()
        ..sort();
  var best = 0;
  var current = 0;
  DateTime? previous;
  for (final week in weekends) {
    current = previous != null && week.difference(previous).inDays == 7
        ? current + 1
        : 1;
    best = math.max(best, current);
    previous = week;
  }
  return best;
}

class UserAchievementsBuilder extends StatelessWidget {
  const UserAchievementsBuilder({super.key, required this.builder});
  final Widget Function(BuildContext, List<Achievement>) builder;

  @override
  Widget build(BuildContext context) => StreamBuilder<Map<String, dynamic>>(
    stream: AppRepository.instance.currentUserDoc(),
    builder: (context, profile) =>
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: AppRepository.instance.myBookings(),
          builder: (context, bookings) =>
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: AppRepository.instance.myMatches(),
                builder: (context, matches) =>
                    StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: CatalogService.instance.raw('achievements'),
                      builder: (context, definitions) {
                        if (!profile.hasData ||
                            !bookings.hasData ||
                            !matches.hasData ||
                            !definitions.hasData) {
                          return const Center(
                            child: CupertinoActivityIndicator(),
                          );
                        }
                        return builder(
                          context,
                          buildAchievements(
                            profile: profile.data!,
                            bookings: bookings.data!.docs,
                            matches: matches.data!.docs,
                            definitions: definitions.data!.docs,
                          ),
                        );
                      },
                    ),
              ),
        ),
  );
}

class AchievementsScreen extends StatelessWidget {
  const AchievementsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppScrollPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageTopBar(
              title: 'Achievements',
              onBack: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 16),
            UserAchievementsBuilder(
              builder: (context, achievements) {
                final unlocked = achievements
                    .where((a) => a.progress >= a.goal)
                    .length;
                return Column(
                  children: [
                    CardBox(
                      color: AppColors.panel,
                      borderColor: AppColors.panel,
                      child: Row(
                        children: [
                          const Icon(
                            CupertinoIcons.rosette,
                            color: Colors.white,
                            size: 34,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$unlocked of ${achievements.length} unlocked',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                ProgressBar(
                                  value: achievements.isEmpty
                                      ? 0
                                      : unlocked / achievements.length,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    for (final a in achievements)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _AchievementCard(achievement: a),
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
}

class _AchievementCard extends StatelessWidget {
  const _AchievementCard({required this.achievement});

  final Achievement achievement;

  @override
  Widget build(BuildContext context) {
    final done = achievement.progress >= achievement.goal;
    return CardBox(
      child: Row(
        children: [
          AchievementBadge(icon: achievement.icon, color: achievement.color),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        achievement.title,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (done)
                      Icon(
                        CupertinoIcons.checkmark_seal_fill,
                        color: AppColors.green,
                        size: 20,
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  achievement.description,
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                const SizedBox(height: 8),
                ProgressBar(
                  value: achievement.progress / achievement.goal,
                  dark: false,
                ),
                const SizedBox(height: 4),
                Text(
                  '${achievement.progress}/${achievement.goal}',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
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

class LevelDetailScreen extends StatelessWidget {
  const LevelDetailScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppScrollPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageTopBar(
              title: 'Level & Rank',
              onBack: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 16),
            StreamBuilder<Map<String, dynamic>>(
              stream: AppRepository.instance.currentUserDoc(),
              builder: (context, snapshot) {
                final data = snapshot.data ?? const {};
                final level = (data['level'] as num?)?.toInt() ?? 1;
                final xp = (data['xp'] as num?)?.toInt() ?? 0;
                final nextXp =
                    (data['nextLevelXp'] as num?)?.toInt() ??
                    ((level + 1) * 500);
                final rank = (data['rankTitle'] ?? 'Rookie').toString();
                final sports = List<String>.from(
                  data['sports'] as List? ?? const [],
                );
                final sportRanks = Map<String, dynamic>.from(
                  data['sportRanks'] as Map? ?? const {},
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CardBox(
                      color: AppColors.panel,
                      borderColor: AppColors.panel,
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              LevelBadge(text: '$level', size: 62),
                              const SizedBox(width: 14),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    rank,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 18,
                                    ),
                                  ),
                                  Text(
                                    'Level $level',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          ProgressBar(
                            value: nextXp <= 0 ? 0 : (xp / nextXp).clamp(0, 1),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${formatThousands(xp)} XP • ${formatThousands((nextXp - xp).clamp(0, nextXp))} to next level',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    const Text(
                      'Your sports',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (sports.isEmpty)
                      const CardBox(
                        child: Text(
                          'Choose sports in your profile to start building sport-specific ranks.',
                        ),
                      )
                    else
                      for (final sport in sports)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: CardBox(
                            child: Row(
                              children: [
                                Icon(
                                  CupertinoIcons.rosette,
                                  color: AppColors.purple,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    sport,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                Text(
                                  sportRanks[sport]?.toString() ?? 'Unranked',
                                  style: TextStyle(
                                    color: AppColors.muted,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                  ],
                );
              },
            ),
            const SizedBox(height: 22),
            const Text(
              'XP history',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: AppRepository.instance.pointsLedger(),
              builder: (context, snapshot) {
                final rows = snapshot.data?.docs ?? const [];
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (rows.isEmpty) {
                  return const CardBox(
                    child: Text('XP activity will appear after you play.'),
                  );
                }
                return Column(
                  children: [
                    for (final row in rows)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: CardBox(
                          child: Row(
                            children: [
                              Icon(
                                CupertinoIcons.bolt_fill,
                                color: AppColors.gold,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  row.data()['description']?.toString() ??
                                      'Activity',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              Text(
                                '${(row.data()['delta'] as num?)?.toInt() ?? 0} XP',
                                style: TextStyle(
                                  color: AppColors.green,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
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
}

// ---------------------------------------------------------------------------
// Academies
// ---------------------------------------------------------------------------

class Academy {
  const Academy({
    this.id = '',
    required this.name,
    required this.sports,
    required this.rating,
    required this.featured,
    required this.gradient,
    required this.icon,
    this.imageUrl = '',
    this.imageUrls = const [],
    this.latitude,
    this.longitude,
    this.address = '',
    this.phone = '',
    this.email = '',
    this.description = '',
    this.trainingPackages = const [],
    this.packages = const [],
    this.google,
  });

  final String id;
  final String name;
  final String sports;
  final String rating;
  final bool featured;
  final List<Color> gradient;
  final IconData icon;
  final String imageUrl;
  final List<String> imageUrls;
  final double? latitude;
  final double? longitude;
  final String address;
  final String phone;
  final String email;
  final String description;
  final List<String> trainingPackages;
  final List<AcademyPackage> packages;
  final GoogleRating? google;

  double? distanceKmFrom(AppLocation? location) {
    if (location == null || latitude == null || longitude == null) return null;
    const earthRadiusKm = 6371.0;
    final dLat = (latitude! - location.latitude) * math.pi / 180;
    final dLon = (longitude! - location.longitude) * math.pi / 180;
    final a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(location.latitude * math.pi / 180) *
            math.cos(latitude! * math.pi / 180) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return earthRadiusKm * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  String distanceFrom(AppLocation? location) {
    final km = distanceKmFrom(location);
    if (km == null) return address.isEmpty ? 'Location unavailable' : address;
    return km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(1)} km';
  }
}

class AcademiesListScreen extends StatefulWidget {
  final String? initialSport;
  const AcademiesListScreen({super.key, this.initialSport});

  @override
  State<AcademiesListScreen> createState() => _AcademiesListScreenState();
}

class _AcademiesListScreenState extends State<AcademiesListScreen> {
  late final TextEditingController _search;

  @override
  void initState() {
    super.initState();
    _search = TextEditingController(text: widget.initialSport ?? '');
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppScrollPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageTopBar(
              title: 'Academies',
              onBack: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 16),
            SearchBox(controller: _search, onChanged: (_) => setState(() {})),
            const SizedBox(height: 16),
            StreamBuilder<List<Academy>>(
              stream: CatalogService.instance.academies(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final query = _search.text.trim().toLowerCase();
                final list =
                    (snapshot.data ?? const <Academy>[])
                        .where(
                          (academy) =>
                              query.isEmpty ||
                              academy.name.toLowerCase().contains(query) ||
                              academy.sports.toLowerCase().contains(query) ||
                              academy.address.toLowerCase().contains(query),
                        )
                        .toList()
                      ..sort((a, b) => a.name.compareTo(b.name));
                if (list.isEmpty) {
                  return const CardBox(
                    child: Text('No academies match this search.'),
                  );
                }
                return Column(
                  children: [
                    for (final academy in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: _AcademyCard(academy: academy),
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
}

class _AcademyCard extends StatelessWidget {
  const _AcademyCard({required this.academy});

  final Academy academy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget image = academy.imageUrl.startsWith('asset:')
        ? Image.asset(
            academy.imageUrl.substring(6),
            fit: BoxFit.cover,
            width: double.infinity,
            height: 168,
            errorBuilder: (_, _, _) => _academyImageFallback(academy),
          )
        : academy.imageUrl.isNotEmpty
        ? CachedNetworkImage(
            imageUrl: academy.imageUrl,
            fit: BoxFit.cover,
            width: double.infinity,
            height: 168,
            errorWidget: (_, _, _) => _academyImageFallback(academy),
          )
        : _academyImageFallback(academy);

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(courtRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(courtRadius),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => AcademyProfileScreen(academy: academy),
          ),
        ),
        child: CardBox(
          padding: EdgeInsets.zero,
          radius: 22,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(22),
                ),
                child: SizedBox(
                  height: 168,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      image,
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Color(0xD9000000)],
                            stops: [0.3, 1],
                          ),
                        ),
                      ),
                      if (academy.featured)
                        Positioned(
                          top: 12,
                          left: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.gold,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text(
                              'FEATURED',
                              style: TextStyle(
                                color: AppColors.dark,
                                fontWeight: FontWeight.w800,
                                fontSize: 10,
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        left: 15,
                        right: 15,
                        bottom: 13,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _cleanAcademyCopy(academy.name),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 19,
                                height: 1.1,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              _cleanAcademyCopy(academy.sports),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(15, 12, 15, 14),
                child: Row(
                  children: [
                    if (_academyRatingIsValid(academy.rating)) ...[
                      Icon(
                        CupertinoIcons.star_fill,
                        color: AppColors.gold,
                        size: 15,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _cleanAcademyRating(academy.rating),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(width: 14),
                    ],
                    if (academy.google case final google?) ...[
                      Text(
                        'Google ${google.label}',
                        style: TextStyle(
                          color: AppColors.muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 14),
                    ],
                    Icon(
                      CupertinoIcons.location_solid,
                      color: AppColors.muted,
                      size: 14,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        _cleanAcademyCopy(
                          academy.distanceFrom(
                            LocationService.instance.current.value,
                          ),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    Icon(
                      CupertinoIcons.arrow_up_right,
                      color: theme.colorScheme.primary,
                      size: 18,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _academyImageFallback(Academy academy) => DecoratedBox(
  decoration: BoxDecoration(gradient: LinearGradient(colors: academy.gradient)),
  child: Center(
    child: Icon(
      academy.icon,
      color: Colors.white.withValues(alpha: .7),
      size: 54,
    ),
  ),
);

Widget _academyImage(String source, IconData fallback, {required BoxFit fit}) {
  final image = source.startsWith('asset:')
      ? Image.asset(
          source.substring(6),
          fit: fit,
          errorBuilder: (_, _, _) =>
              Icon(fallback, color: Colors.white54, size: 64),
        )
      : CachedNetworkImage(
          imageUrl: source,
          fit: fit,
          errorWidget: (_, _, _) =>
              Icon(fallback, color: Colors.white54, size: 64),
        );
  return SizedBox.expand(child: image);
}

String _cleanAcademyCopy(String value) => value
    .replaceAll('\u00e2\u20ac\u00a2', '\u2022')
    .replaceAll('\u00e2\u20ac\u201c', '\u2013')
    .replaceAll('\u00e2\u20ac\u201d', '\u2014')
    .replaceAll('\u00e2\u20ac\u2122', '\u2019')
    .replaceAll('\u00e2\u20ac\u02dc', '\u2018')
    .replaceAll('\u00e2\u20ac\u0153', '\u201c')
    .replaceAll('\u00e2\u20ac\u009d', '\u201d')
    .replaceAll('\u00e2\u2020\u2019', '\u2192')
    .replaceAll('\u00e2\u2020\u2014', '\u2197')
    .replaceAll('\u00c3\u201a\u00c2\u00a0', ' ')
    .replaceAll('\u00c2\u00a0', ' ')
    .replaceAll('\u00c2\u00b7', '\u00b7')
    .replaceAll('\u00ef\u00bf\u00bd', '')
    .replaceAll('\uFFFD', '')
    .replaceAll(RegExp(r'[\u200B-\u200D\uFEFF]'), '')
    .replaceAll(RegExp(r'\s+([,.!?;:])'), r'$1')
    .replaceAll(RegExp(r'[\[\]]'), '')
    .replaceAll('?', '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

bool _academyRatingIsValid(String value) =>
    RegExp(r'^\d(?:\.\d)?(?:\s*\(\d+\))?$').hasMatch(_cleanAcademyCopy(value));

String _cleanAcademyRating(String value) =>
    _academyRatingIsValid(value) ? _cleanAcademyCopy(value) : 'New';

class AcademyProfileScreen extends StatefulWidget {
  const AcademyProfileScreen({super.key, required this.academy});

  final Academy academy;

  @override
  State<AcademyProfileScreen> createState() => _AcademyProfileScreenState();
}

class _AcademyProfileScreenState extends State<AcademyProfileScreen> {
  bool _following = false;
  bool _courtsExpanded = false;
  bool _eventsExpanded = false;
  late final PageController _packageController;
  late final PageController _heroController;
  int _activePackagePage = 0;
  int _activeHeroPage = 0;

  @override
  void initState() {
    super.initState();
    _packageController = PageController(viewportFraction: .88);
    _heroController = PageController();
  }

  @override
  void dispose() {
    _packageController.dispose();
    _heroController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final academy = widget.academy;
    final heroImages = <String>{
      if (academy.imageUrl.trim().isNotEmpty) academy.imageUrl.trim(),
      ...academy.imageUrls
          .map((image) => image.trim())
          .where((image) => image.isNotEmpty),
    }.toList();
    return Theme(
      data: playUpTheme(Brightness.light),
      child: Scaffold(
        body: SafeArea(
          top: true,
          bottom: false,
          child: AppScrollPage(
            topPadding: 0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(
                  children: [
                    Container(
                      height: 276,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: academy.gradient,
                        ),
                        borderRadius: const BorderRadius.vertical(
                          bottom: Radius.circular(28),
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          bottom: Radius.circular(28),
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (heroImages.isNotEmpty)
                              PageView.builder(
                                controller: _heroController,
                                itemCount: heroImages.length,
                                onPageChanged: (index) =>
                                    setState(() => _activeHeroPage = index),
                                itemBuilder: (context, index) => _academyImage(
                                  heroImages[index],
                                  academy.icon,
                                  fit: BoxFit.cover,
                                ),
                              )
                            else
                              Center(
                                child: Icon(
                                  academy.icon,
                                  color: Colors.white54,
                                  size: 72,
                                ),
                              ),
                            const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Colors.transparent,
                                    Color(0x66000000),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      top: 8,
                      left: 10,
                      child: SafeArea(
                        child: CircleIconButton(
                          icon: CupertinoIcons.arrow_left,
                          dark: true,
                          onTap: () => Navigator.of(context).pop(),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 18,
                      right: 18,
                      bottom: 16,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                CupertinoIcons.checkmark_seal_fill,
                                color: Color(0xFFFFFFFF),
                                size: 15,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                academy.featured
                                    ? 'FEATURED ACADEMY'
                                    : 'SPORTS ACADEMY',
                                style: const TextStyle(
                                  color: Color(0xFFB4B4B4),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.1,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 7),
                          Text(
                            _cleanAcademyCopy(academy.name),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              height: 1.05,
                              fontWeight: FontWeight.w800,
                              shadows: [
                                Shadow(color: Colors.black54, blurRadius: 8),
                              ],
                            ),
                          ),
                          if (academy.address.isNotEmpty) ...[
                            const SizedBox(height: 5),
                            Text(
                              _cleanAcademyCopy(academy.address),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Positioned(
                      top: 8,
                      right: 10,
                      child: SafeArea(
                        child: CircleIconButton(
                          icon: _following
                              ? CupertinoIcons.heart_fill
                              : CupertinoIcons.heart,
                          dark: true,
                          onTap: () => setState(() => _following = !_following),
                        ),
                      ),
                    ),
                    if (heroImages.length > 1)
                      Positioned(
                        bottom: 9,
                        left: 0,
                        right: 0,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (
                              var index = 0;
                              index < heroImages.length;
                              index++
                            )
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 3,
                                ),
                                width: index == _activeHeroPage ? 18 : 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(
                                    alpha: index == _activeHeroPage ? .95 : .55,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    courtRadius,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 7,
                        children: [
                          if (_academyRatingIsValid(academy.rating))
                            _AcademyFactChip(
                              icon: CupertinoIcons.star_fill,
                              label: _cleanAcademyRating(academy.rating),
                              accent: AppColors.gold,
                            ),
                          if (academy.google case final google?)
                            GestureDetector(
                              onTap: () => openLink(context, google.url),
                              child: _AcademyFactChip(
                                icon: CupertinoIcons.star_fill,
                                label: 'Google ${google.label}',
                                accent: AppColors.gold,
                              ),
                            ),
                          _AcademyFactChip(
                            icon: CupertinoIcons.location_solid,
                            label: _cleanAcademyCopy(
                              academy.distanceFrom(
                                LocationService.instance.current.value,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      height: 48,
                      child: FilledButton(
                        onPressed: () =>
                            setState(() => _following = !_following),
                        style: FilledButton.styleFrom(
                          backgroundColor: _following
                              ? AppColors.line
                              : AppColors.purple,
                          foregroundColor: _following
                              ? AppColors.ink
                              : Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(courtRadius),
                          ),
                        ),
                        child: Text(
                          _following ? 'Following' : 'Follow',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
                if (academy.packages.isNotEmpty ||
                    academy.trainingPackages.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'TRAIN WITH PURPOSE',
                              style: TextStyle(
                                color: AppColors.green,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.05,
                              ),
                            ),
                            SizedBox(height: 3),
                            Text(
                              'Training programs',
                              style: TextStyle(
                                fontSize: 20,
                                height: 1.12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if ((academy.packages.isNotEmpty
                              ? academy.packages.length
                              : academy.trainingPackages.length) >
                          1)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            '${(_activePackagePage + 1).toString().padLeft(2, '0')} / '
                            '${(academy.packages.isNotEmpty ? academy.packages.length : academy.trainingPackages.length).toString().padLeft(2, '0')}',
                            style: TextStyle(
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  SizedBox(
                    height: 318,
                    child: PageView.builder(
                      controller: _packageController,
                      itemCount: academy.packages.isNotEmpty
                          ? academy.packages.length
                          : academy.trainingPackages.length,
                      onPageChanged: (index) =>
                          setState(() => _activePackagePage = index),
                      itemBuilder: (context, index) {
                        final isStructured = academy.packages.isNotEmpty;
                        final fallbackImage = _academyPackageImage(
                          academy,
                          programTitle: isStructured
                              ? academy.packages[index].title
                              : academy.trainingPackages[index],
                        );
                        final legacy = isStructured
                            ? null
                            : _LegacyAcademyProgram.parse(
                                academy.trainingPackages[index],
                              );
                        final package = isStructured
                            ? academy.packages[index]
                            : null;
                        final title = package?.title ?? legacy!.title;
                        final description =
                            package?.description ?? legacy!.description;
                        final price = package?.price ?? legacy!.price;
                        final duration = package?.duration ?? legacy!.duration;
                        final sport = package == null
                            ? legacy!.sport
                            : RegExp(
                                    r'\b(Basketball|Football|Soccer|Volleyball|Padel|Tennis|Running|Cycling)\b',
                                    caseSensitive: false,
                                  ).firstMatch(package.title)?.group(0) ??
                                  'Academy program';
                        final image = package?.imageUrl.isNotEmpty == true
                            ? package!.imageUrl
                            : fallbackImage;
                        final gallery = <String>{
                          ...(package?.imageUrls ?? const <String>[]),
                          if (package?.imageUrl.isNotEmpty == true)
                            package!.imageUrl
                          else
                            fallbackImage,
                          ...academy.imageUrls,
                        }.where((value) => value.trim().isNotEmpty).toList();
                        final packageCard = _PackageCardLayout(
                          title: _cleanAcademyCopy(title),
                          imageUrl: image,
                          description: _cleanAcademyCopy(description),
                          sport: sport,
                          price: _cleanAcademyCopy(price),
                          duration: _cleanAcademyCopy(duration),
                          age: package == null ? legacy!.age : '',
                        );
                        return Padding(
                          padding: const EdgeInsets.only(right: 10, bottom: 3),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(courtRadius),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => _AcademyProgramDetailsScreen(
                                  academy: academy,
                                  title: _cleanAcademyCopy(title),
                                  sport: sport,
                                  description: _cleanAcademyCopy(description),
                                  price: _cleanAcademyCopy(price),
                                  duration: _cleanAcademyCopy(duration),
                                  age: package == null ? legacy!.age : '',
                                  images: gallery,
                                ),
                              ),
                            ),
                            child: packageCard,
                          ),
                        );
                      },
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                const Text(
                  'About',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(
                  academy.description.isEmpty
                      ? 'Contact ${_cleanAcademyCopy(academy.name)} to learn about its courts, coaching, and current programs.'
                      : _cleanAcademyCopy(academy.description),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.muted, height: 1.4),
                ),
                if (academy.address.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    _cleanAcademyCopy(academy.address),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: PrimaryButton(
                        label: 'Contact us',
                        icon: CupertinoIcons.phone_fill,
                        onPressed: () => _contactAcademy(academy),
                      ),
                    ),
                    const SizedBox(width: 10),
                    if (academy.email.isNotEmpty)
                      Expanded(
                        child: SecondaryButton(
                          label: 'Email',
                          onPressed: () => launchUrl(
                            Uri(
                              scheme: 'mailto',
                              path: academy.email,
                              queryParameters: {'subject': 'PlayUp enquiry'},
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                StreamBuilder<List<Court>>(
                  stream: CatalogService.instance.courts(),
                  builder: (context, snapshot) {
                    final list = (snapshot.data ?? const <Court>[])
                        .where((court) => court.academyId == academy.id)
                        .toList();
                    return _AcademyExpandablePanel(
                      title: 'Courts and facilities',
                      subtitle:
                          snapshot.connectionState == ConnectionState.waiting
                          ? 'Finding academy courts…'
                          : '${list.length} ${list.length == 1 ? 'court' : 'courts'}',
                      icon: CupertinoIcons.sportscourt,
                      expanded: _courtsExpanded,
                      onToggle: () =>
                          setState(() => _courtsExpanded = !_courtsExpanded),
                      child: snapshot.connectionState == ConnectionState.waiting
                          ? const Padding(
                              padding: EdgeInsets.symmetric(vertical: 20),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          : snapshot.hasError
                          ? const _AcademyEmptyMessage(
                              text:
                                  'Courts could not load. Check your connection and try again.',
                            )
                          : list.isEmpty
                          ? const _AcademyEmptyMessage(
                              text:
                                  'No courts are listed for this academy yet.',
                            )
                          : Column(
                              children: [
                                for (
                                  var index = 0;
                                  index < list.length;
                                  index++
                                )
                                  _AcademyCourtRow(
                                    court: list[index],
                                    last: index == list.length - 1,
                                  ),
                              ],
                            ),
                    );
                  },
                ),
                const SizedBox(height: 8),
                StreamBuilder<List<EventItem>>(
                  stream: CatalogService.instance.events(),
                  builder: (context, snapshot) {
                    final list = (snapshot.data ?? const <EventItem>[])
                        .where((event) => event.academyId == academy.id)
                        .toList();
                    return _AcademyExpandablePanel(
                      title: 'Upcoming events',
                      subtitle:
                          snapshot.connectionState == ConnectionState.waiting
                          ? 'Checking the academy calendar…'
                          : '${list.length} ${list.length == 1 ? 'event' : 'events'}',
                      icon: CupertinoIcons.calendar,
                      expanded: _eventsExpanded,
                      onToggle: () =>
                          setState(() => _eventsExpanded = !_eventsExpanded),
                      child: snapshot.connectionState == ConnectionState.waiting
                          ? const Padding(
                              padding: EdgeInsets.symmetric(vertical: 20),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          : snapshot.hasError
                          ? const _AcademyEmptyMessage(
                              text:
                                  'Events could not load. Check your connection and try again.',
                            )
                          : list.isEmpty
                          ? const _AcademyEmptyMessage(
                              text: 'No upcoming events are listed.',
                            )
                          : Column(
                              children: [
                                for (
                                  var index = 0;
                                  index < list.length;
                                  index++
                                )
                                  Padding(
                                    padding: EdgeInsets.only(
                                      bottom: index == list.length - 1 ? 0 : 10,
                                    ),
                                    child: _EventCard(event: list[index]),
                                  ),
                              ],
                            ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _contactAcademy(Academy academy) async {
    if (academy.phone.isEmpty) {
      await showAdaptiveMessage(
        context,
        title: 'Contact unavailable',
        message: 'This academy has not published a phone number yet.',
      );
      return;
    }
    final launched = await launchUrl(Uri(scheme: 'tel', path: academy.phone));
    if (!launched && mounted) {
      await showAdaptiveMessage(
        context,
        title: 'Could not open phone',
        message: 'Call ${academy.phone} to contact ${academy.name}.',
      );
    }
  }
}

String _academyPackageImage(Academy academy, {String programTitle = ''}) {
  final sports =
      '${programTitle.toLowerCase()} ${academy.sports.toLowerCase()}';
  final isInfinity = academy.name.toLowerCase().contains('infinity');
  if (isInfinity) {
    if (sports.contains('volleyball')) {
      return 'asset:assets/images/infinity_sports/court_volleyball.jpeg';
    }
    if (sports.contains('padel') || sports.contains('tennis')) {
      return 'asset:assets/images/infinity_sports/court_padel.jpeg';
    }
    if (sports.contains('basketball') || sports.contains('3x3')) {
      return 'asset:assets/images/infinity_sports/court_basketball_ac.jpeg';
    }
    return academy.imageUrl.isNotEmpty
        ? academy.imageUrl
        : 'asset:assets/images/infinity_sports/court_3x3.jpeg';
  }
  if (sports.contains('basketball') || sports.contains('3x3')) {
    return 'asset:assets/images/sports/basketball_court_ball.png';
  }
  if (sports.contains('football') || sports.contains('soccer')) {
    return 'asset:assets/images/sports/football_court_ball.png';
  }
  if (sports.contains('volleyball')) {
    return 'asset:assets/images/sports/volleyball_court_ball.png';
  }
  if (sports.contains('padel') || sports.contains('tennis')) {
    return 'asset:assets/images/sports/tennis_court_ball.png';
  }
  if (sports.contains('cycling')) {
    return 'asset:assets/images/sports/cycling_group.jpg';
  }
  if (sports.contains('running')) {
    return 'asset:assets/images/sports/running_track.jpg';
  }
  return 'asset:assets/images/sports/basketball_court_ball.png';
}

class _AcademyProgramDetailsScreen extends StatefulWidget {
  const _AcademyProgramDetailsScreen({
    required this.academy,
    required this.title,
    required this.sport,
    required this.description,
    required this.price,
    required this.duration,
    required this.age,
    required this.images,
  });

  final Academy academy;
  final String title;
  final String sport;
  final String description;
  final String price;
  final String duration;
  final String age;
  final List<String> images;

  @override
  State<_AcademyProgramDetailsScreen> createState() =>
      _AcademyProgramDetailsScreenState();
}

class _AcademyProgramDetailsScreenState
    extends State<_AcademyProgramDetailsScreen> {
  late final PageController _controller;
  int _active = 0;

  @override
  void initState() {
    super.initState();
    _controller = PageController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _contact() async {
    final academy = widget.academy;
    if (academy.phone.isEmpty) {
      await showAdaptiveMessage(
        context,
        title: 'Contact unavailable',
        message: 'This academy has not published a phone number yet.',
      );
      return;
    }
    final launched = await launchUrl(Uri(scheme: 'tel', path: academy.phone));
    if (!launched && mounted) {
      await showAdaptiveMessage(
        context,
        title: 'Could not open phone',
        message: 'Call ${academy.phone} to ask about this program.',
      );
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: playUpTheme(Brightness.light),
    child: Scaffold(
      body: SafeArea(
        child: AppScrollPage(
          topPadding: 0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PageTopBar(
                title: 'Program details',
                onBack: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(courtRadius),
                child: SizedBox(
                  height: 250,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      PageView.builder(
                        controller: _controller,
                        itemCount: widget.images.isEmpty
                            ? 1
                            : widget.images.length,
                        onPageChanged: (value) =>
                            setState(() => _active = value),
                        itemBuilder: (context, index) => _academyImage(
                          widget.images.isEmpty
                              ? widget.academy.imageUrl
                              : widget.images[index],
                          widget.academy.icon,
                          fit: BoxFit.cover,
                        ),
                      ),
                      if (widget.images.length > 1)
                        Positioned(
                          bottom: 12,
                          left: 0,
                          right: 0,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              for (var i = 0; i < widget.images.length; i++)
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 3,
                                  ),
                                  width: _active == i ? 18 : 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(
                                      alpha: _active == i ? .95 : .55,
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      courtRadius,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                widget.sport.toUpperCase(),
                style: TextStyle(
                  color: AppColors.green,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .8,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                widget.title,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _cleanAcademyCopy(widget.academy.name),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              CardBox(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.description.isEmpty
                          ? 'Contact the academy for current schedule and availability.'
                          : widget.description,
                      style: const TextStyle(height: 1.45),
                    ),
                    if (widget.duration.isNotEmpty ||
                        widget.age.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (widget.duration.isNotEmpty)
                            _PackageDetailPill(
                              icon: CupertinoIcons.clock,
                              label: widget.duration,
                            ),
                          if (widget.age.isNotEmpty)
                            _PackageDetailPill(
                              icon: CupertinoIcons.person_2,
                              label: widget.age,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              CardBox(
                child: Row(
                  children: [
                    Icon(
                      CupertinoIcons.money_dollar_circle,
                      color: AppColors.green,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.price.isEmpty
                            ? 'Ask for current pricing'
                            : widget.price,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                        ),
                      ),
                    ),
                    Text(
                      'Program price',
                      style: TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              PrimaryButton(
                label: 'Contact to book',
                icon: CupertinoIcons.phone_fill,
                onPressed: _contact,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _LegacyAcademyProgram {
  const _LegacyAcademyProgram({
    required this.title,
    required this.sport,
    required this.description,
    required this.price,
    required this.duration,
    required this.age,
  });

  final String title;
  final String sport;
  final String description;
  final String price;
  final String duration;
  final String age;

  static _LegacyAcademyProgram parse(String raw) {
    final parts = raw
        .split(';')
        .map(_cleanAcademyCopy)
        .where((part) => part.isNotEmpty)
        .toList();
    var title = parts.isEmpty ? 'Training program' : parts.first;
    final details = parts.skip(1).toList();
    final titleColon = title.indexOf(':');
    if (titleColon > 0) {
      final colonDetails = title.substring(titleColon + 1).trim();
      if (RegExp(
        r'\b(?:ages?\s|sessions?\b|classes?\b|contact\s+for\s+|Monday\b|Tuesday\b|Wednesday\b|Thursday\b|Friday\b|Saturday\b|Sunday\b|\d+\s*(?:JOD|JD))',
        caseSensitive: false,
      ).hasMatch(colonDetails)) {
        title = title.substring(0, titleColon).trim();
        details.insert(0, colonDetails);
      }
    }
    final text = details.join(' · ');
    final ageMatch = RegExp(
      r'\bages?\s+[^;,.]+',
      caseSensitive: false,
    ).firstMatch(text);
    final age =
        ageMatch?.group(0) ??
        RegExp(
          r'\bU\d{1,2}\b',
          caseSensitive: false,
        ).firstMatch(title)?.group(0) ??
        '';
    final duration =
        RegExp(
          r'\b\d+\s+(?:sessions?|classes?)(?:\s+over\s+[^;,.]+)?',
          caseSensitive: false,
        ).firstMatch(text)?.group(0) ??
        '';
    final price =
        RegExp(
          r'\b(?:\d+(?:\.\d+)?\s*(?:JOD|JD)|contact\s+for\s+(?:current\s+)?price)\b',
          caseSensitive: false,
        ).firstMatch(text)?.group(0) ??
        '';
    final schedule = details.where(
      (part) => RegExp(
        r'\b(?:Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)\b',
        caseSensitive: false,
      ).hasMatch(part),
    );
    final description = schedule.isNotEmpty
        ? schedule.first
        : details.firstWhere(
            (part) => part != age && part != duration && part != price,
            orElse: () =>
                'Contact the academy for current schedule and availability.',
          );
    final sport =
        RegExp(
          r'\b(Basketball|Football|Soccer|Volleyball|Padel|Tennis|Running|Cycling)\b',
          caseSensitive: false,
        ).firstMatch(title)?.group(0) ??
        'Sports training';
    return _LegacyAcademyProgram(
      title: title,
      sport: sport,
      description: description,
      price: price,
      duration: duration,
      age: age,
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard({required this.event});

  final EventItem event;

  @override
  Widget build(BuildContext context) {
    return CardBox(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (event.imageUrl.isNotEmpty)
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(22),
              ),
              child: CachedNetworkImage(
                imageUrl: event.imageUrl,
                width: double.infinity,
                height: 150,
                fit: BoxFit.cover,
                alignment: const Alignment(0, -0.12),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(CupertinoIcons.rosette, color: AppColors.purple, size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        event.title,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      if (event.date.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          event.date,
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                      if (event.location.isNotEmpty)
                        Text(
                          event.location,
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                          ),
                        ),
                      if (event.description.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          event.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                      if (event.prize.isNotEmpty)
                        Text(
                          event.prize,
                          style: TextStyle(
                            color: AppColors.green,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: AppColors.muted),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PackageCardLayout extends StatelessWidget {
  const _PackageCardLayout({
    required this.title,
    required this.imageUrl,
    required this.description,
    required this.sport,
    this.price = '',
    this.duration = '',
    this.age = '',
  });

  final String title;
  final String imageUrl;
  final String description;
  final String sport;
  final String price;
  final String duration;
  final String age;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CardBox(
      padding: EdgeInsets.zero,
      radius: 20,
      child: SizedBox(
        height: 318,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              child: SizedBox(
                width: double.infinity,
                height: 154,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [AppColors.dark, AppColors.dark2],
                        ),
                      ),
                      child: Center(
                        child: Icon(
                          CupertinoIcons.sportscourt,
                          size: 42,
                          color: Colors.white54,
                        ),
                      ),
                    ),
                    if (imageUrl.startsWith('asset:'))
                      Image.asset(
                        imageUrl.substring(6),
                        fit: BoxFit.cover,
                        alignment: const Alignment(0, 0.12),
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      )
                    else if (imageUrl.isNotEmpty)
                      CachedNetworkImage(
                        imageUrl: imageUrl,
                        fit: BoxFit.cover,
                        alignment: const Alignment(0, 0.12),
                        errorWidget: (_, _, _) => const SizedBox.shrink(),
                      ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Color(0xCC000000)],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 10,
                      right: 8,
                      bottom: 11,
                      child: Text(
                        sport.toUpperCase(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          height: 1.15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: .55,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          CupertinoIcons.sparkles,
                          color: theme.colorScheme.primary,
                          size: 14,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'TRAINING PROGRAM',
                          style: TextStyle(
                            color: theme.colorScheme.primary,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: .65,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        height: 1.15,
                      ),
                    ),
                    if (description.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 11,
                          height: 1.3,
                        ),
                      ),
                    ],
                    const Spacer(),
                    Wrap(
                      spacing: 5,
                      runSpacing: 5,
                      children: [
                        if (price.isNotEmpty)
                          _PackageDetailPill(
                            icon: CupertinoIcons.money_dollar_circle,
                            label: price,
                            emphasized: true,
                          ),
                        if (duration.isNotEmpty)
                          _PackageDetailPill(
                            icon: CupertinoIcons.clock,
                            label: duration,
                          ),
                        if (age.isNotEmpty)
                          _PackageDetailPill(
                            icon: CupertinoIcons.person_2,
                            label: age,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PackageDetailPill extends StatelessWidget {
  const _PackageDetailPill({
    required this.icon,
    required this.label,
    this.emphasized = false,
  });

  final IconData icon;
  final String label;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final foreground = emphasized
        ? const Color(0xFF1B1B1B)
        : Theme.of(context).colorScheme.onSurface;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 32, maxWidth: 148),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: emphasized
              ? const Color(0xFFFFFFFF)
              : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: foreground),
            const SizedBox(width: 5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: foreground,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AcademyFactChip extends StatelessWidget {
  const _AcademyFactChip({
    required this.icon,
    required this.label,
    this.accent,
  });

  final IconData icon;
  final String label;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 36, maxWidth: 210),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: .7),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: accent ?? theme.colorScheme.primary, size: 14),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AcademyExpandablePanel extends StatelessWidget {
  const _AcademyExpandablePanel({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.expanded,
    required this.onToggle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool expanded;
  final VoidCallback onToggle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CardBox(
      padding: EdgeInsets.zero,
      radius: 19,
      child: Column(
        children: [
          Semantics(
            button: true,
            expanded: expanded,
            label: '$title, $subtitle',
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(courtRadius),
              child: InkWell(
                borderRadius: BorderRadius.circular(courtRadius),
                onTap: () {
                  HapticFeedback.selectionClick();
                  onToggle();
                },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 74),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 11, 13, 11),
                    child: Row(
                      children: [
                        Container(
                          width: 43,
                          height: 43,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(courtRadius),
                          ),
                          child: Icon(
                            icon,
                            color: theme.colorScheme.primary,
                            size: 21,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        AnimatedRotation(
                          turns: expanded ? .5 : 0,
                          duration: const Duration(milliseconds: 240),
                          curve: Curves.easeInOutCubic,
                          child: Icon(
                            Icons.expand_more_rounded,
                            color: theme.colorScheme.onSurfaceVariant,
                            size: 18,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          ClipRect(
            child: AnimatedSize(
              alignment: Alignment.topCenter,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeInOutCubic,
              child: expanded
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: child,
                    )
                  : const SizedBox(width: double.infinity, height: 0),
            ),
          ),
        ],
      ),
    );
  }
}

class _AcademyEmptyMessage extends StatelessWidget {
  const _AcademyEmptyMessage({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );
}

class _AcademyCourtRow extends StatelessWidget {
  const _AcademyCourtRow({required this.court, required this.last});

  final Court court;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final images = court.galleryImages;
    final fallbackPhoto = Container(
      color: theme.colorScheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(
        CupertinoIcons.sportscourt,
        color: theme.colorScheme.onSurfaceVariant,
        size: 24,
      ),
    );
    Widget photo = fallbackPhoto;
    if (images.isNotEmpty) {
      final src = images.first;
      photo = src.startsWith('asset:')
          ? Image.asset(
              src.substring(6),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallbackPhoto,
            )
          : CachedNetworkImage(
              imageUrl: src,
              fit: BoxFit.cover,
              errorWidget: (_, _, _) => fallbackPhoto,
            );
    }
    return Column(
      children: [
        Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(courtRadius),
          child: InkWell(
            borderRadius: BorderRadius.circular(courtRadius),
            onTap: () {
              HapticFeedback.selectionClick();
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => CourtDetailsScreen(court: court),
                ),
              );
            },
            child: SizedBox(
              height: 88,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(width: 74, height: 72, child: photo),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _cleanAcademyCopy(court.name),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _cleanAcademyCopy(court.sport),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(
                                CupertinoIcons.location_solid,
                                size: 12,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  _cleanAcademyCopy(
                                    court.address.isEmpty
                                        ? court.subtitle
                                        : court.address,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (!last)
          Divider(
            height: 1,
            indent: 88,
            color: theme.colorScheme.outlineVariant.withValues(alpha: .5),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Rewards: offer details, redeem QR, wallet
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// Profile: stats, edit profile, friends
// ---------------------------------------------------------------------------

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _name = TextEditingController();
  final _city = TextEditingController();
  final _bio = TextEditingController();
  Map<String, dynamic> _profile = const {};
  bool _loading = true;
  bool _saving = false;
  bool _uploadingPhoto = false;
  String _photoUrl = '';
  Uint8List? _photoBytes;
  String _photoFileName = 'profile.jpg';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final data = snap.data() ?? {};
      _profile = data;
      _name.text = (data['displayName'] ?? user.displayName ?? '').toString();
      _city.text = (data['city'] ?? '').toString();
      _bio.text = (data['bio'] ?? '').toString();
      _photoUrl = (data['photoUrl'] ?? user.photoURL ?? '').toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _choosePhoto() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 86,
      maxWidth: 1200,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (bytes.lengthInBytes > 5 * 1024 * 1024) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose a photo smaller than 5 MB.')),
      );
      return;
    }
    setState(() {
      _photoBytes = bytes;
      _photoFileName = file.name;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _city.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final user = FirebaseAuth.instance.currentUser;
    try {
      if (user != null) {
        await user.updateDisplayName(_name.text.trim());
        if (_photoBytes != null) {
          setState(() => _uploadingPhoto = true);
          final extension = _photoFileName.split('.').last.toLowerCase();
          final safeExtension =
              const {'jpg', 'jpeg', 'png', 'webp', 'heic'}.contains(extension)
              ? extension
              : 'jpg';
          final contentType = switch (safeExtension) {
            'png' => 'image/png',
            'webp' => 'image/webp',
            'heic' => 'image/heic',
            _ => 'image/jpeg',
          };
          final ref = FirebaseStorage.instance.ref(
            'profile-images/${user.uid}/avatar.$safeExtension',
          );
          await ref.putData(
            _photoBytes!,
            SettableMetadata(contentType: contentType),
          );
          _photoUrl = await ref.getDownloadURL();
          await user.updatePhotoURL(_photoUrl);
        }
        await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
          'displayName': _name.text.trim(),
          'city': _city.text.trim(),
          'bio': _bio.text.trim(),
          if (_photoUrl.isNotEmpty) 'photoUrl': _photoUrl,
        }, SetOptions(merge: true));
      }
      if (mounted) {
        setState(() => _uploadingPhoto = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Profile updated.')));
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        _uploadingPhoto = false;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(plainError(error))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppScrollPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageTopBar(
              title: 'Edit Profile',
              onBack: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 18),
            if (_loading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(40),
                  child: CupertinoActivityIndicator(),
                ),
              )
            else ...[
              Center(
                child: Column(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ClipOval(
                          child: SizedBox(
                            width: 96,
                            height: 96,
                            child: _photoBytes != null
                                ? Image.memory(_photoBytes!, fit: BoxFit.cover)
                                : _photoUrl.isNotEmpty
                                ? CachedNetworkImage(
                                    imageUrl: _photoUrl,
                                    fit: BoxFit.cover,
                                    errorWidget: (_, _, _) =>
                                        Avatar(name: _name.text, size: 96),
                                  )
                                : Avatar(name: _name.text, size: 96),
                          ),
                        ),
                        Positioned(
                          right: -4,
                          bottom: -4,
                          child: Material(
                            color: AppColors.purple,
                            shape: const CircleBorder(),
                            child: IconButton(
                              tooltip: tr('Choose profile photo'),
                              onPressed: _uploadingPhoto ? null : _choosePhoto,
                              icon: _uploadingPhoto
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(
                                      CupertinoIcons.camera,
                                      color: Colors.white,
                                      size: 18,
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: _uploadingPhoto ? null : _choosePhoto,
                      icon: const Icon(CupertinoIcons.photo),
                      label: const Text('Add or change photo'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              AppTextField(
                controller: _name,
                label: 'Full name',
                icon: CupertinoIcons.person,
              ),
              const SizedBox(height: 12),
              AppTextField(
                controller: _city,
                label: 'City',
                icon: CupertinoIcons.location,
              ),
              const SizedBox(height: 12),
              AppTextField(
                controller: _bio,
                label: 'Bio',
                icon: CupertinoIcons.text_quote,
              ),
              const SizedBox(height: 12),
              SettingsTile(
                icon: Icons.sports_rounded,
                title: 'Sports and levels',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        PlayerSetupScreen(profile: _profile, editing: true),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              PrimaryButton(label: 'Save', busy: _saving, onPressed: _save),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Help center
// ---------------------------------------------------------------------------

class HelpCenterScreen extends StatelessWidget {
  const HelpCenterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const topics = <(String, IconData)>[
      ('Booking problems', CupertinoIcons.calendar),
      ('Payment problems', CupertinoIcons.creditcard),
      ('Matchmaking', CupertinoIcons.person_2),
      ('Points and rewards', CupertinoIcons.gift),
      ('Account', CupertinoIcons.person_crop_circle),
    ];
    return Scaffold(
      body: AppScrollPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageTopBar(
              title: 'Help Center',
              onBack: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 18),
            const Text(
              'How can we help?',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            for (final topic in topics)
              SettingsTile(
                icon: topic.$2,
                title: topic.$1,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => SupportScreen(category: topic.$1),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            PrimaryButton(
              label: 'Contact Support',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      const SupportScreen(category: 'Support ticket'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
