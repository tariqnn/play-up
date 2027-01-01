import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'booking.dart';
import 'design_system.dart';
import 'game_screen.dart';
import 'kit.dart';
import 'main.dart';
import 'map_links.dart';
import 'more_screens4.dart';
import 'ui.dart';

String? get _me => FirebaseAuth.instance.currentUser?.uid;

// ---------------------------------------------------------------- friends

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final _search = TextEditingController();
  final _friendships = AppRepository.instance.friendships();
  final _players = AppRepository.instance.publicPlayers();
  final _busy = <String>{};
  final _sent = <String>{};
  int _tab = 0;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _do(String id, String done, Future<void> Function() work) async {
    setState(() => _busy.add(id));
    try {
      await work();
      if (!mounted) return;
      _sent.add(id);
      showNote(context, done);
    } catch (error) {
      if (mounted) showNote(context, plainError(error));
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _friendships,
      builder: (context, friendSnapshot) =>
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _players,
            builder: (context, playerSnapshot) {
              final loading =
                  (!friendSnapshot.hasData && !friendSnapshot.hasError) ||
                  (!playerSnapshot.hasData && !playerSnapshot.hasError);
              final links = friendSnapshot.data?.docs ?? const [];
              final profiles = {
                for (final doc in playerSnapshot.data?.docs ?? const [])
                  doc.id: doc.data() as Map<String, dynamic>,
              };
              String other(Map<String, dynamic> link) => List<String>.from(
                link['members'] as List? ?? const [],
              ).firstWhere((id) => id != _me, orElse: () => '');
              final friends = [
                for (final doc in links)
                  if (doc.data()['status'] == 'accepted') other(doc.data()),
              ];
              final requests = [
                for (final doc in links)
                  if (doc.data()['status'] == 'pending' &&
                      doc.data()['requestedTo'] == _me)
                    doc,
              ];
              final known = {for (final doc in links) other(doc.data())};
              final query = _search.text.trim().toLowerCase();
              bool found(String id, [String fallback = '']) =>
                  query.isEmpty ||
                  '${profiles[id]?['displayName'] ?? fallback} ${profiles[id]?['username'] ?? ''}'
                      .toLowerCase()
                      .contains(query);
              final rows = switch (_tab) {
                0 => [
                  for (final id in friends.where(found))
                    _PlayerRow(
                      id: id,
                      profile: profiles[id] ?? const {},
                      action: 'Invite',
                      onTap: () => _invite(),
                    ),
                ],
                1 => [
                  for (final doc in requests)
                    _PlayerRow(
                      id: doc.data()['requestedBy']?.toString() ?? '',
                      profile:
                          profiles[doc.data()['requestedBy']] ??
                          {'displayName': doc.data()['requesterName']},
                      action: 'Accept',
                      busy: _busy.contains(doc.id),
                      onTap: () => _do(
                        doc.id,
                        'You are friends now.',
                        () => AppRepository.instance.respondFriendRequest(
                          doc.id,
                          true,
                        ),
                      ),
                      onDecline: () => _do(
                        doc.id,
                        'Request removed.',
                        () => AppRepository.instance.respondFriendRequest(
                          doc.id,
                          false,
                        ),
                      ),
                    ),
                ],
                _ => [
                  for (final id in profiles.keys.where(
                    (id) => id != _me && !known.contains(id) && found(id),
                  ))
                    _PlayerRow(
                      id: id,
                      profile: profiles[id]!,
                      action: _sent.contains(id) ? 'Sent' : 'Add',
                      busy: _busy.contains(id),
                      onTap: _sent.contains(id)
                          ? null
                          : () => _do(
                              id,
                              'Friend request sent.',
                              () =>
                                  AppRepository.instance.sendFriendRequest(id),
                            ),
                    ),
                ],
              };
              return AppScrollPage(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PageTopBar(
                      title: 'Friends',
                      onBack: () => Navigator.of(context).pop(),
                      action: CircleIconButton(
                        icon: Icons.person_add_alt_1_rounded,
                        tooltip: tr('Invite friends'),
                        onTap: _invite,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search_rounded),
                        hintText: tr('Player name'),
                      ),
                    ),
                    const SizedBox(height: 14),
                    SegmentBar(
                      labels: [
                        tr('My friends'),
                        requests.isEmpty
                            ? tr('Requests')
                            : '${tr('Requests')} (${requests.length})',
                        tr('Find'),
                      ],
                      index: _tab,
                      onChanged: (i) => setState(() => _tab = i),
                    ),
                    const SizedBox(height: 18),
                    if (loading)
                      const LoadingBlock(height: 220)
                    else if (rows.isNotEmpty)
                      ...rows
                    else if (_tab == 0 && query.isEmpty)
                      EmptyState(
                        icon: Icons.group_add_rounded,
                        title: 'Play with people you know',
                        message:
                            'Invite your friends, or add players you met in a game.',
                        action: 'Invite friends',
                        onTap: _invite,
                      )
                    else if (_tab == 1)
                      EmptyState(
                        icon: Icons.mark_email_read_outlined,
                        title: 'No requests waiting',
                        message: 'New friend requests appear here.',
                        action: 'Find players',
                        onTap: () => setState(() => _tab = 2),
                      )
                    else
                      EmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'Nobody by that name',
                        message: 'Check the spelling, or send them an invite.',
                        action: 'Invite friends',
                        onTap: _invite,
                      ),
                  ],
                ),
              );
            },
          ),
    ),
  );

  Future<void> _invite() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const InviteSheet(),
  );
}

