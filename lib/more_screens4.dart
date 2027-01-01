import 'package:flutter/cupertino.dart' hide Text;
import 'ui.dart';
import 'package:flutter/services.dart';

import 'main.dart';
import 'booking_domain.dart';

// ---------------------------------------------------------------------------
// Cancel booking
// ---------------------------------------------------------------------------

class CancelBookingScreen extends StatefulWidget {
  const CancelBookingScreen({
    super.key,
    required this.bookingId,
    required this.startUtc,
    required this.totalMinor,
    required this.currency,
  });

  final String bookingId;
  final DateTime? startUtc;
  final int totalMinor;
  final String currency;

  @override
  State<CancelBookingScreen> createState() => _CancelBookingScreenState();
}

class _CancelBookingScreenState extends State<CancelBookingScreen> {
  String? _reason;
  String? _error;
  bool _busy = false;
  static const _reasons = [
    'Schedule conflict',
    'Found another court',
    'Not enough players',
    'Weather',
    'Other',
  ];

  @override
  Widget build(BuildContext context) {
    final hoursUntilStart = widget.startUtc?.difference(DateTime.now()).inHours;
    final late = hoursUntilStart != null && hoursUntilStart < 6;
    final feeMinor = late ? (widget.totalMinor * .5).round() : 0;
    return Scaffold(
      body: AppScrollPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageTopBar(
              title: 'Cancel Booking',
              onBack: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 18),
            const Text(
              'Why are you cancelling?',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            Text(
              late
                  ? 'This is a late cancellation. A ${widget.currency} ${(feeMinor / 100).toStringAsFixed(2)} fee may be due at the venue.'
                  : 'This booking qualifies for free cancellation.',
              style: TextStyle(
                color: late ? AppColors.danger : AppColors.muted,
                height: 1.4,
                fontWeight: late ? FontWeight.w700 : FontWeight.normal,
              ),
            ),
            const SizedBox(height: 18),
            for (final reason in _reasons)
              GestureDetector(
                onTap: () => setState(() => _reason = reason),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: CardBox(
                    borderColor: _reason == reason
                        ? AppColors.purple
                        : AppColors.line,
                    child: Row(
                      children: [
                        Icon(
                          _reason == reason
                              ? CupertinoIcons.checkmark_circle_fill
                              : CupertinoIcons.circle,
                          color: _reason == reason
                              ? AppColors.purple
                              : AppColors.line,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          reason,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton(
                onPressed: _busy ? null : () => _confirm(context),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.danger,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: _busy
                    ? const CupertinoActivityIndicator(color: Colors.white)
                    : const Text(
                        'Cancel Booking',
                        style: TextStyle(fontWeight: FontWeight.w900),
                      ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              ErrorBanner(message: _error!),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _confirm(BuildContext context) async {
    if (_reason == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Select a reason first.')));
      return;
    }
    final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('Cancel this booking?'),
        content: const Text('This cannot be undone.'),
        actions: [
          CupertinoDialogAction(
            child: const Text('Keep'),
            onPressed: () => Navigator.of(context).pop(false),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            child: const Text('Cancel Booking'),
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppRepository.instance.cancelBooking(widget.bookingId, _reason!);
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Booking cancelled.')));
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is DomainValidationException
            ? error.message
            : 'The booking could not be cancelled. Try again.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

// ---------------------------------------------------------------------------
// Match results
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
