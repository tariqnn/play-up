import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart' hide Text;
import 'ui.dart';

import 'main.dart';
import 'catalog.dart';
import 'more_screens.dart';
import 'more_screens3.dart';
import 'custom_dashboard.dart';
import 'academy_live_screens.dart';
import 'academy_service.dart';
import 'academy_profile_data.dart';
import 'tournament_screens.dart';

class _CommunityGroup {
  const _CommunityGroup(
    this.id,
    this.name,
    this.sport,
    this.description,
    this.image,
    this.icon,
  );
  final String id;
  final String name;
  final String sport;
  final String description;
  final String image;
  final IconData icon;
}

const _communityGroups = <_CommunityGroup>[
  _CommunityGroup(
    'into-the-basket',
    'Into The Basket',
    'Basketball',
    'Amman basketball community and organized pickup games.',
    'assets/images/sports/basketball_court_ball.png',
    Icons.sports_basketball_rounded,
  ),
  _CommunityGroup(
    'cycling',
    'Cycling Groups',
    'Cycling',
    'Find local rides and meet other cyclists.',
    'assets/images/sports/cycling_group.jpg',
    Icons.directions_bike_rounded,
  ),
  _CommunityGroup(
    'running',
    'Running Groups',
    'Running',
    'Find local runs and running meetups.',
    'assets/images/sports/running_track.jpg',
    Icons.directions_run_rounded,
  ),
];

class CommunityGroupsSection extends StatelessWidget {
  const CommunityGroupsSection({
    super.key,
    this.initialSport,
    this.tall = false,
  });

  /// Cards under each other instead of a strip.
  final bool tall;

  final String? initialSport;

  @override
  Widget build(BuildContext context) {
    final filter = initialSport?.trim() ?? '';
    final groups = _communityGroups.where((group) {
      return filter.isEmpty ||
          filter.toLowerCase() == 'all' ||
          group.sport.toLowerCase() == filter.toLowerCase();
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Community groups'),
        const SizedBox(height: 12),
        if (groups.isEmpty)
          const CardBox(
            child: Center(child: Text('No groups for this sport yet.')),
          )
        else if (tall)
          for (final group in groups)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SizedBox(
                height: 148,
                child: _CommunityGroupCard(group: group, wide: true),
              ),
            )
        else
          SizedBox(
            height: 148,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: groups.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, index) =>
                  _CommunityGroupCard(group: groups[index]),
            ),
          ),
      ],
    );
  }
}

class _CommunityGroupCard extends StatelessWidget {
  const _CommunityGroupCard({required this.group, this.wide = false});
  final bool wide;

  final _CommunityGroup group;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: wide ? double.infinity : 286,
    child: InkWell(
      borderRadius: BorderRadius.circular(courtRadius),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => _CommunityGroupScreen(group: group)),
      ),
      child: CardBox(
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(courtRadius),
          child: Stack(
            fit: StackFit.expand,
            children: [
              SportPicture(url: 'asset:${group.image}', sport: group.sport),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xF2000000)],
                  ),
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: 12,
                child: Row(
                  children: [
                    BallDot(sport: group.sport, size: 30),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            group.name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          Text(
                            group.description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class CommunityGroupsScreen extends StatelessWidget {
  const CommunityGroupsScreen({super.key, this.initialSport});
  final String? initialSport;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: AppScrollPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageTopBar(
            title: initialSport == null
                ? 'Community groups'
                : '$initialSport groups',
            onBack: () => Navigator.of(context).pop(),
          ),
          const SizedBox(height: 14),
          CommunityGroupsSection(initialSport: initialSport),
        ],
      ),
    ),
  );
}