class _PlayerRow extends StatelessWidget {
  const _PlayerRow({
    required this.id,
    required this.profile,
    required this.action,
    required this.onTap,
    this.onDecline,
    this.busy = false,
  });
  final String id;
  final Map<String, dynamic> profile;
  final String action;
  final VoidCallback? onTap;
  final VoidCallback? onDecline;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final name = (profile['displayName'] ?? 'Player').toString();
    final city = (profile['city'] ?? '').toString();
    final level = (profile['level'] as num?)?.toInt();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: CardBox(
        padding: const EdgeInsets.all(12),
        onTap: () => PlayerSheet.show(context, id, name),
        child: Row(
          children: [
            Avatar(
              name: name,
              size: 46,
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
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (level != null) tr('Level $level'),
                      if (city.isNotEmpty) city,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            if (onDecline != null)
              IconButton(
                tooltip: tr('Decline'),
                onPressed: busy ? null : onDecline,
                icon: Icon(Icons.close_rounded, color: AppColors.muted),
              ),
            TextButton(
              onPressed: busy ? null : onTap,
              child: busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(action),
            ),
          ],
        ),
      ),
    );
  }
}

/// The card a player sends to bring a friend to PlayUp.
class InviteSheet extends StatelessWidget {
  const InviteSheet({super.key});
  static const _link = 'https://play-up.fit';

