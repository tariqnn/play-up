import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:share_plus/share_plus.dart';

import 'booking_presentation.dart';
import 'design_system.dart';
import 'game_screen.dart' show BottomBar;
import 'games.dart';
import 'games_domain.dart';
import 'kit.dart';
import 'main.dart';
import 'ui.dart';

String money(int minor, String currency) =>
    '$currency ${(minor / 100).toStringAsFixed(minor % 100 == 0 ? 0 : 2)}';

String timeRange(DateTime start, DateTime end) =>
    '${DateFormat('h:mm a').format(start)} - ${DateFormat('h:mm a').format(end)}';

/// Pick a day, a length and a free start time.
class SlotSelectionScreen extends StatefulWidget {
  const SlotSelectionScreen({super.key, required this.court});
  final Court court;

  @override
  State<SlotSelectionScreen> createState() => _SlotSelectionScreenState();
}

class _SlotSelectionScreenState extends State<SlotSelectionScreen> {
  late DateTime _day = DateUtils.dateOnly(DateTime.now());
  int _minutes = 60;
  DateTime? _start;
  Set<int>? _taken;
  String? _error;

  Court get court => widget.court;

  @override
  void initState() {
    super.initState();
    // Late in the evening there is nothing left today, so start tomorrow.
    if (DateTime.now().hour >= court.closingHour - 1) _day = _plus(_day, 1);
    _load();
  }

  DateTime _plus(DateTime day, int days) =>
      DateTime(day.year, day.month, day.day + days);

  Future<void> _load() async {
    final day = _day;
    setState(() {
      _taken = null;
      _error = null;
      _start = null;
    });
    try {
      final taken = await AppRepository.instance.unavailableCourtSlotStarts(
        courtId: court.id,
        rangeStartUtc: day.toUtc(),
        rangeEndUtc: _plus(day, 1).toUtc(),
      );
      if (mounted && day == _day) setState(() => _taken = taken);
    } catch (error) {
      if (mounted && day == _day) setState(() => _error = plainError(error));
    }
  }

  DateTime _at(int halfHour) =>
      DateTime(_day.year, _day.month, _day.day, 0, halfHour * 30);

  bool _free(DateTime start) {
    final end = start.add(Duration(minutes: _minutes));
    if (!start.isAfter(DateTime.now()) ||
        end.isAfter(_at(court.closingHour * 2))) {
      return false;
    }
    for (
      var t = start;
      t.isBefore(end);
      t = t.add(const Duration(minutes: 30))
    ) {
      if (_taken!.contains(t.millisecondsSinceEpoch)) return false;
    }
    return true;
  }

