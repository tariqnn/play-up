import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import 'catalog.dart';
import 'design_system.dart';
import 'game_screen.dart';
import 'games.dart';
import 'games_domain.dart';
import 'kit.dart';
import 'main.dart';
import 'ui.dart';

int _pointsOf(String value) =>
    int.tryParse(value.replaceAll(RegExp('[^0-9]'), '')) ?? 0;

class RewardsScreen extends StatefulWidget {
  const RewardsScreen({super.key});

  @override
  State<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends State<RewardsScreen> {
  final _offers = CatalogService.instance.offers();
  final _me = AppRepository.instance.currentUserDoc();
  int _tab = 0;

  @override
  Widget build(BuildContext context) => StreamBuilder<Map<String, dynamic>>(
    stream: _me,
    builder: (context, snapshot) {
      final points = (snapshot.data?['points'] as num?)?.toInt() ?? 0;
      return AppScrollPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageTopBar(
              title: 'Points and rewards',
              onBack: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: AppColors.nightGradient,
                borderRadius: BorderRadius.circular(26),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Your points',
                    style: TextStyle(color: Color(0xFFCBD2EE)),
                  ),
                  Text(
                    formatThousands(points),
                    style: display(44, color: AppColors.lime),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Win a game: 40 points. Play a game: 20 points.',
                    style: TextStyle(color: Colors.white, height: 1.4),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            SegmentBar(
              labels: [tr('Rewards'), tr('My coupons'), tr('History')],
              index: _tab,
              onChanged: (i) => setState(() => _tab = i),
            ),
            const SizedBox(height: 16),
            switch (_tab) {
              0 => _Offers(stream: _offers, points: points),
              1 => const _Coupons(),
              _ => const _History(),
            },
          ],
        ),
      );
    },
  );
}

class _Offers extends StatelessWidget {
  const _Offers({required this.stream, required this.points});
  final Stream<List<Offer>> stream;
  final int points;

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Offer>>(
    stream: stream,
    builder: (context, snapshot) {
      if (!snapshot.hasData && !snapshot.hasError) {
        return const LoadingBlock(height: 180);
      }
      final offers = snapshot.data ?? const <Offer>[];
      if (offers.isEmpty) {
        return EmptyState(
          icon: Icons.redeem_rounded,
          title: 'Rewards are coming',
          message: 'Keep playing. Your points stay in your account.',
          action: 'See open games',
          onTap: () => openPage(context, const Scaffold(body: PlayScreen())),
        );
      }
      return Column(
        children: [
          for (final offer in offers)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _OfferTile(offer: offer, points: points),
            ),
        ],
      );
    },
  );
}

class _OfferTile extends StatelessWidget {
  const _OfferTile({required this.offer, required this.points});
  final Offer offer;
  final int points;