  @override
  Widget build(BuildContext context) {
    final name = (FirebaseAuth.instance.currentUser?.displayName ?? '')
        .trim()
        .split(' ')
        .first;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        22 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Invite friends', style: display(22)),
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: AppColors.dark,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const PlayUpName(size: 20, onDark: true),
                      const SizedBox(height: 16),
                      Text(
                        name.isEmpty ? 'Play with me' : 'Play with $name',
                        style: display(21, color: Colors.white),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Scan to get the app',
                        style: TextStyle(color: Color(0xFFA3ACCC)),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: QrImageView(
                    data: _link,
                    size: 92,
                    padding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          PrimaryButton(
            label: 'Send invite',
            icon: Icons.ios_share_rounded,
            onPressed: () => SharePlus.instance.share(
              ShareParams(
                text:
                    '${tr('Come play with me on PlayUp. Find a game at your level and book a court:')} $_link',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------- chat

class MatchChatScreen extends StatefulWidget {
  const MatchChatScreen({super.key, this.matchId});
  final String? matchId;

  @override
  State<MatchChatScreen> createState() => _MatchChatScreenState();
}

class _MatchChatScreenState extends State<MatchChatScreen> {
  final _text = TextEditingController();
  late final _match = AppRepository.instance.match(widget.matchId!);
  late final _messages = AppRepository.instance.matchMessages(widget.matchId!);
  final _blocks = AppRepository.instance.blockedMatchParticipants();
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    _text.clear();
    try {
      await AppRepository.instance.sendMatchMessage(widget.matchId!, body);
    } catch (error) {
      if (!mounted) return;
      if (_text.text.isEmpty) _text.text = body;
      showNote(context, plainError(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (widget.matchId == null || user == null || user.isAnonymous) {
      return _shell(
        child: const _ChatNote('Sign in and join a game to use its chat.'),
      );
    }
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _match,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _shell(
            child: const _ChatNote('The chat is for players in this game.'),
          );
        }
        if (!snapshot.hasData) return _shell(child: const _Spinner());
        final data = snapshot.data!.data() ?? const {};
        final ids = List<String>.from(data['players'] as List? ?? const []);
        final names = List<String>.from(
          data['playerNames'] as List? ?? const [],
        );
        if (!ids.contains(user.uid)) {
          return _shell(
            child: const _ChatNote('The chat is for players in this game.'),
          );
        }
        final players = {
          for (var i = 0; i < ids.length; i++)
            ids[i]: i < names.length && names[i].trim().isNotEmpty
                ? names[i]
                : tr('Player'),
        };
        return StreamBuilder<Map<String, Map<String, dynamic>>>(
          stream: _blocks,
          builder: (context, blockSnapshot) {
            // Without the block list a blocked player could slip through.
            if (blockSnapshot.hasError) {
              return _shell(
                child: const _ChatNote(
                  'Chat is off until you are back online.',
                ),
              );
            }
            if (!blockSnapshot.hasData) return _shell(child: const _Spinner());
            final blocks = blockSnapshot.data!;
            final paused = ids.any(blocks.containsKey);
            return _shell(
              title: (data['title'] ?? '').toString(),
              count: ids.length,
              onPlayers: () => _showPlayers(players, blocks),
              composer: paused
                  ? const _ChatNote(
                      'Chat is paused because someone here is blocked.',
                    )
                  : _Composer(
                      controller: _text,
                      sending: _sending,
                      onSend: _send,
                    ),
              child: _Messages(stream: _messages, blocks: blocks),
            );
          },
        );
      },
    );
  }

  Widget _shell({
    required Widget child,
    String title = '',
    int count = 0,
    VoidCallback? onPlayers,
    Widget? composer,
  }) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                child: Row(
                  children: [
                    CircleIconButton(
                      icon: Icons.arrow_back_rounded,
                      tooltip: tr('Back'),
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text.asWritten(
                            title.isEmpty ? tr('Chat') : title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: display(18),
                          ),
                          if (count > 0)
                            Text(
                              '$count players',
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 13,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (onPlayers != null)
                      CircleIconButton(
                        icon: Icons.group_outlined,
                        tooltip: tr('Players'),
                        onTap: onPlayers,
                      ),
                  ],
                ),
              ),
              Divider(height: 1, color: AppColors.line),
              Expanded(child: child),
              ?composer,
            ],
          ),
        ),
      ),
    ),
  );

  Future<void> _showPlayers(
    Map<String, String> players,
    Map<String, Map<String, dynamic>> blocks,
  ) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          children: [
            Text('Players', style: display(20)),
            const SizedBox(height: 10),
            for (final MapEntry(key: id, value: name) in players.entries)
              if (id != _me)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Avatar(name: name, size: 42),
                  title: Text(
                    name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  trailing: PopupMenuButton<String>(
                    tooltip: tr('More'),
                    onSelected: (choice) {
                      Navigator.pop(sheet);
                      if (choice == 'report') {
                        _report(id, name);
                      } else {
                        _toggleBlock(id, name, blocks[id] != null);
                      }
                    },
                    itemBuilder: (_) => [
                      if (blocks[id] == null || blocks[id]?['blockerId'] == _me)
                        PopupMenuItem(
                          value: 'block',
                          child: Text(blocks[id] == null ? 'Block' : 'Unblock'),
                        ),
                      const PopupMenuItem(
                        value: 'report',
                        child: Text('Report'),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    ),
  );

  void _report(String id, String name) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SupportScreen(
        category: 'Report player',
        initialMessage:
            'Match: ${widget.matchId}\nPlayer: $name\nPlayer ID: $id\nReason: ',
      ),
    ),
  );

  Future<void> _toggleBlock(String id, String name, bool blocked) async {
    final sure = await askFirst(
      context,
      title: blocked ? 'Unblock $name?' : 'Block $name?',
      message: blocked
          ? 'You will see each other in game chats again.'
          : 'You will not see each other in game chats. Our team can still read a report.',
      yes: blocked ? 'Unblock' : 'Block',
    );
    if (!sure || !mounted) return;
    try {
      await (blocked
          ? AppRepository.instance.unblockMatchParticipant(id)
          : AppRepository.instance.blockMatchParticipant(id));
    } catch (error) {
      if (mounted) showNote(context, plainError(error));
    }
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();
  @override
  Widget build(BuildContext context) =>
      const Center(child: CircularProgressIndicator());
}

class _ChatNote extends StatelessWidget {
  const _ChatNote(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Center(
      heightFactor: 1,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(color: AppColors.muted, height: 1.45),
      ),
    ),
  );
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.sending,
    required this.onSend,
  });
  final TextEditingController controller;
  final bool sending;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
    decoration: BoxDecoration(
      color: AppColors.surface,
      border: Border(top: BorderSide(color: AppColors.line)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            minLines: 1,
            maxLines: 4,
            maxLength: 1000,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => onSend(),
            decoration: InputDecoration(
              hintText: tr('Write a message'),
              counterText: '',
            ),
          ),
        ),
        const SizedBox(width: 10),
        IconButton.filled(
          tooltip: tr('Send'),
          onPressed: sending ? null : onSend,
          style: IconButton.styleFrom(
            backgroundColor: AppColors.violetFill,
            foregroundColor: Colors.white,
            minimumSize: const Size.square(50),
          ),
          icon: const Icon(Icons.arrow_upward_rounded),
        ),
      ],
    ),
  );
}