  int _price(DateTime start) =>
      court.effectiveHourlyRateMinor(start.hour) * _minutes ~/ 60;

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    final start = _start;
    return Scaffold(
      body: AppScrollPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageTopBar(
              title: court.name,
              onBack: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 76,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                itemCount: 14,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) => _DayTile(
                  day: _plus(today, i),
                  selected: _plus(today, i) == _day,
                  onTap: () {
                    _day = _plus(today, i);
                    _load();
                  },
                ),
              ),
            ),
            const SizedBox(height: 16),
            SegmentBar(
              labels: const ['1 hour', '1.5 hours', '2 hours'],
              index: _minutes ~/ 30 - 2,
              onChanged: (i) => setState(() {
                _minutes = 60 + i * 30;
                if (_start != null && !_free(_start!)) _start = null;
              }),
            ),
            const SizedBox(height: 6),
            if (_error != null) ...[
              const SizedBox(height: 14),
              ErrorBanner(message: _error!),
              const SizedBox(height: 10),
              SecondaryButton(label: 'Try again', onPressed: _load),
            ] else if (_taken == null)
              const Padding(
                padding: EdgeInsets.only(top: 14),
                child: LoadingBlock(height: 300),
              )
            else
              ..._parts(),
          ],
        ),
      ),
      bottomNavigationBar: BottomBar(
        title: start == null ? null : money(_price(start), court.currency),
        subtitle: start == null
            ? null
            : timeRange(start, start.add(Duration(minutes: _minutes))),
        child: PrimaryButton(
          label: start == null ? 'Choose a time' : 'Continue',
          onPressed: start == null
              ? null
              : () => openPage(
                  context,
                  BookingSetupScreen(
                    court: court,
                    startUtc: start.toUtc(),
                    endUtc: start.add(Duration(minutes: _minutes)).toUtc(),
                  ),
                ),
        ),
      ),
    );
  }

  List<Widget> _parts() {
    final sections = <Widget>[];
    var anyFree = false;
    for (final (name, from, to) in const [
      ('Morning', 0, 24),
      ('Afternoon', 24, 34),
      ('Evening', 34, 48),
    ]) {
      final slots = [
        for (var i = from; i < to; i++)
          if (i >= court.openingHour * 2 && i < court.closingHour * 2 - 1)
            _at(i),
      ].where((time) => time.isAfter(DateTime.now())).toList();
      if (slots.isEmpty) continue;
      anyFree = anyFree || slots.any(_free);
      sections.addAll([
        const SizedBox(height: 20),
        Text(name, style: display(16)),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, box) {
            final width = (box.maxWidth - 16) / 3;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final time in slots)
                  _SlotTile(
                    width: width,
                    time: time,
                    free: _free(time),
                    peak: court.isPeakHour(time.hour),
                    price: money(_price(time), court.currency),
                    selected: _start == time,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _start = time);
                    },
                  ),
              ],
            );
          },
        ),
      ]);
    }
    if (!anyFree) {
      return [
        const SizedBox(height: 20),
        EmptyState(
          icon: Icons.event_busy_rounded,
          title: 'Nothing free on this day',
          message: 'Try the next day or a shorter time.',
          action: 'Next day',
          onTap: () {
            _day = _plus(_day, 1);
            _load();
          },
        ),
      ];
    }
    if (court.hasPeakPricing) {
      sections.addAll([
        const SizedBox(height: 14),
        Row(
          children: [
            Icon(Icons.bolt_rounded, size: 16, color: AppColors.muted),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                'Busy hours cost a little more.',
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
            ),
          ],
        ),
      ]);
    }
    return sections;
  }
}

