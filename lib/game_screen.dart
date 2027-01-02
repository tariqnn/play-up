import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;

import 'games_domain.dart';
import 'location_service.dart';
import 'main.dart';
import 'map_links.dart';
import 'more_screens3.dart' show LocationPickerScreen;
import 'more_screens4.dart' show CancelBookingScreen;
import 'ui.dart';

/// Everything about one game, before, during and after it is played.
class MatchDetailsScreen extends StatefulWidget {
  MatchDetailsScreen({super.key, OpenMatch? match, String? matchId})
    : initial = match,
      matchId = matchId ?? match?.id ?? '';
  final OpenMatch? initial;
  final String matchId;

  @override
  State<MatchDetailsScreen> createState() => _MatchDetailsScreenState();
}

class _MatchDetailsScreenState extends State<MatchDetailsScreen> {
  late final _stream = AppRepository.instance.match(widget.matchId);
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, [String? done]) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (mounted && done != null) showNote(context, done);
    } catch (error) {
      if (mounted) showNote(context, plainError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _join(OpenMatch game) async {
    if (myId == null) return askToSignIn(context);
    HapticFeedback.mediumImpact();
    await _run(
      () => AppRepository.instance.joinExistingMatch(game.id!),
      'You are in. See you there!',
    );
  }

  Future<void> _leave(OpenMatch game) async {
    final sure = await askFirst(
      context,
      title: 'Leave this game?',
      message: 'Your spot opens for someone else.',
      yes: 'Leave game',
    );
    if (sure) {
      await _run(
        () => AppRepository.instance.leaveExistingMatch(game.id!),
        'You left the game.',
      );
    }
  }

  Future<void> _cancel(OpenMatch game) async {
    if (game.onCourt) {
      await openPage(
        context,
        CancelBookingScreen(
          bookingId: game.bookingId,
          startUtc: game.startUtc,
          totalMinor: game.totalMinor,
          currency: game.currency,
        ),
      );
      return;
    }
    final sure = await askFirst(
      context,
      title: 'Cancel this game?',
      message: 'Everyone who joined will be told. This cannot be undone.',
      yes: 'Cancel game',
    );
    if (sure) {
      await _run(
        () => callServer('cancelOutsideMatch', {'matchId': game.id}),
        'The game was cancelled.',
      );
    }
  }

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _stream,
        builder: (context, snapshot) {
          final data = snapshot.data?.data();
          final game = data == null
              ? widget.initial
              : OpenMatch.fromMap(data, id: widget.matchId);
          if (game == null) {
            return Scaffold(
              body: AppScrollPage(
                child: Column(
                  children: [
                    PageTopBar(
                      title: 'Game',
                      onBack: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(height: 20),
                    if (snapshot.connectionState == ConnectionState.waiting)
                      const LoadingBlock(height: 300)
                    else
                      EmptyState(
                        icon: Icons.event_busy_rounded,
                        title: 'This game is no longer open',
                        message: 'It was played or cancelled.',
                        action: 'See open games',
                        onTap: () => Navigator.of(context).pop(),
                      ),
                  ],
                ),
              ),
            );
          }
          return _page(game);
        },
      );

  Widget _page(OpenMatch game) {
    final joined = game.has(myId);
    final hosting = myId != null && game.hostId == myId;
    final outdoors = ['running', 'cycling'].contains(game.sport.toLowerCase());
    return Scaffold(
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          _Hero(game: game),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (game.declined) ...[
                  ErrorBanner(
                    message: game.declineReason.isEmpty
                        ? 'This game was not approved.'
                        : game.declineReason,
                  ),
                  const SizedBox(height: 16),
                ] else if (game.cancelled) ...[
                  const ErrorBanner(message: 'This game was cancelled.'),
                  const SizedBox(height: 16),
                ] else if (game.pending) ...[
                  CardBox(
                    child: Row(
                      children: [
                        const Icon(Icons.hourglass_top_rounded),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'PlayUp is checking this game. Players see it once it is approved.',
                            style: display(14.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (joined && game.started && !game.cancelled) ...[
                  if (!outdoors) ScoreCard(game: game, busy: _busy, run: _run),
                  MvpCard(game: game, busy: _busy, run: _run),
                ],
                SectionHeader(
                  title: 'Players ${game.joined}/${game.capacity}',
                  action: game.hasTeams ? 'Change teams' : 'Pick teams',
                  onSeeAll:
                      hosting &&
                          game.joined > 1 &&
                          !outdoors &&
                          !game.cancelled &&
                          !const [
                            'pendingConfirmation',
                            'confirmed',
                          ].contains(game.scoreStatus)
                      ? () => TeamsSheet.show(context, game)
                      : null,
                ),
                const SizedBox(height: 10),
                LineUp(
                  game: game,
                  onInvite: game.started || game.pending || game.cancelled
                      ? null
                      : () => shareGame(game),
                ),
                if (game.waitlist.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    game.waitlist.length == 1
                        ? '1 player is waiting for a spot'
                        : '${game.waitlist.length} players are waiting for a spot',
                    style: TextStyle(color: AppColors.muted),
                  ),
                ],
                const SizedBox(height: 16),
                CardBox(
                  onTap: () =>
                      PlayerSheet.show(context, game.hostId, game.host),
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Avatar(name: game.host, size: 46),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Host',
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 12.5,
                              ),
                            ),
                            Text(game.host, style: display(15)),
                          ],
                        ),
                      ),
                      if (game.hostReliability != null)
                        Tag(
                          'Shows up ${game.hostReliability}%',
                          icon: Icons.verified_rounded,
                          color: AppColors.green,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (!game.onCourt && game.totalMinor > 0) ...[
                  CardBox(
                    child: Row(
                      children: [
                        const Icon(Icons.payments_outlined),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Pay cash at the court: ${tr(game.pricePerPlayer)}',
                            style: display(14.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if ((joined || hosting) && !game.cancelled)
                  Row(
                    children: [
                      Expanded(
                        child: SecondaryButton(
                          label: 'Chat',
                          icon: Icons.chat_bubble_outline_rounded,
                          onPressed: () => openPage(
                            context,
                            MatchChatScreen(matchId: game.id!),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SecondaryButton(
                          label: 'Calendar',
                          icon: Icons.event_available_rounded,
                          onPressed: game.startUtc == null
                              ? null
                              : () => openLink(
                                  context,
                                  calendarLink(
                                    title: game.title,
                                    place: game.court,
                                    start: game.startUtc!,
                                    end:
                                        game.endUtc ??
                                        game.startUtc!.add(
                                          const Duration(hours: 1),
                                        ),
                                    details:
                                        'https://play-up.fit/join/match/${game.id}',
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                if (game.activityDistance.isNotEmpty ||
                    game.activityNotes.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  CardBox(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('The route', style: display(16)),
                        const SizedBox(height: 6),
                        if (game.activityDistance.isNotEmpty)
                          Text(
                            game.activityDistance,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        if (game.activityNotes.isNotEmpty)
                          Text(
                            game.activityNotes,
                            style: TextStyle(color: AppColors.muted),
                          ),
                      ],
                    ),
                  ),
                ],
                if (joined && game.onCourt && game.totalMinor > 0) ...[
                  const SizedBox(height: 22),
                  PaymentBox(
                    bookingId: game.bookingId,
                    hosting: hosting,
                    nameOf: game.nameOf,
                  ),
                ],
                if ((joined || hosting) &&
                    !game.started &&
                    !game.cancelled) ...[
                  const SizedBox(height: 18),
                  Center(
                    child: TextButton(
                      onPressed: _busy
                          ? null
                          : () => hosting ? _cancel(game) : _leave(game),
                      style: TextButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.error,
                      ),
                      child: Text(hosting ? 'Cancel game' : 'Leave game'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: _bar(game, joined, hosting),
    );
  }

  Widget? _bar(OpenMatch game, bool joined, bool hosting) {
    if (game.cancelled || game.pending || (!joined && game.started)) {
      return null;
    }
    final waiting = game.waitlist.contains(myId);
    final Widget button;
    if (joined && game.started) {
      button = PrimaryButton(
        label: 'Play again',
        icon: Icons.replay_rounded,
        onPressed: () => startGame(context, again: game),
      );
    } else if (joined || hosting) {
      button = PrimaryButton(
        label: game.full ? 'Share game' : 'Invite players',
        icon: Icons.ios_share_rounded,
        onPressed: () => shareGame(game),
      );
    } else if (game.full) {
      button = PrimaryButton(
        busy: _busy,
        label: waiting ? 'Leave waiting list' : 'Join waiting list',
        onPressed: () => myId == null
            ? askToSignIn(context)
            : _run(
                () => callServer('setWaitlist', {
                  'matchId': game.id,
                  'waiting': !waiting,
                }),
                waiting
                    ? 'You left the waiting list.'
                    : 'We will tell you when a spot opens.',
              ),
      );
    } else {
      button = PrimaryButton(
        label: 'Join game',
        busy: _busy,
        onPressed: () => _join(game),
      );
    }
    return BottomBar(
      title: game.pricePerPlayer,
      subtitle: game.totalMinor > 0 ? 'per player' : null,
      child: button,
    );
  }
}

/// The bar at the bottom of a page with the price and the main action.
class BottomBar extends StatelessWidget {
  const BottomBar({super.key, required this.child, this.title, this.subtitle});
  final Widget child;
  final String? title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: AppColors.surface,
      border: Border(top: BorderSide(color: AppColors.line)),
    ),
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(18, 12, 18, 12),
      child: Row(
        children: [
          if (title != null) ...[
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title!, style: display(18)),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                  ),
              ],
            ),
            const SizedBox(width: 18),
          ],
          Expanded(child: child),
        ],
      ),
    ),
  );
}

Future<bool> askFirst(
  BuildContext context, {
  required String title,
  required String message,
  required String yes,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(yes),
          ),
        ],
      ),
    ) ??
    false;

class _Hero extends StatelessWidget {
  const _Hero({required this.game});
  final OpenMatch game;

  @override
  Widget build(BuildContext context) {
    final left = game.startUtc?.difference(DateTime.now());
    final link = MapLinks.googleDirections(
      name: game.court,
      latitude: game.latitude,
      longitude: game.longitude,
    );
    return ClipRect(
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 54),
                    child: GameHero(
                      game: game,
                      above: [
                        game.sport,
                        if (left != null && !game.cancelled)
                          game.status == 'completed'
                              ? 'Played'
                              : startsInLabel(left),
                      ].join(' · '),
                    ),
                  ),
                  Row(
                    children: [
                      IconButton(
                        tooltip: tr('Back'),
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.raised,
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: tr('Share'),
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.raised,
                        ),
                        onPressed: () => shareGame(game),
                        icon: const Icon(Icons.ios_share_rounded, size: 21),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(spacing: 16, runSpacing: 8, children: gameTags(game)),
              const SizedBox(height: 18),
              if (link != null && !game.cancelled)
                SecondaryButton(
                  label: 'Directions',
                  icon: Icons.directions_rounded,
                  onPressed: () => openLink(context, link),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The players on a court: one side per team, with open places to fill.
class LineUp extends StatelessWidget {
  const LineUp({super.key, required this.game, this.onInvite});
  final OpenMatch game;
  final VoidCallback? onInvite;

  @override
  Widget build(BuildContext context) {
    final outdoors = ['running', 'cycling'].contains(game.sport.toLowerCase());
    if (outdoors || game.capacity > 14) {
      return CardBox(
        child: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final id in game.playerIds)
              _Player(
                name: game.nameOf(id),
                color: AppColors.ink,
                onTap: () => PlayerSheet.show(context, id, game.nameOf(id)),
              ),
            if (!game.full && onInvite != null)
              _Player(name: '', color: AppColors.green, onTap: onInvite),
          ],
        ),
      );
    }
    final sideA = (game.capacity + 1) ~/ 2;
    final sideB = game.capacity - sideA;
    final a = game.hasTeams
        ? game.teamA
        : [
            for (var i = 0; i < game.joined; i++)
              if (i.isEven) game.playerIds[i],
          ];
    final b = game.hasTeams
        ? game.teamB
        : game.playerIds.where((id) => !a.contains(id)).toList();
    return ClipRRect(
      borderRadius: BorderRadius.circular(courtRadius),
      child: CustomPaint(
        painter: _CourtPainter(AppColors.panel),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            children: [
              if (game.hasTeams)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Row(
                    children: [
                      Expanded(child: _Side('Team A')),
                      Expanded(child: _Side('Team B')),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  children: [
                    Expanded(child: _half(context, a, sideA)),
                    Expanded(child: _half(context, b, sideB)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _half(BuildContext context, List<String> ids, int places) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 2,
    runSpacing: 10,
    children: [
      for (var i = 0; i < places || i < ids.length; i++)
        i < ids.length
            ? _Player(
                name: game.nameOf(ids[i]),
                color: Colors.white,
                onTap: () =>
                    PlayerSheet.show(context, ids[i], game.nameOf(ids[i])),
              )
            : _Player(name: '', color: Colors.white, onTap: onInvite),
    ],
  );
}

class _Side extends StatelessWidget {
  const _Side(this.name);
  final String name;

  @override
  Widget build(BuildContext context) => Text(
    name,
    textAlign: TextAlign.center,
    style: const TextStyle(
      color: AppColors.onDark,
      fontWeight: FontWeight.w700,
      fontSize: 12.5,
    ),
  );
}

class _Player extends StatelessWidget {
  const _Player({required this.name, required this.color, this.onTap});
  final String name;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    child: InkWell(
      borderRadius: BorderRadius.circular(courtRadius),
      onTap: onTap,
      child: SizedBox(
        width: 66,
        child: Column(
          children: [
            if (name.isNotEmpty)
              Avatar(name: name, size: 44, ring: color)
            else
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: color, width: 2),
                ),
                child: Icon(
                  onTap == null ? Icons.remove_rounded : Icons.add_rounded,
                  color: color,
                ),
              ),
            const SizedBox(height: 4),
            Text(
              name.isEmpty ? 'Free spot' : name.split(' ').first,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _CourtPainter extends CustomPainter {
  const _CourtPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
    final line = Paint()
      ..color = const Color(0x3DFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final centre = size.center(Offset.zero);
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(7),
          const Radius.circular(3),
        ),
        line,
      )
      ..drawLine(Offset(centre.dx, 7), Offset(centre.dx, size.height - 7), line)
      ..drawCircle(centre, size.height * .17, line);
    for (final (x, start) in [(7.0, -1.5708), (size.width - 7, 1.5708)]) {
      canvas.drawArc(
        Rect.fromCircle(
          center: Offset(x, centre.dy),
          radius: size.height * .36,
        ),
        start,
        3.1416,
        false,
        line,
      );
    }
  }

  @override
  bool shouldRepaint(_CourtPainter oldDelegate) => oldDelegate.color != color;
}

typedef RunAction =
    Future<void> Function(Future<void> Function() action, [String? done]);

/// Adding the score, confirming it, and what it did to everyone's rating.
class ScoreCard extends StatelessWidget {
  const ScoreCard({
    super.key,
    required this.game,
    required this.busy,
    required this.run,
  });
  final OpenMatch game;
  final bool busy;
  final RunAction run;

  @override
  Widget build(BuildContext context) {
    final hosting = game.hostId == myId;
    final score = game.score;
    final iAmA = game.teamA.contains(myId);
    final sentByMySide = game.teamA.contains(game.scoreSubmittedBy) == iAmA;
    final change = game.ratingChanges[myId];
    final result = myResult(game);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.panel,
          borderRadius: BorderRadius.circular(courtRadius),
        ),
        child: Column(
          children: [
            if (score == null || game.scoreStatus == 'disputed') ...[
              Text(
                game.scoreStatus == 'disputed'
                    ? 'The teams did not agree on the score'
                    : 'How did it end?',
                textAlign: TextAlign.center,
                style: display(18, color: Colors.white),
              ),
              const SizedBox(height: 6),
              Text(
                game.hasTeams
                    ? 'Add the score. The other team confirms it, then ratings move.'
                    : hosting
                    ? 'First pick who played with whom.'
                    : 'The host picks the teams first, then you can add the score.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.onDark),
              ),
              if (game.hasTeams || hosting) ...[
                const SizedBox(height: 16),
                PrimaryButton(
                  go: true,
                  busy: busy,
                  label: game.hasTeams ? 'Add score' : 'Pick teams',
                  onPressed: () => game.hasTeams
                      ? _addScore(context)
                      : TeamsSheet.show(context, game),
                ),
              ],
            ] else ...[
              Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                  children: [
                    Expanded(child: _Side(iAmA ? 'Team A (you)' : 'Team A')),
                    Text(
                      '${score['teamAScore']} : ${score['teamBScore']}',
                      style: digits(64, color: Colors.white),
                    ),
                    Expanded(child: _Side(iAmA ? 'Team B' : 'Team B (you)')),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (game.scoreStatus == 'confirmed')
                Text(
                  [
                    switch (result) {
                      1 => 'You won',
                      0 => 'A draw',
                      _ => 'You lost this one',
                    },
                    if (change != null)
                      'Rating ${change >= 0 ? '+' : ''}${change.toStringAsFixed(2)}',
                  ].join(' · '),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                )
              else if (sentByMySide)
                const Text(
                  'Waiting for the other team to confirm',
                  style: TextStyle(color: AppColors.onDark),
                )
              else ...[
                const Text(
                  'Is this the right score?',
                  style: TextStyle(color: AppColors.onDark),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                        ),
                        onPressed: busy ? null : () => _answer(false),
                        child: const Text('Not right'),
                      ),
                    ),
                    Expanded(
                      child: PrimaryButton(
                        go: true,
                        busy: busy,
                        label: 'Confirm',
                        onPressed: () => _answer(true),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _answer(bool accept) => run(
    () => AppRepository.instance.confirmMatchScore(
      matchId: game.id!,
      accept: accept,
    ),
    accept ? 'Result confirmed. Ratings updated.' : 'We told the other team.',
  );

  Future<void> _addScore(BuildContext context) async {
    final score = await showModalBottomSheet<(int, int)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ScoreSheet(game: game),
    );
    if (score == null) return;
    await run(
      () => AppRepository.instance.submitMatchScore(
        matchId: game.id!,
        teamAScore: score.$1,
        teamBScore: score.$2,
      ),
      'Sent. The other team confirms it now.',
    );
  }
}

class _ScoreSheet extends StatefulWidget {
  const _ScoreSheet({required this.game});
  final OpenMatch game;

  @override
  State<_ScoreSheet> createState() => _ScoreSheetState();
}

class _ScoreSheetState extends State<_ScoreSheet> {
  int _a = 0;
  int _b = 0;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      0,
      20,
      20 + MediaQuery.paddingOf(context).bottom,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Final score', style: display(20)),
        const SizedBox(height: 16),
        for (final (name, team, value, set) in [
          ('Team A', widget.game.teamA, _a, (int v) => _a = v),
          ('Team B', widget.game.teamB, _b, (int v) => _b = v),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: display(15)),
                      const SizedBox(height: 5),
                      AvatarStack(
                        names: team.map(widget.game.nameOf).toList(),
                        size: 28,
                      ),
                    ],
                  ),
                ),
                CounterButton(
                  icon: Icons.remove_rounded,
                  tooltip: tr('Less'),
                  onTap: value == 0
                      ? null
                      : () => setState(() => set(value - 1)),
                ),
                SizedBox(
                  width: 68,
                  child: Text(
                    '$value',
                    textAlign: TextAlign.center,
                    style: display(32, weight: FontWeight.w800),
                  ),
                ),
                GestureDetector(
                  onLongPress: () => setState(() => set(value + 10)),
                  child: CounterButton(
                    icon: Icons.add_rounded,
                    onTap: () => setState(() => set(value + 1)),
                  ),
                ),
              ],
            ),
          ),
        Text(
          'Hold + to add ten.',
          style: TextStyle(color: AppColors.muted, fontSize: 12.5),
        ),
        const SizedBox(height: 14),
        PrimaryButton(
          label: 'Send score',
          onPressed: _a + _b == 0
              ? null
              : () => Navigator.pop(context, (_a, _b)),
        ),
      ],
    ),
  );
}

/// One vote for the best player, never for yourself.
class MvpCard extends StatelessWidget {
  const MvpCard({
    super.key,
    required this.game,
    required this.busy,
    required this.run,
  });
  final OpenMatch game;
  final bool busy;
  final RunAction run;

  @override
  Widget build(BuildContext context) {
    final others = game.playerIds.where((id) => id != myId).toList();
    if (others.isEmpty) return const SizedBox.shrink();
    final votes = <String, int>{};
    for (final id in game.mvpVotes.values) {
      votes[id] = (votes[id] ?? 0) + 1;
    }
    final mine = game.mvpVotes[myId];
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: mine == null
                ? 'Who was the best player?'
                : 'Best player votes',
          ),
          const SizedBox(height: 10),
          EdgeStrip(
            height: 88,
            children: [
              for (final id in others)
                Stack(
                  alignment: Alignment.topRight,
                  children: [
                    _Player(
                      name: game.nameOf(id),
                      color: mine == id ? AppColors.violet : AppColors.ink,
                      onTap: mine != null || busy
                          ? null
                          : () => run(
                              () => callServer('voteMvp', {
                                'matchId': game.id,
                                'playerId': id,
                              }),
                              'Vote sent.',
                            ),
                    ),
                    if (mine != null && votes[id] != null)
                      CircleAvatar(
                        radius: 10,
                        backgroundColor: AppColors.ink,
                        child: Text(
                          '${votes[id]}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The host splits the players: one tap for fair teams, or by hand.
class TeamsSheet extends StatefulWidget {
  const TeamsSheet({super.key, required this.game});
  final OpenMatch game;

  static Future<void> show(BuildContext context, OpenMatch game) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => TeamsSheet(game: game),
      );

  @override
  State<TeamsSheet> createState() => _TeamsSheetState();
}

class _TeamsSheetState extends State<TeamsSheet> {
  Map<String, double>? _ratings;
  List<String> _a = [];
  List<String> _b = [];
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final ratings = {for (final id in widget.game.playerIds) id: 2.5};
    try {
      final profiles = await Future.wait([
        for (final id in widget.game.playerIds)
          FirebaseFirestore.instance.collection('publicProfiles').doc(id).get(),
      ]);
      for (final profile in profiles) {
        final rating = ratingIn(profile.data() ?? const {}, widget.game.sport);
        if (rating > 0) ratings[profile.id] = rating;
      }
    } catch (_) {
      // Without ratings every player counts the same.
    }
    if (!mounted) return;
    setState(() {
      _ratings = ratings;
      if (widget.game.hasTeams) {
        _a = [...widget.game.teamA];
        _b = [...widget.game.teamB];
      } else {
        _balance(ratings);
      }
    });
  }

  void _balance(Map<String, double> ratings) {
    final (a, b) = fairTeams(ratings);
    _a = a;
    _b = b;
  }

  void _move(String id) => setState(() {
    if (_a.remove(id)) {
      _b = [..._b, id];
    } else {
      _b.remove(id);
      _a = [..._a, id];
    }
  });

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await callServer('setMatchTeams', {
        'matchId': widget.game.id,
        'teamA': _a,
        'teamB': _b,
      });
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = plainError(error);
        });
      }
    }
  }

  double _average(List<String> team) => team.isEmpty
      ? 0
      : team.fold<double>(0, (total, id) => total + _ratings![id]!) /
            team.length;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      18,
      0,
      18,
      20 + MediaQuery.paddingOf(context).bottom,
    ),
    child: _ratings == null
        ? const LoadingBlock(height: 300)
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Teams', style: display(21)),
              const SizedBox(height: 4),
              Text(
                'Tap a player to move them to the other team.',
                style: TextStyle(color: AppColors.muted),
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (name, team) in [('Team A', _a), ('Team B', _b)])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Column(
                          children: [
                            Text(name, style: display(15)),
                            Text(
                              'Average ${_average(team).toStringAsFixed(1)}',
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 12.5,
                              ),
                            ),
                            const SizedBox(height: 8),
                            for (final id in team)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 7),
                                child: CardBox(
                                  color: AppColors.raised,
                                  radius: 15,
                                  padding: const EdgeInsets.all(8),
                                  onTap: () => _move(id),
                                  child: Row(
                                    children: [
                                      Avatar(
                                        name: widget.game.nameOf(id),
                                        size: 32,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          widget.game
                                              .nameOf(id)
                                              .split(' ')
                                              .first,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        _ratings![id]!.toStringAsFixed(1),
                                        style: TextStyle(
                                          color: AppColors.muted,
                                          fontSize: 12.5,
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
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 6),
                ErrorBanner(message: _error!),
              ],
              const SizedBox(height: 12),
              SecondaryButton(
                label: 'Make it fair',
                icon: Icons.balance_rounded,
                onPressed: () => setState(() => _balance(_ratings!)),
              ),
              const SizedBox(height: 10),
              PrimaryButton(
                label: 'Save teams',
                busy: _busy,
                onPressed: (_a.length - _b.length).abs() > 1 ? null : _save,
              ),
            ],
          ),
  );
}

/// A player's public card, with a friend request.
class PlayerSheet extends StatelessWidget {
  const PlayerSheet({super.key, required this.id, required this.name});
  final String id;
  final String name;

  static Future<void> show(BuildContext context, String id, String name) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => PlayerSheet(id: id, name: name),
      );

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      0,
      20,
      22 + MediaQuery.paddingOf(context).bottom,
    ),
    child: FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: FirebaseFirestore.instance
          .collection('publicProfiles')
          .doc(id)
          .get(),
      builder: (context, snapshot) {
        final profile = snapshot.data?.data() ?? const <String, dynamic>{};
        final ratings = profile['ratings'] is Map
            ? Map<String, dynamic>.from(profile['ratings'] as Map)
            : const <String, dynamic>{};
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Avatar(
              name: name,
              size: 84,
              photoUrl: (profile['photoUrl'] ?? '').toString(),
            ),
            const SizedBox(height: 10),
            Text(name, style: display(21)),
            if (snapshot.connectionState == ConnectionState.done &&
                profile.isEmpty)
              Text(
                'This player keeps their profile private.',
                style: TextStyle(color: AppColors.muted),
              )
            else
              Text(
                '${profile['matches'] ?? 0} games · Shows up ${profile['reliability'] ?? 100}%',
                style: TextStyle(color: AppColors.muted),
              ),
            const SizedBox(height: 16),
            if (ratings.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final entry in ratings.entries)
                    Tag(
                      '${tr(entry.key)}  ${(entry.value as num).toStringAsFixed(1)}',
                      icon: sportIcon(entry.key),
                      color: AppColors.violet,
                    ),
                ],
              ),
            if (myId != null && id != myId) _AddFriend(id: id),
          ],
        );
      },
    ),
  );
}

/// Hidden for people who are friends already.
class _AddFriend extends StatelessWidget {
  const _AddFriend({required this.id});
  final String id;

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: AppRepository.instance.friendships(),
        builder: (context, snapshot) {
          final link = snapshot.data?.docs
              .where(
                (doc) => (doc.data()['members'] as List?)?.contains(id) == true,
              )
              .firstOrNull
              ?.data();
          if (snapshot.connectionState == ConnectionState.waiting ||
              link?['status'] == 'accepted') {
            return const SizedBox.shrink();
          }
          return Padding(
            padding: const EdgeInsets.only(top: 20),
            child: PrimaryButton(
              label: link == null ? 'Add friend' : 'Friend request sent.',
              icon: Icons.person_add_alt_rounded,
              onPressed: link != null
                  ? null
                  : () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final navigator = Navigator.of(context);
                      var note = 'Friend request sent.';
                      try {
                        await AppRepository.instance.sendFriendRequest(id);
                      } catch (error) {
                        note = plainError(error);
                      }
                      navigator.pop();
                      messenger.showSnackBar(SnackBar(content: Text(note)));
                    },
            ),
          );
        },
      );
}

const _positions = <String, List<String>>{
  'Football': ['Goalkeeper', 'Defender', 'Midfielder', 'Striker'],
  'Basketball': ['Guard', 'Forward', 'Center'],
  'Volleyball': ['Setter', 'Libero', 'Hitter'],
};
const _sizes = <String, int>{
  'Football': 10,
  'Basketball': 10,
  'Padel': 4,
  'Tennis': 2,
  'Volleyball': 12,
  'Running': 15,
  'Cycling': 15,
};

/// Create a game on one page: sport, time, place, players.
class CreateMatchScreen extends StatefulWidget {
  const CreateMatchScreen({super.key, this.sport, this.day, this.again});
  final String? sport;
  final DateTime? day;
  final OpenMatch? again;

  @override
  State<CreateMatchScreen> createState() => _CreateMatchScreenState();
}

class _CreateMatchScreenState extends State<CreateMatchScreen> {
  late String _sport = widget.again?.sport ?? widget.sport ?? 'Basketball';
  late DateTime _start = _firstStart();
  late int _capacity = widget.again?.capacity ?? _sizes[_sport] ?? 10;
  late String _skill = widget.again?.skill ?? 'Open to all';
  late String _audience = widget.again?.audience ?? 'everyone';
  late bool _ranked = widget.again?.ranked ?? false;
  String _lookingFor = '';
  Court? _court;
  List<Court>? _courts;
  String? _courtError;
  bool _canHostAnywhere = false;
  bool _hostPlays = false;
  int _price = 5;
  int _minutes = 60;
  AppLocation? _spot;
  final _phone = TextEditingController();
  bool _anywhere = false;
  bool _busy = false;
  final _title = TextEditingController();
  final _place = TextEditingController();
  final _distance = TextEditingController();
  final _notes = TextEditingController();

  bool get _outdoors => _sport == 'Running' || _sport == 'Cycling';
  bool get _noCourt => _outdoors || _anywhere;
  bool get _ownPlace => !_outdoors && _anywhere;

  DateTime _firstStart() {
    final now = DateTime.now();
    if (widget.again?.startUtc case final DateTime last) {
      var next = last;
      while (!next.isAfter(now)) {
        next = DateTime(
          next.year,
          next.month,
          next.day + 7,
          next.hour,
          next.minute,
        );
      }
      return next;
    }
    final day = widget.day ?? now;
    final evening = DateTime(day.year, day.month, day.day, 19);
    return evening.isAfter(now)
        ? evening
        : DateTime(now.year, now.month, now.day + 1, 19);
  }

  @override
  void initState() {
    super.initState();
    _title.text = widget.again?.title ?? '';
    if (_outdoors) _place.text = widget.again?.court ?? '';
    AppRepository.instance
        .canCreateExternalMatches()
        .then((value) {
          if (mounted) setState(() => _canHostAnywhere = value);
        })
        .catchError((_) {});
    _loadCourts();
  }

  @override
  void dispose() {
    _title.dispose();
    _place.dispose();
    _phone.dispose();
    _distance.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _loadCourts() async {
    if (_outdoors) return;
    final sport = _sport, start = _start;
    setState(() {
      _courts = null;
      _courtError = null;
    });
    try {
      final courts = await courtsFor(sport, start);
      if (!mounted || sport != _sport || start != _start) return;
      setState(() {
        _courts = courts;
        _court =
            courts.where((c) => c.id == _court?.id).firstOrNull ??
            courts.where((c) => c.name == widget.again?.court).firstOrNull ??
            courts.firstOrNull;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _courts = const [];
          _court = null;
          _courtError = plainError(error);
        });
      }
    }
  }

  void _pickSport(String sport) {
    setState(() {
      _sport = sport;
      _capacity = _sizes[sport] ?? 10;
      _lookingFor = '';
      _court = null;
      if (_outdoors) _ranked = false;
    });
    _loadCourts();
  }

  void _pickStart(DateTime start) {
    setState(() => _start = start);
    _loadCourts();
  }

  String get _autoTitle => _outdoors
      ? '${DateFormat('EEEE').format(_start)} ${_sport == 'Running' ? 'run' : 'ride'}'
      : '${DateFormat('EEEE').format(_start)} ${_sport.toLowerCase()}';

  Future<void> _publish() async {
    if (_noCourt && _place.text.trim().length < 3) {
      showNote(context, 'Write where players should meet.');
      return;
    }
    if (_outdoors &&
        _distance.text.trim().isEmpty &&
        _notes.text.trim().isEmpty) {
      showNote(context, 'Add the distance or a note about the route.');
      return;
    }
    if (_ownPlace &&
        !_canHostAnywhere &&
        _phone.text.replaceAll(RegExp(r'[^0-9]'), '').length < 9) {
      showNote(
        context,
        'Write your phone number. We call to confirm the game.',
      );
      return;
    }
    setState(() => _busy = true);
    final title = _title.text.trim().isEmpty ? _autoTitle : _title.text.trim();
    try {
      final result = await callServer(
        _noCourt ? 'createExternalMatch' : 'createMatch',
        {
          'title': title,
          'sport': _sport,
          'type': _ranked ? 'Competitive' : 'Casual',
          'capacity': _capacity,
          'skill': _skill,
          'startUtc': _start.toUtc().toIso8601String(),
          'audience': _audience,
          'lookingFor': _lookingFor,
          if (widget.again != null) 'rematchOf': widget.again!.id,
          if (_noCourt) ...{
            'venueNote': _place.text.trim(),
            'activityDistance': _distance.text.trim(),
            'activityNotes': _notes.text.trim(),
            if (_outdoors)
              'communityGroupId': _sport.toLowerCase()
            else ...{
              'priceMinor': _price * 100,
              'durationMinutes': _minutes,
              'hostPlays': _hostPlays,
              'phone': _phone.text.trim(),
              if (_spot case final AppLocation spot) ...{
                'latitude': spot.latitude,
                'longitude': spot.longitude,
              },
            },
          } else
            'courtId': _court!.id,
        },
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      showNote(
        context,
        result['pending'] == true
            ? 'Sent. We will tell you when it is approved.'
            : 'Your game is live. Invite your friends.',
      );
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) =>
              MatchDetailsScreen(matchId: result['matchId'].toString()),
        ),
      );
    } catch (error) {
      if (mounted) {
        setState(() => _busy = false);
        showNote(context, plainError(error));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    final price = _noCourt || _court == null
        ? null
        : _court!.effectiveHourlyRateMinor(_start.hour);
    return Scaffold(
      body: AppScrollPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageTopBar(
              title: widget.again == null ? 'Create a game' : 'Play again',
              onBack: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 14),
            EdgeStrip(
              height: 44,
              children: [
                for (final sport in kGameSports)
                  SportChip(
                    label: sport,
                    icon: sportIcon(sport),
                    selected: _sport == sport,
                    onTap: () => _pickSport(sport),
                  ),
              ],
            ),
            const _Head('When'),
            EdgeStrip(
              height: 44,
              children: [
                for (var i = 0; i < 14; i++)
                  Builder(
                    builder: (context) {
                      final day = DateTime(
                        today.year,
                        today.month,
                        today.day + i,
                      );
                      return SportChip(
                        label: i == 0
                            ? 'Today'
                            : i == 1
                            ? 'Tomorrow'
                            : DateFormat('EEE d').format(day),
                        selected: DateUtils.isSameDay(day, _start),
                        onTap: () => _pickStart(
                          DateTime(
                            day.year,
                            day.month,
                            day.day,
                            _start.hour,
                            _start.minute,
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
            const SizedBox(height: 10),
            _TimeStrip(start: _start, onPick: _pickStart),
            const _Head('Where'),
            if (!_outdoors) ...[
              SegmentBar(
                labels: const ['Book a court', 'My own place'],
                index: _anywhere ? 1 : 0,
                onChanged: (i) => setState(() => _anywhere = i == 1),
              ),
              const SizedBox(height: 12),
            ],
            if (_noCourt) ...[
              AppTextField(
                controller: _place,
                label: _outdoors ? 'Meeting point' : 'Court or address',
                icon: Icons.place_outlined,
              ),
              if (_ownPlace) ..._ownPlaceFields(),
              if (_outdoors) ...[
                const SizedBox(height: 10),
                AppTextField(
                  controller: _distance,
                  label: 'Distance, for example 5 km',
                  icon: Icons.straighten_rounded,
                ),
                const SizedBox(height: 10),
                AppTextField(
                  controller: _notes,
                  label: 'Pace and route notes',
                  icon: Icons.notes_rounded,
                  textCapitalization: TextCapitalization.sentences,
                ),
              ],
            ] else
              _courtList(),
            const _Head('Who'),
            CardBox(
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: Text('Players', style: display(15))),
                      CounterButton(
                        icon: Icons.remove_rounded,
                        tooltip: tr('Less'),
                        onTap: _capacity <= 2
                            ? null
                            : () => setState(() => _capacity--),
                      ),
                      SizedBox(
                        width: 54,
                        child: Text(
                          '$_capacity',
                          textAlign: TextAlign.center,
                          style: display(20),
                        ),
                      ),
                      CounterButton(
                        icon: Icons.add_rounded,
                        tooltip: tr('More'),
                        onTap: _capacity >= 30
                            ? null
                            : () => setState(() => _capacity++),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SpotMeter(
                    joined: _ownPlace && !_hostPlays ? 0 : 1,
                    capacity: _capacity,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            EdgeStrip(
              height: 44,
              children: [
                for (final level in const [
                  'Open to all',
                  'Beginner',
                  'Intermediate',
                  'Advanced',
                  'Competitive',
                ])
                  SportChip(
                    label: level,
                    selected: _skill == level,
                    onTap: () => setState(() => _skill = level),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            EdgeStrip(
              height: 44,
              children: [
                for (final (value, label, icon) in const [
                  ('everyone', 'Everyone', Icons.groups_rounded),
                  ('women', 'Women only', Icons.female_rounded),
                  ('mixed', 'Mixed', Icons.wc_rounded),
                ])
                  SportChip(
                    label: label,
                    icon: icon,
                    selected: _audience == value,
                    onTap: () => setState(() => _audience = value),
                  ),
              ],
            ),
            if (_positions[_sport] case final List<String> positions) ...[
              const _Head('Missing someone special?'),
              EdgeStrip(
                height: 44,
                children: [
                  for (final position in positions)
                    SportChip(
                      label: position,
                      selected: _lookingFor == position,
                      onTap: () => setState(
                        () => _lookingFor = _lookingFor == position
                            ? ''
                            : position,
                      ),
                    ),
                ],
              ),
            ],
            if (!_outdoors) ...[
              const SizedBox(height: 16),
              CardBox(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: _ranked,
                  activeTrackColor: AppColors.ink,
                  onChanged: (value) => setState(() => _ranked = value),
                  title: Text('Ranked game', style: display(15)),
                  subtitle: Text(
                    "The result changes every player's rating.",
                    style: TextStyle(color: AppColors.muted),
                  ),
                ),
              ),
            ],
            const _Head('Name'),
            TextField(
              controller: _title,
              maxLength: 60,
              decoration: InputDecoration(
                hintText: tr(_autoTitle),
                counterText: '',
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BottomBar(
        title: _ownPlace
            ? _price == 0
                  ? 'Free'
                  : money(_price * 100, 'JOD')
            : price == null
            ? null
            : money((price / _capacity).round(), _court!.currency),
        subtitle: 'per player',
        child: PrimaryButton(
          label: _ownPlace && !_canHostAnywhere
              ? 'Send for approval'
              : 'Publish game',
          busy: _busy,
          onPressed: _noCourt || _court != null ? _publish : null,
        ),
      ),
    );
  }

  /// What a court owner or organiser adds for a game at their own place.
  List<Widget> _ownPlaceFields() => [
    const SizedBox(height: 10),
    SecondaryButton(
      label: _spot == null ? 'Add the location' : 'Location added',
      icon: _spot == null
          ? Icons.add_location_alt_outlined
          : Icons.check_rounded,
      onPressed: () async {
        FocusScope.of(context).unfocus();
        final spot = await Navigator.of(context).push<AppLocation>(
          MaterialPageRoute(
            builder: (_) => const LocationPickerScreen(selectForResult: true),
          ),
        );
        if (spot != null && mounted) setState(() => _spot = spot);
      },
    ),
    const SizedBox(height: 14),
    SegmentBar(
      labels: const ['1 hour', '1.5 hours', '2 hours'],
      index: _minutes ~/ 30 - 2,
      onChanged: (i) => setState(() => _minutes = (i + 2) * 30),
    ),
    const _Head('Price per player'),
    CardBox(
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Cash at the court',
              style: TextStyle(color: AppColors.muted),
            ),
          ),
          CounterButton(
            icon: Icons.remove_rounded,
            tooltip: tr('Less'),
            onTap: _price == 0 ? null : () => setState(() => _price--),
          ),
          SizedBox(
            width: 84,
            child: Text(
              _price == 0 ? 'Free' : money(_price * 100, 'JOD'),
              textAlign: TextAlign.center,
              style: display(17),
            ),
          ),
          CounterButton(
            icon: Icons.add_rounded,
            tooltip: tr('More'),
            onTap: _price == 100 ? null : () => setState(() => _price++),
          ),
        ],
      ),
    ),
    const SizedBox(height: 10),
    CardBox(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        value: _hostPlays,
        activeTrackColor: AppColors.ink,
        onChanged: (value) => setState(() => _hostPlays = value),
        title: Text('I am playing too', style: display(15)),
      ),
    ),
    if (!_canHostAnywhere) ...[
      const SizedBox(height: 10),
      AppTextField(
        controller: _phone,
        label: 'Your phone number',
        icon: Icons.phone_outlined,
        keyboardType: TextInputType.phone,
      ),
      const SizedBox(height: 6),
      Text(
        'Only PlayUp sees it, to confirm the game with you.',
        style: TextStyle(color: AppColors.muted),
      ),
    ],
  ];

  Widget _courtList() {
    if (_courtError != null) {
      return Column(
        children: [
          ErrorBanner(message: _courtError!),
          const SizedBox(height: 10),
          SecondaryButton(label: 'Try again', onPressed: _loadCourts),
        ],
      );
    }
    if (_courts == null) return const LoadingBlock(height: 84);
    if (_courts!.isEmpty) {
      return CardBox(
        child: Text(
          'No court is free at this time. Try another hour or day.',
          style: TextStyle(color: AppColors.muted),
        ),
      );
    }
    return Column(
      children: [
        for (final court in _courts!)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: CardBox(
              padding: const EdgeInsets.all(10),
              borderColor: _court?.id == court.id ? AppColors.violet : null,
              onTap: () => setState(() => _court = court),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(courtRadius),
                    child: SizedBox.square(
                      dimension: 62,
                      child: SportPicture(
                        url: courtImage(court),
                        sport: court.sport,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(court.name, style: display(14.5)),
                        const SizedBox(height: 3),
                        Text(
                          courtPlace(court),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${court.currency} ${(court.effectiveHourlyRateMinor(_start.hour) / 100).toStringAsFixed(0)}',
                    style: display(14),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Head extends StatelessWidget {
  const _Head(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Text(text, style: display(17)),
  );
}

/// Half-hour start times, opened at the chosen one.
class _TimeStrip extends StatefulWidget {
  const _TimeStrip({required this.start, required this.onPick});
  final DateTime start;
  final ValueChanged<DateTime> onPick;

  @override
  State<_TimeStrip> createState() => _TimeStripState();
}

class _TimeStripState extends State<_TimeStrip> {
  static const _width = 102.0;
  late final _scroll = ScrollController(
    initialScrollOffset:
        ((widget.start.hour - 6) * 2 - 1).clamp(0, 32) * _width,
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 44,
    child: ListView.builder(
      controller: _scroll,
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      itemExtent: _width,
      itemCount: 36,
      itemBuilder: (context, i) {
        final time = DateTime(
          widget.start.year,
          widget.start.month,
          widget.start.day,
          6 + i ~/ 2,
          i.isOdd ? 30 : 0,
        );
        final past = !time.isAfter(DateTime.now());
        return Opacity(
          opacity: past ? .4 : 1,
          child: SportChip(
            label: DateFormat('h:mm a').format(time),
            selected: time == widget.start,
            onTap: past ? null : () => widget.onPick(time),
          ),
        );
      },
    ),
  );
}