class _Messages extends StatelessWidget {
  const _Messages({required this.stream, required this.blocks});
  final Stream<QuerySnapshot<Map<String, dynamic>>> stream;
  final Map<String, Map<String, dynamic>> blocks;

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: stream,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const _ChatNote('Messages could not load. Try again.');
      }
      if (!snapshot.hasData) return const _Spinner();
      final all = [
        for (final doc in snapshot.data!.docs.reversed)
          if (!blocks.containsKey(doc.data()['userId'])) doc.data(),
      ];
      if (all.isEmpty) {
        return const _ChatNote('No messages yet. Say who brings the ball.');
      }
      DateTime? at(int i) => i < all.length
          ? (all[i]['createdAt'] as Timestamp?)?.toDate().toLocal()
          : null;
      return ListView.builder(
        reverse: true,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        itemCount: all.length,
        itemBuilder: (context, i) {
          final message = all[i];
          final mine = message['userId'] == _me;
          final time = at(i);
          final before = at(i + 1);
          final newDay =
              time != null &&
              (before == null ||
                  before.day != time.day ||
                  before.month != time.month);
          final first =
              newDay ||
              i + 1 >= all.length ||
              all[i + 1]['userId'] != message['userId'];
          final name = (message['displayName'] ?? 'Player').toString();
          return Column(
            children: [
              if (newDay)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    DateFormat('EEE d MMM').format(time),
                    style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                  ),
                ),
              Padding(
                padding: EdgeInsets.only(top: first ? 10 : 3),
                child: Row(
                  mainAxisAlignment: mine
                      ? MainAxisAlignment.end
                      : MainAxisAlignment.start,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!mine) ...[
                      SizedBox(
                        width: 32,
                        child: first ? Avatar(name: name, size: 32) : null,
                      ),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 420),
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 9),
                        decoration: BoxDecoration(
                          color: mine
                              ? AppColors.violetFill
                              : AppColors.surface,
                          border: mine
                              ? null
                              : Border.all(color: AppColors.line),
                          borderRadius: BorderRadiusDirectional.only(
                            topStart: Radius.circular(!mine && first ? 5 : 18),
                            topEnd: Radius.circular(mine && first ? 5 : 18),
                            bottomStart: const Radius.circular(18),
                            bottomEnd: const Radius.circular(18),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!mine && first)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 2),
                                child: Text(
                                  name,
                                  style: TextStyle(
                                    color: AppColors.violet,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            SelectableText(
                              message['body']?.toString() ?? '',
                              style: TextStyle(
                                color: mine ? Colors.white : AppColors.ink,
                                fontSize: 15.5,
                                height: 1.4,
                              ),
                            ),
                            if (time != null)
                              Text(
                                DateFormat.jm().format(time),
                                style: TextStyle(
                                  color: mine
                                      ? Colors.white.withValues(alpha: .78)
                                      : AppColors.muted,
                                  fontSize: 11.5,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      );
    },
  );
}

// -------------------------------------------------------- booking details

class BookingDetailsScreen extends StatelessWidget {
  const BookingDetailsScreen({
    super.key,
    required this.bookingId,
    required this.booking,
    required this.court,
  });
  final String bookingId;
  final Map<String, dynamic> booking;
  final Court court;

  @override
  Widget build(BuildContext context) {
    final start = (booking['startUtc'] as Timestamp?)?.toDate().toLocal();
    final end = (booking['endUtc'] as Timestamp?)?.toDate().toLocal();
    final status = (booking['status'] ?? 'pending').toString();
    final total = (booking['totalMinor'] as num?)?.toInt() ?? 0;
    final currency = (booking['currency'] ?? court.currency).toString();
    final matchId = booking['matchId']?.toString() ?? '';
    final mine = booking['userId'] == _me;
    final open = const ['pending', 'confirmed'].contains(status);
    final (label, icon, color) = switch (status) {
      'confirmed' => ('Confirmed', Icons.check_circle_rounded, AppColors.green),
      'checkedIn' => ('Checked in', Icons.login_rounded, AppColors.green),
      'completed' => ('Completed', Icons.flag_rounded, AppColors.muted),
      'pending' => (
        'Waiting for the venue',
        Icons.schedule_rounded,
        AppColors.amber,
      ),
      _ => ('Cancelled', Icons.cancel_rounded, AppColors.danger),
    };
    final ids = List<String>.from(
      booking['participants'] as List? ?? [booking['userId'] ?? ''],
    );
    final names = booking['participantNames'] is List
        ? List<String>.from(booking['participantNames'] as List)
        : const <String>[];
    String nameOf(String id) {
      if (id == _me) return tr('You');
      final i = ids.indexOf(id);
      return i >= 0 && i < names.length ? names[i] : tr('Player ${i + 1}');
    }

    return Scaffold(
      body: AppScrollPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageTopBar(
              title: 'Your booking',
              onBack: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 16),
            CardBox(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(21),
                    ),
                    child: SizedBox(
                      height: 150,
                      width: double.infinity,
                      child: SportPicture(
                        url: court.imageUrl,
                        sport: court.sport,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Tag(label, icon: icon, color: color),
                        const SizedBox(height: 12),
                        Text(court.name, style: display(22)),
                        if (start != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            '${DateFormat('EEEE d MMMM').format(start)} · ${end == null ? DateFormat.jm().format(start) : timeRange(start, end)}',
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        if (court.address.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            court.address,
                            style: TextStyle(color: AppColors.muted),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: SecondaryButton(
                    label: 'Directions',
                    icon: Icons.directions_rounded,
                    onPressed: () => openCourtDirections(context, court),
                  ),
                ),
                if (matchId.isNotEmpty) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: SecondaryButton(
                      label: 'Open the game',
                      icon: Icons.groups_rounded,
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => MatchDetailsScreen(matchId: matchId),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 18),
            PaymentBox(
              bookingId: bookingId,
              hosting: mine,
              nameOf: ids.length > 1 ? nameOf : null,
            ),
            if (mine && open) ...[
              const SizedBox(height: 18),
              Text(
                'Cancel free until 6 hours before. After that, half the price is due.',
                style: TextStyle(color: AppColors.muted, height: 1.45),
              ),
              const SizedBox(height: 6),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  padding: EdgeInsets.zero,
                ),
                onPressed: () async {
                  final done = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) => CancelBookingScreen(
                        bookingId: bookingId,
                        startUtc: (booking['startUtc'] as Timestamp?)?.toDate(),
                        totalMinor: total,
                        currency: currency,
                      ),
                    ),
                  );
                  if (done == true && context.mounted) {
                    Navigator.of(context).pop();
                  }
                },
                child: const Text('Cancel booking'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Future<void> openCourtDirections(BuildContext context, Court court) async {
  Map<String, dynamic> data = const {};
  try {
    data =
        (await FirebaseFirestore.instance
                .collection('courts')
                .doc(court.id)
                .get())
            .data() ??
        const {};
  } catch (_) {
    // The address we already have is enough to open a map.
  }
  final latitude = (data['latitude'] as num?)?.toDouble();
  final longitude = (data['longitude'] as num?)?.toDouble();
  final address = (data['address'] ?? court.address).toString().trim();
  for (final link in [
    MapLinks.googleDirections(
      name: court.name,
      address: address,
      latitude: latitude,
      longitude: longitude,
    ),
    MapLinks.openStreetMap(
      name: court.name,
      address: address,
      latitude: latitude,
      longitude: longitude,
    ),
  ]) {
    if (link == null) continue;
    try {
      if (await launchUrl(link, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Try the next map.
    }
  }
  if (context.mounted) {
    showNote(context, 'This could not be opened on your phone.');
  }
}