class _CommunityGroupScreen extends StatelessWidget {
  const _CommunityGroupScreen({required this.group});
  final _CommunityGroup group;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final monday = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - DateTime.monday));
    final nextMonday = monday.add(const Duration(days: 7));
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('communities')
          .doc(group.id)
          .snapshots(),
      builder: (context, communitySnapshot) {
        final community =
            communitySnapshot.data?.data() ?? const <String, dynamic>{};
        final name = (community['name']?.toString().trim().isNotEmpty ?? false)
            ? community['name'].toString()
            : group.name;
        final sport =
            (community['sport']?.toString().trim().isNotEmpty ?? false)
            ? community['sport'].toString()
            : group.sport;
        final description =
            community['description']?.toString() ?? group.description;
        final cover = community['imageUrl']?.toString() ?? '';
        final gallery = academyImageList(
          community['imageUrls'],
        ).where((url) => url != cover).toList();
        return Scaffold(
          body: AppScrollPage(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PageTopBar(title: name, onBack: () => Navigator.pop(context)),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(courtRadius),
                  child: SizedBox(
                    height: 185,
                    width: double.infinity,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (cover.isEmpty)
                          SportPicture(
                            url: 'asset:${group.image}',
                            sport: group.sport,
                          )
                        else
                          Image.network(
                            cover,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => SportPicture(
                              url: 'asset:${group.image}',
                              sport: group.sport,
                            ),
                          ),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.transparent, Color(0xF2000000)],
                            ),
                          ),
                        ),
                        Positioned(
                          left: 16,
                          bottom: 15,
                          child: Text(
                            '$sport · Community',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                if (gallery.isNotEmpty) ...[
                  SizedBox(
                    height: 128,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: gallery.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (context, index) => ClipRRect(
                        borderRadius: BorderRadius.circular(courtRadius),
                        child: AspectRatio(
                          aspectRatio: 1.25,
                          child: Image.network(
                            gallery[index],
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const ColoredBox(
                              color: Color(0xFFEDEDED),
                              child: Icon(Icons.broken_image_outlined),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
                if (description.isNotEmpty)
                  CardBox(
                    child: Text(
                      description,
                      style: const TextStyle(height: 1.5),
                    ),
                  ),
                if ((community['city']?.toString().isNotEmpty ?? false) ||
                    (community['contactPhone']?.toString().isNotEmpty ??
                        false)) ...[
                  const SizedBox(height: 10),
                  CardBox(
                    child: Text(
                      [community['city'], community['contactPhone']]
                          .where(
                            (value) =>
                                value != null && value.toString().isNotEmpty,
                          )
                          .join(' · '),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                const SectionHeader(title: 'Community events'),
                const SizedBox(height: 10),
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: FirebaseFirestore.instance
                      .collection('events')
                      .where('communityId', isEqualTo: group.id)
                      .snapshots(),
                  builder: (context, eventsSnapshot) {
                    if (eventsSnapshot.hasError) {
                      return const CardBox(
                        child: Text(
                          'Community events could not load right now.',
                        ),
                      );
                    }
                    if (eventsSnapshot.connectionState ==
                            ConnectionState.waiting &&
                        !eventsSnapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final events = [...?eventsSnapshot.data?.docs]
                      ..sort(
                        (a, b) => (a.data()['date']?.toString() ?? '')
                            .compareTo(b.data()['date']?.toString() ?? ''),
                      );
                    final today = DateTime.now().toIso8601String().substring(
                      0,
                      10,
                    );
                    final upcoming = events.where(
                      (event) =>
                          event.data()['status'] != 'cancelled' &&
                          (event.data()['date']?.toString() ?? '').compareTo(
                                today,
                              ) >=
                              0,
                    );
                    if (upcoming.isEmpty) {
                      return const CardBox(
                        child: Text('No community events announced yet.'),
                      );
                    }
                    final eventList = upcoming.toList();
                    return SizedBox(
                      height: 150,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: eventList.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (context, index) {
                          final data = eventList[index].data();
                          final image =
                              (data['imageUrl'] ?? data['image'] ?? '')
                                  .toString();
                          return SizedBox(
                            width: 280,
                            child: CardBox(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child: SizedBox(
                                          width: 58,
                                          height: 58,
                                          child: image.isEmpty
                                              ? ColoredBox(
                                                  color: Color(0xFFEDEDED),
                                                  child: Icon(
                                                    Icons.event_outlined,
                                                    color: AppColors.green,
                                                  ),
                                                )
                                              : Image.network(
                                                  image,
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, _, _) =>
                                                      ColoredBox(
                                                        color: Color(
                                                          0xFFE9EFEA,
                                                        ),
                                                        child: Icon(
                                                          Icons.event_outlined,
                                                          color:
                                                              AppColors.green,
                                                        ),
                                                      ),
                                                ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          data['title']?.toString() ??
                                              'Community event',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 15,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const Spacer(),
                                  Text(
                                    [data['date'], data['location']]
                                        .where(
                                          (value) =>
                                              value != null &&
                                              value.toString().isNotEmpty,
                                        )
                                        .join(' | '),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: AppColors.muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
                const SizedBox(height: 20),
                const SectionHeader(title: 'Matches this week'),
                const SizedBox(height: 10),
                StreamBuilder<List<OpenMatch>>(
                  stream: openMatchesStream(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return const CardBox(
                        child: Text(
                          'This group schedule could not load. Try again shortly.',
                        ),
                      );
                    }
                    final matches =
                        (snapshot.data ?? const <OpenMatch>[]).where((match) {
                            final start = match.startUtc?.toLocal();
                            return match.groupId == group.id &&
                                start != null &&
                                !start.isBefore(monday) &&
                                start.isBefore(nextMonday);
                          }).toList()
                          ..sort((a, b) => a.startUtc!.compareTo(b.startUtc!));
                    if (matches.isEmpty) {
                      return CardBox(
                        child: Text(
                          'No ${sport.toLowerCase()} matches are scheduled for this group this week yet.',
                        ),
                      );
                    }
                    return SizedBox(
                      height: 214,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: matches.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (context, index) => SizedBox(
                          width: 310,
                          child: OpenMatchCard(match: matches[index]),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Booking depth: slot selection, booking details
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// Settings pages: notifications & privacy
// ---------------------------------------------------------------------------

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  static const _fieldNames = <String, String>{
    'Booking reminders': 'bookingReminders',
    'Match invites': 'matchInvites',
    'Rewards & offers': 'rewardsAndOffers',
    'Academy announcements': 'academyAnnouncements',
    'System updates': 'systemUpdates',
  };
  final _values = <String, bool>{
    'Booking reminders': true,
    'Match invites': true,
    'Rewards & offers': true,
    'Academy announcements': false,
    'System updates': true,
  };
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final data =
          (await FirebaseFirestore.instance.collection('users').doc(uid).get())
              .data();
      final saved = Map<String, dynamic>.from(
        data?['notificationPreferences'] as Map? ?? const {},
      );
      for (final entry in _fieldNames.entries) {
        if (saved[entry.value] is bool) {
          _values[entry.key] = saved[entry.value] as bool;
        }
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save(String label, bool value) async {
    final previous = _values[label] ?? true;
    setState(() => _values[label] = value);
    try {
      await AppRepository.instance.updatePreferences(
        notifications: {
          for (final entry in _fieldNames.entries)
            entry.value: _values[entry.key] ?? true,
        },
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _values[label] = previous);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(plainError(error))));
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
              title: 'Notifications',
              onBack: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 18),
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else
              CardBox(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Column(
                  children: [
                    for (final entry in _values.entries)
                      SwitchListTile.adaptive(
                        value: entry.value,
                        activeThumbColor: AppColors.purple,
                        title: Text(
                          entry.key,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        onChanged: (v) => _save(entry.key, v),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class PrivacySettingsScreen extends StatefulWidget {
  const PrivacySettingsScreen({super.key});

  @override
  State<PrivacySettingsScreen> createState() => _PrivacySettingsScreenState();
}

class _PrivacySettingsScreenState extends State<PrivacySettingsScreen> {
  bool _publicProfile = true;
  bool _showActivity = true;
  bool _allowInvites = true;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final data =
          (await FirebaseFirestore.instance.collection('users').doc(uid).get())
              .data();
      final saved = Map<String, dynamic>.from(
        data?['privacyPreferences'] as Map? ?? const {},
      );
      _publicProfile = saved['publicProfile'] as bool? ?? true;
      _showActivity = saved['showActivity'] as bool? ?? true;
      _allowInvites = saved['allowInvites'] as bool? ?? true;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save({
    bool? publicProfile,
    bool? showActivity,
    bool? allowInvites,
  }) async {
    final previous = (_publicProfile, _showActivity, _allowInvites);
    setState(() {
      if (publicProfile != null) _publicProfile = publicProfile;
      if (showActivity != null) _showActivity = showActivity;
      if (allowInvites != null) _allowInvites = allowInvites;
    });
    try {
      await AppRepository.instance.updatePreferences(
        privacy: {
          'publicProfile': _publicProfile,
          'showActivity': _showActivity,
          'allowInvites': _allowInvites,
        },
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _publicProfile = previous.$1;
        _showActivity = previous.$2;
        _allowInvites = previous.$3;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Privacy setting was not saved: $error')),
      );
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
              title: 'Privacy',
              onBack: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 18),
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else
              CardBox(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Column(
                  children: [
                    SwitchListTile.adaptive(
                      value: _publicProfile,
                      activeThumbColor: AppColors.purple,
                      title: const Text(
                        'Public profile',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: const Text('Discoverable by other players'),
                      onChanged: (v) => _save(publicProfile: v),
                    ),
                    SwitchListTile.adaptive(
                      value: _showActivity,
                      activeThumbColor: AppColors.purple,
                      title: const Text(
                        'Show activity',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: const Text('Display recent matches on profile'),
                      onChanged: (v) => _save(showActivity: v),
                    ),
                    SwitchListTile.adaptive(
                      value: _allowInvites,
                      activeThumbColor: AppColors.purple,
                      title: const Text(
                        'Allow match invites',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: const Text('Let players invite you to matches'),
                      onChanged: (v) => _save(allowInvites: v),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Academy Owner mode
// ---------------------------------------------------------------------------

class AcademyModeDashboard extends StatefulWidget {
  const AcademyModeDashboard({super.key, this.standalone = false});
  final bool standalone;

  @override
  State<AcademyModeDashboard> createState() => _AcademyModeDashboardState();
}

class _AcademyModeDashboardState extends State<AcademyModeDashboard> {
  late Future<OwnerScope> _scopeFuture;

  @override
  void initState() {
    super.initState();
    _scopeFuture = AcademyService.instance.ownerScope();
  }

  void _retryScope() {
    setState(() => _scopeFuture = AcademyService.instance.ownerScope());
  }

  String _scopeError(Object? error) {
    if (error is StateError) {
      return switch (error.message) {
        'Sign in is required.' =>
          'Your session ended. Sign in again to open the academy workspace.',
        'No academy is assigned to this account.' =>
          'This owner account is not linked to an academy yet. Ask the PlayUp administrator to assign the academy, then try again.',
        'This court-owner account needs one assigned court.' =>
          'This court-owner account needs one assigned court. Ask the academy administrator to assign it, then try again.',
        _ => error.message.toString(),
      };
    }
    return 'We could not load the academy assignment. Check your connection and access, then try again.';
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<OwnerScope>(
      future: _scopeFuture,
      builder: (context, scopeSnapshot) {
        if (scopeSnapshot.hasError) {
          return Scaffold(
            body: AppScrollPage(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.business_outlined, size: 48),
                      const SizedBox(height: 16),
                      Text(
                        'Academy workspace unavailable',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _scopeError(scopeSnapshot.error),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 20),
                      PrimaryButton(
                        label: 'Try again',
                        icon: Icons.refresh,
                        onPressed: _retryScope,
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () => SocialAuth.signOutEverywhere(),
                        child: const Text('Sign out'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }
        if (!scopeSnapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final scope = scopeSnapshot.data!;
        final isCourtOwner = scope.isCourtOwner;
        return Scaffold(
          body: AppScrollPage(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PageTopBar(
                  title: isCourtOwner
                      ? 'Court Operations'
                      : 'Academy Operations',
                  onBack: widget.standalone
                      ? null
                      : () => Navigator.of(context).pop(),
                ),
                const SizedBox(height: 14),
                _OwnerAcademyHero(academyId: scope.academyId),
                const SizedBox(height: 18),
                if (scope.canManageBookings) ...[
                  PrimaryButton(
                    label: 'Bookings & check-in',
                    icon: Icons.event_available_outlined,
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const LiveBookingManagementScreen(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                const LiveAcademyDashboardSummary(),
                const SizedBox(height: 20),
                const SectionHeader(title: 'Manage your venue'),
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final actions = <_OwnerAction>[
                      if (scope.canManageAcademy)
                        _OwnerAction(
                          'Academy profile',
                          'Photos, details and programs',
                          CupertinoIcons.building_2_fill,
                          const Color(0xFF6E6E6E),
                          () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  const AcademyProfileManagementScreen(),
                            ),
                          ),
                        ),
                      if (scope.canManageCourts)
                        _OwnerAction(
                          'Courts',
                          'Prices and availability',
                          CupertinoIcons.sportscourt,
                          const Color(0xFF6E6E6E),
                          () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const LiveCourtManagementScreen(),
                            ),
                          ),
                        ),
                      if (scope.canManageCatalog)
                        _OwnerAction(
                          'Events',
                          'Publish activities',
                          CupertinoIcons.calendar,
                          const Color(0xFF6E6E6E),
                          () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const EventManagementScreen(),
                            ),
                          ),
                        ),
                      if (scope.canManageStaff)
                        _OwnerAction(
                          'Your team',
                          'Staff and permissions',
                          CupertinoIcons.person_2_fill,
                          const Color(0xFF6E6E6E),
                          () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  const AcademyStaffManagementScreen(),
                            ),
                          ),
                        ),
                      if (scope.canManageCatalog)
                        _OwnerAction(
                          'Offers',
                          'Rewards for players',
                          CupertinoIcons.gift,
                          const Color(0xFF6E6E6E),
                          () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const OffersManagementScreen(),
                            ),
                          ),
                        ),
                      if (scope.canManageTournaments)
                        _OwnerAction(
                          'Tournaments',
                          'Create a competition',
                          CupertinoIcons.flag_fill,
                          const Color(0xFF6E6E6E),
                          () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const CreateTournamentScreen(),
                            ),
                          ),
                        ),
                      if (scope.canViewAnalytics)
                        _OwnerAction(
                          'Reports',
                          'Bookings and revenue',
                          CupertinoIcons.chart_bar_alt_fill,
                          const Color(0xFF6E6E6E),
                          () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  const LiveAcademyAnalyticsScreen(),
                            ),
                          ),
                        ),
                    ];
                    final columns = constraints.maxWidth > 640 ? 3 : 2;
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: actions.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: 10,
                        mainAxisSpacing: 10,
                        mainAxisExtent: 126,
                      ),
                      itemBuilder: (context, index) =>
                          _OwnerActionCard(action: actions[index]),
                    );
                  },
                ),
                const SizedBox(height: 20),
                const SectionHeader(title: 'Workspace preferences'),
                const SizedBox(height: 12),
                const ThemeModeTile(),
                if (scope.isAcademyOwner)
                  SettingsTile(
                    icon: CupertinoIcons.square_grid_2x2,
                    title: 'Customize Dashboard',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const CustomDashboard(
                          scope: 'academy',
                          available: academyWidgets,
                        ),
                      ),
                    ),
                  ),
                if (widget.standalone) ...[
                  const SizedBox(height: 18),
                  SecondaryButton(
                    label: 'Sign out',
                    onPressed: () async => SocialAuth.signOutEverywhere(),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _OwnerAction {
  const _OwnerAction(
    this.title,
    this.subtitle,
    this.icon,
    this.color,
    this.onTap,
  );
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
}

class _OwnerActionCard extends StatelessWidget {
  const _OwnerActionCard({required this.action});
  final _OwnerAction action;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(courtRadius),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .65)),
      ),
      child: InkWell(
        onTap: action.onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: action.color.withValues(alpha: .11),
                  borderRadius: BorderRadius.circular(courtRadius),
                ),
                child: Icon(action.icon, color: action.color, size: 21),
              ),
              const Spacer(),
              Text(
                action.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(
                action.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OwnerAcademyHero extends StatelessWidget {
  const _OwnerAcademyHero({required this.academyId});
  final String academyId;

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
    stream: AcademyService.instance.academy(academyId),
    builder: (context, snapshot) {
      final data = snapshot.data?.data() ?? const <String, dynamic>{};
      final name = data['name']?.toString().trim() ?? '';
      final address = data['address']?.toString().trim() ?? '';
      final image = data['imageUrl']?.toString() ?? '';
      final green = Theme.of(context).colorScheme.primary;
      return Container(
        height: 174,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: const Color(0xFF141414),
          borderRadius: BorderRadius.circular(courtRadius),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (image.isNotEmpty)
              Image.network(
                image,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerRight,
                  end: Alignment.centerLeft,
                  colors: [Color(0x1A000000), Color(0xE6000000)],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: green.withValues(alpha: .96),
                      borderRadius: BorderRadius.circular(courtRadius),
                    ),
                    child: const Text(
                      'OWNER STUDIO',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    name.isEmpty ? 'Your academy' : name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    address.isEmpty
                        ? 'Your venue, bookings and programs in one place'
                        : address,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class LiveAcademyDashboardSummary extends StatelessWidget {
  const LiveAcademyDashboardSummary({super.key});
  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
    future: AcademyService.instance.academyId(),
    builder: (context, id) {
      if (!id.hasData) return const Center(child: CircularProgressIndicator());
      return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: AcademyService.instance.academy(id.data!),
        builder: (context, academy) {
          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: AcademyService.instance.bookings(id.data!),
            builder: (context, bookings) {
              final rows =
                  bookings.data?.docs.map((d) => d.data()).toList() ?? [];
              final now = DateTime.now();
              final today = rows.where((b) {
                final date = (b['startUtc'] as Timestamp?)?.toDate().toLocal();
                return date != null &&
                    date.year == now.year &&
                    date.month == now.month &&
                    date.day == now.day;
              }).toList();
              final revenue = rows
                  .where((b) => b['paymentStatus'] == 'collected')
                  .fold<int>(
                    0,
                    (total, b) =>
                        total +
                        (b['cashCollectedMinor'] as num? ??
                                b['totalMinor'] as num? ??
                                0)
                            .toInt(),
                  );
              final pending = rows
                  .where((b) => ['pending', 'confirmed'].contains(b['status']))
                  .length;
              return Column(
                children: [
                  CardBox(
                    color: AppColors.dark,
                    borderColor: AppColors.dark,
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          academy.data?.data()?['name']?.toString() ??
                              'Your academy',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Live owner dashboard',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    mainAxisExtent:
                        170 *
                        MediaQuery.textScalerOf(
                          context,
                        ).scale(1).clamp(1.0, 2.0),
                    children: [
                      _OwnerMetric(
                        label: "Today's bookings",
                        value: '${today.length}',
                        icon: CupertinoIcons.calendar_today,
                      ),
                      _OwnerMetric(
                        label: 'Cash collected',
                        value:
                            '${academy.data?.data()?['currency'] ?? 'JOD'} ${(revenue / 100).toStringAsFixed(2)}',
                        icon: CupertinoIcons.money_dollar_circle,
                      ),
                      _OwnerMetric(
                        label: 'All bookings',
                        value: '${rows.length}',
                        icon: CupertinoIcons.chart_pie,
                      ),
                      _OwnerMetric(
                        label: 'Pending actions',
                        value: '$pending',
                        icon: CupertinoIcons.person_badge_plus,
                      ),
                    ],
                  ),
                ],
              );
            },
          );
        },
      );
    },
  );
}

class _OwnerMetric extends StatelessWidget {
  const _OwnerMetric({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return CardBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: AppColors.purple, size: 24),
          const Spacer(),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
          ),
          Text(label, style: TextStyle(color: AppColors.muted, fontSize: 12)),
        ],
      ),
    );
  }
}

class CourtManagementScreen extends StatelessWidget {
  const CourtManagementScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.purple,
        onPressed: () => _showAddCourt(context),
        icon: const Icon(CupertinoIcons.add, color: Colors.white),
        label: const Text(
          'Add Court',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
        ),
      ),
      body: AppScrollPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageTopBar(
              title: 'Court Management',
              onBack: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 16),
            StreamBuilder<List<Court>>(
              stream: CatalogService.instance.courts(),
              builder: (context, snapshot) {
                final courts = snapshot.data ?? const <Court>[];
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (courts.isEmpty) {
                  return const CardBox(
                    child: Text('No courts have been configured.'),
                  );
                }
                return Column(
                  children: [
                    for (final court in courts)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: CardBox(
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      court.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      '${court.subtitle} • ${court.price}',
                                      style: TextStyle(
                                        color: AppColors.muted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                onPressed: () =>
                                    _showAddCourt(context, name: court.name),
                                icon: Icon(
                                  CupertinoIcons.pencil,
                                  color: AppColors.purple,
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

  void _showAddCourt(BuildContext context, {String? name}) {
    final controller = TextEditingController(text: name);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name == null ? 'Add Court' : 'Edit Court',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            AppTextField(
              controller: controller,
              label: 'Court name',
              icon: CupertinoIcons.sportscourt,
            ),
            const SizedBox(height: 16),
            PrimaryButton(
              label: 'Save Court',
              onPressed: () {
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Saved ${controller.text}.')),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class BookingManagementScreen extends StatefulWidget {
  const BookingManagementScreen({super.key});

  @override
  State<BookingManagementScreen> createState() =>
      _BookingManagementScreenState();
}

class _BookingManagementScreenState extends State<BookingManagementScreen> {
  int _tab = 0;
  static const _tabs = ['Today', 'Upcoming', 'Completed'];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppScrollPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageTopBar(
              title: 'Bookings',
              onBack: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                for (var i = 0; i < _tabs.length; i++) ...[
                  SelectablePill(
                    label: _tabs[i],
                    selected: _tab == i,
                    onTap: () => setState(() => _tab = i),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
            const SizedBox(height: 18),
            for (final booking in const [
              ('Ahmad S.', 'Basketball • 6:00 PM', 'Court 1'),
              ('Lina H.', 'Padel • 7:30 PM', 'Court 3'),
              ('Omar K.', 'Volleyball • 9:00 PM', 'Court 2'),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: CardBox(
                  child: Row(
                    children: [
                      const Avatar(name: 'A', size: 44),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              booking.$1,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              '${booking.$2} • ${booking.$3}',
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_tab == 0)
                        FilledButton(
                          onPressed: () =>
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Player checked in.'),
                                ),
                              ),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.purple,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                          ),
                          child: const Text(
                            'Check in',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        )
                      else
                        Text(
                          _tab == 1 ? 'Confirmed' : 'Done',
                          style: TextStyle(
                            color: AppColors.green,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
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
