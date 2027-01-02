import 'package:intl/intl.dart' hide TextDirection;

import 'main.dart';
import 'ui.dart';

/// Games posted by courts and organisers. Players see one only after a yes.
class ReviewGamesScreen extends StatefulWidget {
  const ReviewGamesScreen({super.key});

  @override
  State<ReviewGamesScreen> createState() => _ReviewGamesScreenState();
}

class _ReviewGamesScreenState extends State<ReviewGamesScreen> {
  List<Map<String, dynamic>>? _games;
  String? _error, _busy;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final result = await callServer('listGamesToReview', {});
      if (!mounted) return;
      setState(() {
        _error = null;
        _games = [
          for (final game in result['games'] as List)
            Map<String, dynamic>.from(game as Map),
        ];
      });
    } catch (error) {
      if (mounted) setState(() => _error = plainError(error));
    }
  }

  Future<void> _answer(Map<String, dynamic> game, bool approve) async {
    if (!approve &&
        !await askFirst(
          context,
          title: 'Decline this game?',
          message: 'The organiser will be told.',
          yes: 'Decline',
        )) {
      return;
    }
    setState(() => _busy = game['id'].toString());
    try {
      await callServer('reviewGame', {
        'matchId': game['id'],
        'approve': approve,
      });
      if (!mounted) return;
      setState(() => _games!.remove(game));
      showNote(
        context,
        approve
            ? 'Approved. Players can see it now.'
            : 'Declined. The organiser was told.',
      );
    } catch (error) {
      if (mounted) showNote(context, plainError(error));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: AppScrollPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageTopBar(
            title: 'Games to approve',
            onBack: () => Navigator.of(context).pop(),
          ),
          const SizedBox(height: 14),
          if (_error != null) ...[
            ErrorBanner(message: _error!),
            const SizedBox(height: 10),
            SecondaryButton(label: 'Try again', onPressed: _load),
          ] else if (_games == null)
            const LoadingBlock(height: 200)
          else if (_games!.isEmpty)
            EmptyState(
              icon: Icons.fact_check_rounded,
              title: 'Nothing to approve',
              message: 'New games from courts and organisers appear here.',
              action: 'Go back',
              onTap: () => Navigator.of(context).pop(),
            )
          else
            for (final game in _games!) _card(game),
        ],
      ),
    ),
  );

  Widget _card(Map<String, dynamic> game) {
    final start = DateTime.parse(game['startUtc'].toString()).toLocal();
    final capacity = (game['capacity'] as num).toInt();
    final total = (game['totalMinor'] as num).toInt();
    final phone = (game['phone'] ?? '').toString();
    final busy = _busy == game['id'];
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: CardBox(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.asWritten(game['title'].toString(), style: display(17)),
            const SizedBox(height: 4),
            Text(
              'by ${game['hostName']}',
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 10),
            Text(DateFormat('EEE, d MMM · h:mm a').format(start)),
            Text.asWritten(game['place'].toString()),
            Text('$capacity players'),
            Text(
              total == 0 ? 'Free' : money((total / capacity).round(), 'JOD'),
              style: display(15),
            ),
            const SizedBox(height: 14),
            if (phone.isNotEmpty) ...[
              SecondaryButton(
                label: 'Call',
                icon: Icons.phone_outlined,
                onPressed: () =>
                    openLink(context, Uri(scheme: 'tel', path: phone)),
              ),
              const SizedBox(height: 10),
            ],
            Row(
              children: [
                Expanded(
                  child: SecondaryButton(
                    label: 'Decline',
                    onPressed: _busy != null
                        ? null
                        : () => _answer(game, false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PrimaryButton(
                    label: 'Approve',
                    busy: busy,
                    onPressed: _busy != null ? null : () => _answer(game, true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