  @override
  Widget build(BuildContext context) {
    final cost = _pointsOf(offer.points);
    final missing = cost - points;
    return CardBox(
      onTap: () => openPage(context, OfferDetailsScreen(offer: offer)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: AppColors.raised,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(Icons.redeem_rounded, color: AppColors.violet),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      offer.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      offer.partner,
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(formatThousands(cost), style: display(18)),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              minHeight: 7,
              value: cost == 0 ? 1 : (points / cost).clamp(0.0, 1.0),
              backgroundColor: AppColors.raised,
              color: missing > 0 ? AppColors.violet : AppColors.green,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            missing > 0
                ? '${formatThousands(missing)} points to go'
                : 'You can take it now',
            style: TextStyle(
              color: missing > 0 ? AppColors.muted : AppColors.green,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class OfferDetailsScreen extends StatefulWidget {
  const OfferDetailsScreen({super.key, required this.offer});
  final Offer offer;

  @override
  State<OfferDetailsScreen> createState() => _OfferDetailsScreenState();
}

class _OfferDetailsScreenState extends State<OfferDetailsScreen> {
  bool _busy = false;

  Future<void> _take() async {
    final offer = widget.offer;
    final sure = await askFirst(
      context,
      title: 'Take this reward?',
      message: '${offer.points} points will leave your account.',
      yes: 'Take it',
    );
    if (!sure || !mounted) return;
    setState(() => _busy = true);
    try {
      final result = await AppRepository.instance.redeemOffer(offer.id);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => CouponScreen(
            title: offer.title,
            partner: offer.partner,
            code: result['code'].toString(),
          ),
        ),
      );
    } catch (error) {
      if (mounted) showNote(context, plainError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<Map<String, dynamic>>(
    stream: AppRepository.instance.currentUserDoc(),
    builder: (context, snapshot) {
      final offer = widget.offer;
      final points = (snapshot.data?['points'] as num?)?.toInt() ?? 0;
      final missing = _pointsOf(offer.points) - points;
      return Scaffold(
        bottomNavigationBar: BottomBar(
          title: offer.points,
          subtitle: 'points',
          child: PrimaryButton(
            label: missing > 0
                ? '${formatThousands(missing)} points to go'
                : 'Take reward',
            busy: _busy,
            onPressed: missing > 0 ? null : _take,
          ),
        ),
        body: AppScrollPage(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PageTopBar(
                title: 'Reward',
                onBack: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 18),
              Container(
                height: 170,
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: AppColors.brandGradient,
                  borderRadius: BorderRadius.circular(26),
                ),
                child: const Icon(
                  Icons.redeem_rounded,
                  color: Colors.white,
                  size: 72,
                ),
              ),
              const SizedBox(height: 20),
              Text(offer.title, style: display(25)),
              const SizedBox(height: 4),
              Text(
                offer.partner,
                style: TextStyle(color: AppColors.muted, fontSize: 16),
              ),
              const SizedBox(height: 18),
              const Text(
                'Take the reward, then show its code to the staff when you arrive. One per player.',
                style: TextStyle(height: 1.5, fontSize: 15.5),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// The code staff scan or type in.
class CouponScreen extends StatelessWidget {
  const CouponScreen({
    super.key,
    required this.title,
    required this.partner,
    required this.code,
  });
  final String title;
  final String partner;
  final String code;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: AppScrollPage(
      child: Column(
        children: [
          PageTopBar(
            title: 'Your coupon',
            onBack: () => Navigator.of(context).pop(),
          ),
          const SizedBox(height: 24),
          CardBox(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Text(title, textAlign: TextAlign.center, style: display(22)),
                const SizedBox(height: 4),
                Text(
                  partner,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.muted),
                ),
                const SizedBox(height: 22),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: QrImageView(
                    data: code,
                    size: 190,
                    padding: EdgeInsets.zero,
                  ),
                ),
                const SizedBox(height: 18),
                SelectableText(code, style: display(20)),
                const SizedBox(height: 6),
                Text(
                  'Show this to the staff.',
                  style: TextStyle(color: AppColors.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Coupons extends StatelessWidget {
  const _Coupons();

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('redemptions')
            .where('userId', isEqualTo: FirebaseAuth.instance.currentUser?.uid)
            .snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData && !snapshot.hasError) {
            return const LoadingBlock(height: 120);
          }
          final coupons = snapshot.data?.docs ?? const [];
          if (coupons.isEmpty) {
            return Text(
              'Rewards you take appear here with their code.',
              style: TextStyle(color: AppColors.muted),
            );
          }
          return Column(
            children: [
              for (final doc in coupons)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _CouponTile(coupon: doc.data()),
                ),
            ],
          );
        },
      );
}

class _CouponTile extends StatelessWidget {
  const _CouponTile({required this.coupon});
  final Map<String, dynamic> coupon;

  @override
  Widget build(BuildContext context) {
    final title = (coupon['title'] ?? 'Reward').toString();
    final partner = (coupon['partner'] ?? 'PlayUp').toString();
    final code = (coupon['code'] ?? '').toString();
    final active = (coupon['status'] ?? 'active') == 'active';
    return CardBox(
      onTap: active && code.isNotEmpty
          ? () => openPage(
              context,
              CouponScreen(title: title, partner: partner, code: code),
            )
          : null,
      child: Row(
        children: [
          Icon(
            Icons.confirmation_number_outlined,
            color: active ? AppColors.violet : AppColors.muted,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(partner, style: TextStyle(color: AppColors.muted)),
              ],
            ),
          ),
          Tag(
            active ? 'Ready' : 'Used',
            color: active ? AppColors.green : AppColors.muted,
          ),
        ],
      ),
    );
  }
}

class _History extends StatelessWidget {
  const _History();

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: AppRepository.instance.pointsLedger(),
        builder: (context, snapshot) {
          if (!snapshot.hasData && !snapshot.hasError) {
            return const LoadingBlock(height: 120);
          }
          final rows = snapshot.data?.docs ?? const [];
          if (rows.isEmpty) {
            return Text(
              'Points you earn and spend appear here.',
              style: TextStyle(color: AppColors.muted),
            );
          }
          return CardBox(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              children: [
                for (final (i, doc) in rows.indexed) ...[
                  if (i > 0) Divider(height: 1, color: AppColors.line),
                  _HistoryRow(row: doc.data()),
                ],
              ],
            ),
          );
        },
      );
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.row});
  final Map<String, dynamic> row;

  @override
  Widget build(BuildContext context) {
    final delta = (row['delta'] as num? ?? 0).toInt();
    final at = (row['createdAt'] as Timestamp?)?.toDate();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (row['description'] ?? 'Points').toString(),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (at != null)
                  Text(
                    DateFormat('EEE d MMM').format(at),
                    style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                  ),
              ],
            ),
          ),
          Text(
            '${delta > 0 ? '+' : ''}$delta',
            textDirection: TextDirection.ltr,
            style: display(
              16,
              color: delta < 0 ? AppColors.danger : AppColors.green,
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ player card

/// A poster of the player's record that is shared as a picture.
class PlayerCardScreen extends StatefulWidget {
  const PlayerCardScreen({super.key});

  @override
  State<PlayerCardScreen> createState() => _PlayerCardScreenState();
}

class _PlayerCardScreenState extends State<PlayerCardScreen> {
  final _poster = GlobalKey();
  final _me = AppRepository.instance.currentUserDoc();
  bool _busy = false;

  Future<void> _share() async {
    setState(() => _busy = true);
    try {
      final box =
          _poster.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final picture = await box.toImage(pixelRatio: 3);
      final bytes = await picture.toByteData(format: ui.ImageByteFormat.png);
      picture.dispose();
      await SharePlus.instance.share(
        ShareParams(
          text: '${tr('Play with me on PlayUp')}: https://play-up.fit',
          files: [
            XFile.fromData(
              bytes!.buffer.asUint8List(),
              mimeType: 'image/png',
              name: 'playup-card.png',
            ),
          ],
          fileNameOverrides: ['playup-card.png'],
        ),
      );
    } catch (error) {
      if (mounted) showNote(context, plainError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<Map<String, dynamic>>(
    stream: _me,
    builder: (context, snapshot) {
      final me = snapshot.data ?? const <String, dynamic>{};
      final ratings = <MapEntry<String, double>>[
        for (final entry
            in (me['ratings'] is Map ? me['ratings'] as Map : const {}).entries)
          MapEntry(entry.key.toString(), (entry.value as num).toDouble()),
      ]..sort((a, b) => b.value.compareTo(a.value));
      final best = ratings.firstOrNull;
      int n(String key) => (me[key] as num?)?.round() ?? 0;
      return Scaffold(
        bottomNavigationBar: BottomBar(
          child: PrimaryButton(
            label: 'Share',
            icon: Icons.ios_share_rounded,
            busy: _busy,
            onPressed: snapshot.hasData ? _share : null,
          ),
        ),
        body: AppScrollPage(
          child: Column(
            children: [
              PageTopBar(
                title: 'My player card',
                onBack: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 18),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: RepaintBoundary(
                  key: _poster,
                  child: _Poster(
                    name:
                        (me['displayName'] ??
                                FirebaseAuth
                                    .instance
                                    .currentUser
                                    ?.displayName ??
                                'Player')
                            .toString(),
                    city: (me['city'] ?? '').toString(),
                    photo: (me['photoUrl'] ?? '').toString(),
                    sport: best?.key ?? '',
                    rating: best?.value ?? 0,
                    facts: [
                      ('${n('matches')}', 'Games'),
                      ('${n('winRate')}%', 'Won'),
                      ('${n('reliability')}%', 'Shows up'),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _Poster extends StatelessWidget {
  const _Poster({
    required this.name,
    required this.city,
    required this.photo,
    required this.sport,
    required this.rating,
    required this.facts,
  });
  final String name;
  final String city;
  final String photo;
  final String sport;
  final double rating;
  final List<(String, String)> facts;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 4 / 5.3,
    child: Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: AppColors.nightGradient,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Stack(
        children: [
          const PositionedDirectional(
            end: -60,
            top: -30,
            child: Opacity(opacity: .22, child: PlayUpMark(size: 300)),
          ),
          Padding(
            padding: const EdgeInsets.all(26),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PlayUpName(size: 22, onDark: true),
                const Spacer(),
                Avatar(
                  name: name,
                  size: 92,
                  photoUrl: photo,
                  ring: AppColors.lime,
                ),
                const SizedBox(height: 16),
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: display(30, color: Colors.white),
                ),
                if (city.isNotEmpty)
                  Text(city, style: const TextStyle(color: Color(0xFFCBD2EE))),
                const SizedBox(height: 18),
                if (rating > 0)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        rating.toStringAsFixed(1),
                        style: display(54, color: AppColors.lime),
                      ),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(
                            '$sport · ${levelName(rating)}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    for (final (value, label) in facts)
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              value,
                              textDirection: TextDirection.ltr,
                              style: display(21, color: Colors.white),
                            ),
                            Text(
                              label,
                              style: const TextStyle(
                                color: Color(0xFFCBD2EE),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