class _DayTile extends StatelessWidget {
  const _DayTile({
    required this.day,
    required this.selected,
    required this.onTap,
  });
  final DateTime day;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      color: selected ? AppColors.violetFill : AppColors.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: SizedBox(
          width: 64,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FittedBox(
                child: Text(
                  DateUtils.isSameDay(day, DateTime.now())
                      ? 'Today'
                      : DateFormat('EEE').format(day),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : AppColors.muted,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '${day.day}',
                style: display(
                  20,
                  color: selected ? Colors.white : AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _SlotTile extends StatelessWidget {
  const _SlotTile({
    required this.width,
    required this.time,
    required this.free,
    required this.peak,
    required this.price,
    required this.selected,
    required this.onTap,
  });
  final double width;
  final DateTime time;
  final bool free, peak, selected;
  final String price;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: free,
    selected: selected,
    child: Material(
      color: selected
          ? AppColors.violetFill
          : free
          ? AppColors.surface
          : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: BorderSide(
          color: selected ? AppColors.violetFill : AppColors.line,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: free ? onTap : null,
        child: SizedBox(
          width: width,
          height: 62,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                DateFormat('h:mm a').format(time),
                style:
                    display(
                      14,
                      color: selected
                          ? Colors.white
                          : free
                          ? AppColors.ink
                          : AppColors.muted,
                    ).copyWith(
                      decoration: free ? null : TextDecoration.lineThrough,
                    ),
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (free && peak)
                    Icon(
                      Icons.bolt_rounded,
                      size: 13,
                      color: selected ? Colors.white : AppColors.muted,
                    ),
                  Text(
                    free ? price : 'Taken',
                    style: TextStyle(
                      fontSize: 12,
                      color: selected ? Colors.white : AppColors.muted,
                    ),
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

/// Who plays, how to pay and the final price, on one page.
class BookingSetupScreen extends StatefulWidget {
  const BookingSetupScreen({
    super.key,
    required this.court,
    required this.startUtc,
    required this.endUtc,
  });
  final Court court;
  final DateTime startUtc;
  final DateTime endUtc;

  @override
  State<BookingSetupScreen> createState() => _BookingSetupScreenState();
}

class _BookingSetupScreenState extends State<BookingSetupScreen> {
  bool _open = false;
  late int _players = switch (widget.court.sport.toLowerCase()) {
    'padel' => 4,
    'tennis' => 2,
    'volleyball' => 12,
    _ => 10,
  };
  Map<String, dynamic>? _quote;
  String? _quoteError;
  String? _code;
  String? _codeError;
  bool _checking = true;
  bool _busy = false;
  final _promotion = TextEditingController();

  @override
  void initState() {
    super.initState();
    _check();
  }

  @override
  void dispose() {
    _promotion.dispose();
    super.dispose();
  }

  Future<void> _check({String? code}) async {
    setState(() {
      _checking = true;
      _quoteError = null;
      _codeError = null;
    });
    try {
      final quote = await AppRepository.instance.quoteBooking(
        court: widget.court,
        startUtc: widget.startUtc,
        endUtc: widget.endUtc,
        promotionCode: code,
      );
      if (!mounted) return;
      setState(() {
        _quote = quote;
        _code = quote['promotionCode']?.toString();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        if (code == null) {
          _quoteError = plainError(error);
        } else {
          _codeError = plainError(error);
        }
      });
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _confirm() async {
    setState(() => _busy = true);
    try {
      final bookingId = await AppRepository.instance.createBooking(
        court: widget.court,
        matchmaking: _open,
        startUtc: widget.startUtc,
        endUtc: widget.endUtc,
        playerCapacity: _players,
        promotionCode: _code,
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => BookingConfirmationScreen(
            bookingId: bookingId,
            court: widget.court,
            startUtc: widget.startUtc,
            endUtc: widget.endUtc,
          ),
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
    final start = widget.startUtc.toLocal(), end = widget.endUtc.toLocal();
    final currency = (_quote?['currency'] ?? widget.court.currency).toString();
    final total = (_quote?['totalMinor'] as num?)?.toInt();
    final discount = (_quote?['discountMinor'] as num?)?.toInt() ?? 0;
    return Scaffold(
      body: AppScrollPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageTopBar(
              title: 'Your booking',
              onBack: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 12),
            _CourtSummary(court: widget.court, start: start, end: end),
            const SizedBox(height: 22),
            Text('Who is playing?', style: display(17)),
            const SizedBox(height: 10),
            for (final (open, icon, title, text) in const [
              (
                false,
                Icons.lock_outline_rounded,
                'Just my group',
                'Only people you invite can join.',
              ),
              (
                true,
                Icons.public_rounded,
                'Open to other players',
                'Anyone at your level can take a free spot.',
              ),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: CardBox(
                  padding: const EdgeInsets.all(14),
                  borderColor: _open == open ? AppColors.violet : null,
                  onTap: () => setState(() => _open = open),
                  child: Row(
                    children: [
                      Icon(
                        icon,
                        color: _open == open
                            ? AppColors.violet
                            : AppColors.muted,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: display(14.5)),
                            Text(
                              text,
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            CardBox(
              padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
              child: Row(
                children: [
                  Expanded(child: Text('Players', style: display(14.5))),
                  CounterButton(
                    icon: Icons.remove_rounded,
                    tooltip: tr('Less'),
                    onTap: _players <= (_open ? 2 : 1)
                        ? null
                        : () => setState(() => _players--),
                  ),
                  SizedBox(
                    width: 52,
                    child: Text(
                      '$_players',
                      textAlign: TextAlign.center,
                      style: display(19),
                    ),
                  ),
                  CounterButton(
                    icon: Icons.add_rounded,
                    tooltip: tr('More'),
                    onTap: _players >= 30
                        ? null
                        : () => setState(() => _players++),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Text('Price', style: display(17)),
            const SizedBox(height: 10),
            if (_quoteError != null) ...[
              ErrorBanner(message: _quoteError!),
              const SizedBox(height: 10),
              SecondaryButton(label: 'Try again', onPressed: _check),
            ] else
              CardBox(
                child: Column(
                  children: [
                    DetailRow(
                      label: 'Court',
                      value: _quote == null
                          ? '...'
                          : money(
                              (_quote!['subtotalMinor'] as num).toInt(),
                              currency,
                            ),
                    ),
                    if (discount > 0)
                      DetailRow(
                        label: 'Discount',
                        value: '-${money(discount, currency)}',
                      ),
                    DetailRow(
                      label: 'Each player',
                      value: total == null
                          ? '...'
                          : money((total / _players).round(), currency),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _promotion,
                            textCapitalization: TextCapitalization.characters,
                            inputFormatters: [UpperCaseTextFormatter()],
                            decoration: InputDecoration(
                              hintText: tr('Discount code'),
                              fillColor: AppColors.raised,
                              errorText: _codeError == null
                                  ? null
                                  : tr(_codeError!),
                              errorMaxLines: 3,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _checking
                              ? null
                              : () => _check(
                                  code: _promotion.text.trim().isEmpty
                                      ? null
                                      : _promotion.text.trim(),
                                ),
                          child: Text(_code == null ? 'Apply' : 'Applied'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 14),
            CardBox(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.payments_outlined, color: AppColors.green),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Pay at the venue, or by CliQ if the venue accepts it. Cancel free until 6 hours before. After that, half the price is due.',
                      style: TextStyle(color: AppColors.muted, height: 1.5),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BottomBar(
        title: total == null ? null : money(total, currency),
        subtitle: 'total',
        child: PrimaryButton(
          label: 'Book now',
          busy: _busy || (_checking && _quote == null),
          onPressed: _quote == null ? null : _confirm,
        ),
      ),
    );
  }
}

class _CourtSummary extends StatelessWidget {
  const _CourtSummary({
    required this.court,
    required this.start,
    required this.end,
  });
  final Court court;
  final DateTime start;
  final DateTime end;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      gradient: AppColors.nightGradient,
      borderRadius: BorderRadius.circular(24),
    ),
    height: 128,
    child: Row(
      children: [
        SizedBox(
          width: 118,
          height: double.infinity,
          child: SportPicture(url: courtImage(court), sport: court.sport),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  court.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: display(16, color: Colors.white),
                ),
                const SizedBox(height: 8),
                Text(
                  DateFormat('EEE, d MMM').format(start),
                  style: const TextStyle(
                    color: Color(0xFFCBD2EE),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  timeRange(start, end),
                  style: const TextStyle(
                    color: AppColors.lime,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

/// Shown after booking, and it follows the venue's answer live.
class BookingConfirmationScreen extends StatelessWidget {
  const BookingConfirmationScreen({
    super.key,
    required this.bookingId,
    required this.court,
    required this.startUtc,
    required this.endUtc,
  });
  final String bookingId;
  final Court court;
  final DateTime startUtc;
  final DateTime endUtc;

  Future<void> _invite(BuildContext context) async {
    try {
      final link = await AppRepository.instance.createBookingInvite(bookingId);
      await SharePlus.instance.share(
        ShareParams(
          subject: court.name,
          text:
              '${tr('Come and play!')} 🏟️\n${court.name}\n'
              '${tr(DateFormat('EEE, d MMM · h:mm a').format(startUtc.toLocal()))}\n$link',
        ),
      );
    } catch (error) {
      if (context.mounted) showNote(context, plainError(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final start = startUtc.toLocal(), end = endUtc.toLocal();
    return Scaffold(
      body: AppScrollPage(
        child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('bookings')
              .doc(bookingId)
              .snapshots(),
          builder: (context, snapshot) {
            final status = (snapshot.data?.data()?['status'] ?? 'pending')
                .toString();
            final sure = status == 'confirmed';
            return Column(
              children: [
                const SizedBox(height: 30),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: .4, end: 1),
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutBack,
                  builder: (_, value, child) =>
                      Transform.scale(scale: value, child: child),
                  child: Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      color: sure ? AppColors.green : AppColors.violetFill,
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Icon(
                      sure ? Icons.check_rounded : Icons.hourglass_top_rounded,
                      color: Colors.white,
                      size: 46,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  sure ? 'You are booked' : 'Request sent',
                  textAlign: TextAlign.center,
                  style: display(26),
                ),
                const SizedBox(height: 6),
                Text(
                  sure
                      ? 'The venue confirmed your time.'
                      : 'The venue confirms it. We will tell you right away.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.muted),
                ),
                const SizedBox(height: 22),
                _CourtSummary(court: court, start: start, end: end),
                const SizedBox(height: 16),
                PrimaryButton(
                  label: 'Invite players',
                  icon: Icons.ios_share_rounded,
                  onPressed: () => _invite(context),
                ),
                const SizedBox(height: 10),
                SecondaryButton(
                  label: 'Add to calendar',
                  icon: Icons.event_available_rounded,
                  onPressed: () => openLink(
                    context,
                    calendarLink(
                      title: '${court.sport}: ${court.name}',
                      place: '${court.name}, ${court.address}',
                      start: start,
                      end: end,
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                PaymentBox(bookingId: bookingId, hosting: true),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: () =>
                      Navigator.of(context).popUntil((route) => route.isFirst),
                  child: const Text('Done'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// What is owed, who gave their share, and the venue's CliQ name.
class PaymentBox extends StatelessWidget {
  const PaymentBox({
    super.key,
    required this.bookingId,
    required this.hosting,
    this.nameOf,
  });
  final String bookingId;
  final bool hosting;

  /// Names for the split list. Without it only the payment is shown.
  final String Function(String id)? nameOf;

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
    stream: FirebaseFirestore.instance
        .collection('bookings')
        .doc(bookingId)
        .snapshots(),
    builder: (context, snapshot) {
      final booking = snapshot.data?.data();
      final total = (booking?['totalMinor'] as num?)?.toInt() ?? 0;
      if (booking == null ||
          total == 0 ||
          !const [
            'pending',
            'confirmed',
            'checkedIn',
            'completed',
          ].contains(booking['status'])) {
        return const SizedBox.shrink();
      }
      final currency = (booking['currency'] ?? 'JOD').toString();
      final paid = booking['paymentStatus'] == 'collected';
      final players = [
        for (final id in booking['participants'] as List? ?? const [])
          id.toString(),
      ];
      final gave = [
        for (final id
            in booking['cashPaidPlayers'] as List? ?? [booking['userId']])
          id.toString(),
      ];
      final places =
          (booking['playerCapacity'] as num?)?.toInt() ?? players.length;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Payment'),
          const SizedBox(height: 10),
          CardBox(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(money(total, currency), style: display(21)),
                    ),
                    Tag(
                      paid
                          ? 'Paid'
                          : booking['cliqReport'] != null
                          ? 'Transfer sent'
                          : 'Pay at venue',
                      icon: paid ? Icons.check_rounded : Icons.schedule_rounded,
                      color: paid ? AppColors.green : AppColors.violet,
                    ),
                  ],
                ),
                if (!paid && hosting)
                  _Cliq(
                    bookingId: bookingId,
                    academyId: (booking['academyId'] ?? '').toString(),
                    sent: booking['cliqReport'] != null,
                  ),
                if (nameOf != null && players.length > 1) ...[
                  const Divider(height: 30),
                  Text(
                    'Each player: ${money((total / places).round(), currency)}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  for (final id in players)
                    _Share(
                      name: nameOf!(id),
                      gave: gave.contains(id),
                      onChanged: hosting && !paid
                          ? (value) async {
                              try {
                                await AppRepository.instance
                                    .updateCashSplitStatus(
                                      bookingId: bookingId,
                                      playerId: id,
                                      paid: value,
                                    );
                              } catch (error) {
                                if (context.mounted) {
                                  showNote(context, plainError(error));
                                }
                              }
                            }
                          : null,
                    ),
                  if (hosting)
                    Text(
                      'Tick the players who gave you their share.',
                      style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                    ),
                ],
              ],
            ),
          ),
        ],
      );
    },
  );
}

class _Share extends StatelessWidget {
  const _Share({required this.name, required this.gave, this.onChanged});
  final String name;
  final bool gave;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onChanged == null ? null : () => onChanged!(!gave),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Avatar(name: name, size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              name,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Semantics(
            checked: gave,
            child: Icon(
              gave
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: gave ? AppColors.green : AppColors.muted,
            ),
          ),
        ],
      ),
    ),
  );
}

class _Cliq extends StatelessWidget {
  const _Cliq({
    required this.bookingId,
    required this.academyId,
    required this.sent,
  });
  final String bookingId;
  final String academyId;
  final bool sent;

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        future: FirebaseFirestore.instance
            .collection('academies')
            .doc(academyId.isEmpty ? '-' : academyId)
            .get(),
        builder: (context, snapshot) {
          final venue = snapshot.data?.data();
          final alias = (venue?['cliqAlias'] ?? '').toString().trim();
          if (alias.isEmpty) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Or pay by CliQ from your bank's app:",
                  style: TextStyle(color: AppColors.muted),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: SelectableText(
                        alias,
                        style: display(18, color: AppColors.violet),
                      ),
                    ),
                    IconButton(
                      tooltip: tr('Copy'),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: alias));
                        if (context.mounted) showNote(context, 'Copied.');
                      },
                      icon: const Icon(Icons.copy_rounded),
                    ),
                  ],
                ),
                if (sent)
                  Text(
                    'The venue checks the transfer and confirms it.',
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  )
                else
                  SecondaryButton(
                    label: 'I sent the transfer',
                    onPressed: () async {
                      try {
                        await callServer('reportCliqTransfer', {
                          'bookingId': bookingId,
                        });
                        if (context.mounted) {
                          showNote(context, 'Thank you. We told the venue.');
                        }
                      } catch (error) {
                        if (context.mounted) {
                          showNote(context, plainError(error));
                        }
                      }
                    },
                  ),
              ],
            ),
          );
        },
      );
}

/// A booking in a list.
class BookingTile extends StatelessWidget {
  const BookingTile({super.key, required this.data});
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final start = (data['startUtc'] as Timestamp?)?.toDate().toLocal();
    final end = (data['endUtc'] as Timestamp?)?.toDate().toLocal();
    final status = (data['status'] ?? '').toString();
    final sport = (data['sport'] ?? '').toString();
    final color = switch (status) {
      'confirmed' || 'checkedIn' || 'completed' => AppColors.green,
      'cancelled' => Theme.of(context).colorScheme.error,
      _ => AppColors.violet,
    };
    return CardBox(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: sportColor(sport).withValues(alpha: .15),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(sportIcon(sport), color: sportColor(sport)),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (data['courtName'] ?? 'Court').toString(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: display(15),
                ),
                const SizedBox(height: 3),
                Text(
                  start == null || end == null
                      ? 'Time pending'
                      : '${DateFormat('EEE, d MMM').format(start)} · ${timeRange(start, end)}',
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                const SizedBox(height: 7),
                Tag(bookingStatusLabel(status), color: color),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: AppColors.muted),
        ],
      ),
    );
  }
}
