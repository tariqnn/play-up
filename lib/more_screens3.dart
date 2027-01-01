import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/cupertino.dart' hide Text;
import 'ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'main.dart';
import 'areas.dart';
import 'location_service.dart';
import 'catalog.dart';
import 'academy_service.dart';

// ---------------------------------------------------------------------------
// Location picker & map view
// ---------------------------------------------------------------------------

class LocationPickerScreen extends StatefulWidget {
  const LocationPickerScreen({super.key, this.selectForResult = false});

  final bool selectForResult;

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  final _search = TextEditingController();
  List<AppLocation> _results = const [];
  String? _error;
  bool _loading = false;
  Timer? _debounce;
  int _asked = 0;

  /// Exact spots (a court, a meeting point) still come from the map search.
  List<Area> get _areas =>
      widget.selectForResult ? const [] : findAreas(_search.text);

  void _find(String query) {
    _debounce?.cancel();
    // A slow answer to an older question must not replace a newer one.
    final mine = ++_asked;
    if (query.trim().length < 3) {
      setState(() {
        _results = const [];
        _error = null;
        _loading = false;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    _debounce = Timer(const Duration(milliseconds: 500), () async {
      List<AppLocation> rows = const [];
      String? problem;
      try {
        rows = await LocationService.instance.search(query);
      } catch (error) {
        problem = plainError(error);
      }
      if (!mounted || mine != _asked) return;
      setState(() {
        _results = rows;
        _error = problem;
        _loading = false;
      });
    });
  }

  Future<void> _choose(AppLocation place) async {
    if (!widget.selectForResult) {
      await LocationService.instance.setManual(
        AppLocation(
          latitude: place.latitude,
          longitude: place.longitude,
          // "Khalda, Amman" instead of the whole postal address.
          label: place.label.split(RegExp('[,،]')).take(2).join(',').trim(),
        ),
      );
    }
    if (!mounted) return;
    Navigator.of(context).pop(widget.selectForResult ? place : null);
  }

  @override
  void dispose() {
    _search.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: AppScrollPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageTopBar(
            title: widget.selectForResult ? 'Location' : 'Where are you?',
            onBack: () => Navigator.of(context).pop(),
          ),
          const SizedBox(height: 18),
          if (!widget.selectForResult)
            WithPlace(
              builder: (context, place) => place == null
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(bottom: 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(place.label, style: display(25)),
                          const SizedBox(height: 4),
                          Text(
                            place.rough
                                ? 'Your phone shares only a rough place. Turn on Precise Location for exact distances.'
                                : place.fromDevice
                                ? 'From your phone. Distances follow you.'
                                : 'Chosen by you. Distances start from here.',
                            style: TextStyle(color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
            ),
          LocateButton(
            onFound: (place) => Navigator.of(
              context,
            ).pop(widget.selectForResult ? place : null),
          ),
          const SizedBox(height: 26),
          AppTextField(
            controller: _search,
            label: 'Search city or area',
            icon: Icons.search_rounded,
            onChanged: _find,
            textInputAction: TextInputAction.search,
          ),
          const SizedBox(height: 10),
          if (!widget.selectForResult && _search.text.trim().isEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final area in const [...ammanAreas, ...cityAreas])
                  ActionChip(
                    label: Text(AppLang.code.value == 'ar' ? area.ar : area.en),
                    onPressed: () => _choose(area.place),
                  ),
              ],
            ),
          ],
          for (final area in _areas)
            InkWell(
              onTap: () => _choose(area.place),
              child: Container(
                width: double.infinity,
                constraints: const BoxConstraints(minHeight: 60),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: AppColors.line)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.place_outlined),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        area.place.label,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: BallLoader()),
            )
          else if (_error != null)
            ErrorBanner(message: _error!)
          else if (_results.isEmpty &&
              _areas.isEmpty &&
              _search.text.trim().length >= 3)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(
                'No matching location found. Try a city, district, or address.',
                style: TextStyle(color: AppColors.muted),
              ),
            )
          else
            for (final (i, place) in _results.indexed)
              Rise(
                key: ValueKey('${place.latitude},${place.longitude}'),
                index: i,
                child: InkWell(
                  onTap: () => _choose(place),
                  child: Container(
                    width: double.infinity,
                    constraints: const BoxConstraints(minHeight: 60),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: AppColors.line)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.place_outlined,
                          color: AppColors.ink,
                          size: 21,
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Text(place.label)),
                      ],
                    ),
                  ),
                ),
              ),
        ],
      ),
    ),
  );
}

class MapViewScreen extends StatefulWidget {
  const MapViewScreen({super.key});

  @override
  State<MapViewScreen> createState() => _MapViewScreenState();
}

class _MapViewScreenState extends State<MapViewScreen> {
  late Stream<List<Court>> _courtsStream;

  @override
  void initState() {
    super.initState();
    _courtsStream = CatalogService.instance.courts();
  }

  void _retryCourts() {
    setState(() => _courtsStream = CatalogService.instance.courts());
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Court>>(
      stream: _courtsStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: BallLoader(size: 72)));
        }
        final found = (snapshot.data ?? const <Court>[]).where(
          (court) => realPlace(court.latitude, court.longitude),
        );
        return ValueListenableBuilder<AppLocation?>(
          valueListenable: LocationService.instance.current,
          builder: (context, location, _) {
            final courts = CatalogService.instance.nearbyCourts(
              found,
              location,
            );
            final center = location != null
                ? LatLng(location.latitude, location.longitude)
                : courts.isNotEmpty
                ? LatLng(courts.first.latitude!, courts.first.longitude!)
                : const LatLng(31.9539, 35.9106);
            return Scaffold(
              body: Stack(
                children: [
                  Positioned.fill(
                    child: FlutterMap(
                      options: MapOptions(
                        initialCenter: center,
                        initialZoom: 12,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.playup.playup',
                          tileBuilder: quietTile,
                          tileProvider: NetworkTileProvider(
                            headers: {
                              'User-Agent':
                                  'PlayUp/1.0.0 (+https://play-up.fit; contact: info@creativnetworks.com)',
                            },
                          ),
                        ),
                        MarkerLayer(
                          markers: [
                            if (location != null)
                              Marker(
                                point: center,
                                width: 44,
                                height: 44,
                                child: const Icon(
                                  Icons.my_location,
                                  color: Colors.black,
                                  size: 32,
                                ),
                              ),
                            ...courts.map(
                              (court) => Marker(
                                point: LatLng(
                                  court.latitude!,
                                  court.longitude!,
                                ),
                                width: 48,
                                height: 48,
                                child: GestureDetector(
                                  onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          CourtDetailsScreen(court: court),
                                    ),
                                  ),
                                  child: DecoratedBox(
                                    decoration: const BoxDecoration(
                                      color: Colors.black,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Center(
                                      child: BallDot(
                                        sport: court.sport,
                                        size: 34,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        RichAttributionWidget(
                          attributions: const [
                            TextSourceAttribution('OpenStreetMap contributors'),
                          ],
                        ),
                      ],
                    ),
                  ),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: CircleIconButton(
                        icon: CupertinoIcons.arrow_left,
                        onTap: () => Navigator.of(context).pop(),
                      ),
                    ),
                  ),
                  DraggableScrollableSheet(
                    initialChildSize: 0.35,
                    minChildSize: 0.2,
                    maxChildSize: 0.85,
                    builder: (context, controller) => Container(
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(28),
                        ),
                      ),
                      child: ListView(
                        controller: controller,
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
                        children: [
                          Center(
                            child: Container(
                              width: 44,
                              height: 5,
                              decoration: BoxDecoration(
                                color: AppColors.line,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Courts near you',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (snapshot.hasError)
                            CardBox(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Venue locations could not load. The map is centered on Amman; check your connection and retry.',
                                  ),
                                  const SizedBox(height: 10),
                                  SecondaryButton(
                                    label: 'Retry',
                                    onPressed: _retryCourts,
                                  ),
                                ],
                              ),
                            ),
                          if (courts.isEmpty)
                            const CardBox(
                              child: Text(
                                'No courts with map coordinates are available near this location.',
                              ),
                            ),
                          for (final court in courts)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: CourtListCard(court: court),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 68,
                    right: 14,
                    child: Material(
                      color: Colors.white.withValues(alpha: .94),
                      borderRadius: BorderRadius.circular(8),
                      elevation: 2,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => launchUrl(
                          Uri.parse('https://www.openstreetmap.org/copyright'),
                          mode: LaunchMode.externalApplication,
                        ),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          child: Text(
                            '© OpenStreetMap contributors',
                            style: TextStyle(
                              color: Color(0xFF263238),
                              fontSize: 10,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Search results
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// Firebase password reset
// ---------------------------------------------------------------------------

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail = ''});

  final String initialEmail;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final TextEditingController _email;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _email = TextEditingController(text: widget.initialEmail.trim());
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_email.text.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Enter your email first.')));
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      try {
        await FirebaseFunctions.instanceFor(region: 'me-central1')
            .httpsCallable('sendPlayUpPasswordReset')
            .call({'email': _email.text.trim()})
            .timeout(const Duration(seconds: 12));
      } on FirebaseFunctionsException catch (error) {
        if (error.code == 'invalid-argument' ||
            error.code == 'resource-exhausted') {
          rethrow;
        }
        // Firebase's own email still reaches them when our server is down.
        await FirebaseAuth.instance.sendPasswordResetEmail(
          email: _email.text.trim(),
        );
      } on TimeoutException {
        await FirebaseAuth.instance.sendPasswordResetEmail(
          email: _email.text.trim(),
        );
      }
      if (!mounted) return;
      await showAdaptiveMessage(
        context,
        title: 'Check your email',
        message:
            'If an account exists for this address, PlayUp has sent a secure password-reset link. Open it to choose a new password.',
      );
      if (mounted) Navigator.of(context).pop();
    } on FirebaseAuthException catch (error) {
      if (error.code == 'user-not-found' || error.code == 'user-disabled') {
        if (!mounted) return;
        await showAdaptiveMessage(
          context,
          title: 'Check your email',
          message:
              'If an account exists for this address, PlayUp has sent a secure password-reset link. Open it to choose a new password.',
        );
        if (mounted) Navigator.of(context).pop();
        return;
      }
      if (mounted) setState(() => _error = friendlyAuthError(error));
    } on FirebaseFunctionsException catch (error) {
      if (!mounted) return;
      final message = switch (error.code) {
        'invalid-argument' => 'Enter a valid email address and try again.',
        'unauthenticated' || 'permission-denied' =>
          'PlayUp could not verify this app installation. Update PlayUp and try again. If this continues, contact support.',
        'unavailable' || 'deadline-exceeded' =>
          'Password reset email is temporarily unavailable. Please try again in a few minutes.',
        _ =>
          'We could not send the reset email. Check your connection and try again.',
      };
      setState(() => _error = message);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error =
              'We could not send the reset email. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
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
              title: 'Reset Password',
              onBack: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 16),
            const Ball(sport: 'Basketball', size: 96, touch: true),
            const SizedBox(height: 20),
            const Text(
              'Forgot your password?',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'Enter the email linked to your account and we will send a secure reset link.',
              style: TextStyle(color: AppColors.muted, height: 1.4),
            ),
            const SizedBox(height: 22),
            AppTextField(
              controller: _email,
              label: 'Email',
              icon: CupertinoIcons.mail,
              keyboardType: TextInputType.emailAddress,
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              ErrorBanner(message: _error!),
            ],
            const SizedBox(height: 22),
            PrimaryButton(
              label: _sending ? 'Sending...' : 'Send Reset Link',
              onPressed: _sending ? () {} : _send,
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Owner: offers & events editors
// ---------------------------------------------------------------------------

class OffersManagementScreen extends StatefulWidget {
  const OffersManagementScreen({super.key});

  @override
  State<OffersManagementScreen> createState() => _OffersManagementScreenState();
}

class _OffersManagementScreenState extends State<OffersManagementScreen> {
  late final Future<String> _academyId = AcademyService.instance.academyId();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.purple,
        onPressed: () => _editor(),
        icon: const Icon(CupertinoIcons.add, color: Colors.white),
        label: const Text(
          'New Offer',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
        ),
      ),
      body: AppScrollPage(
        child: FutureBuilder<String>(
          future: _academyId,
          builder: (context, academy) {
            if (academy.hasError) {
              return const ErrorBanner(
                message: 'Your academy scope could not be loaded.',
              );
            }
            if (!academy.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            return StreamBuilder(
              stream: CatalogService.instance.raw('offers'),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const ErrorBanner(
                    message: 'Offers could not be loaded.',
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final offers = snapshot.data!.docs
                    .where((doc) => doc.data()['academyId'] == academy.data)
                    .toList();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PageTopBar(
                      title: 'Offers',
                      onBack: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(height: 16),
                    if (offers.isEmpty)
                      EmptyState(
                        icon: CupertinoIcons.gift,
                        title: 'No offers yet',
                        message: 'Create a reward offer for your players.',
                        action: 'Create Offer',
                        onTap: _editor,
                      ),
                    for (final offer in offers)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: CardBox(
                          child: Row(
                            children: [
                              Icon(
                                CupertinoIcons.gift_fill,
                                color: AppColors.gold,
                                size: 34,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      (offer.data()['title'] ?? 'Offer')
                                          .toString(),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      '${offer.data()['pointsCost'] ?? offer.data()['points'] ?? 0} pts · ${offer.data()['active'] == false ? 'Inactive' : 'Active'}',
                                      style: TextStyle(
                                        color: AppColors.muted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Edit offer',
                                onPressed: () =>
                                    _editor(id: offer.id, data: offer.data()),
                                icon: const Icon(CupertinoIcons.pencil),
                              ),
                              IconButton(
                                tooltip: 'Delete offer',
                                onPressed: () => _delete('offers', offer.id),
                                icon: const Icon(
                                  CupertinoIcons.trash,
                                  color: AppColors.danger,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  Future<void> _delete(String collection, String id) async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: const Text('Delete this offer?'),
        content: const Text('Players will no longer be able to redeem it.'),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Keep'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await CatalogService.instance.delete(collection, id);
  }

  void _editor({String? id, Map<String, dynamic>? data}) {
    final title = TextEditingController(text: data?['title']?.toString() ?? '');
    final points = TextEditingController(
      text: (data?['pointsCost'] ?? data?['points'] ?? '').toString(),
    );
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
              id == null ? 'New Offer' : 'Edit Offer',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            AppTextField(
              controller: title,
              label: 'Offer title',
              icon: CupertinoIcons.tag,
            ),
            const SizedBox(height: 12),
            AppTextField(
              controller: points,
              label: 'Points required',
              icon: CupertinoIcons.circle_fill,
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 16),
            PrimaryButton(
              label: 'Save Offer',
              onPressed: () async {
                final pointsValue = int.tryParse(points.text.trim());
                if (title.text.trim().isEmpty ||
                    pointsValue == null ||
                    pointsValue <= 0) {
                  return;
                }
                final academyId = await _academyId;
                await CatalogService.instance.upsert('offers', id, {
                  'academyId': academyId,
                  'title': title.text.trim(),
                  'partner': 'Academy reward',
                  'points': pointsValue,
                  'pointsCost': pointsValue,
                  'category': 'Academy',
                  'active': data?['active'] != false,
                });
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
          ],
        ),
      ),
    );
  }
}

class EventManagementScreen extends StatefulWidget {
  const EventManagementScreen({super.key});

  @override
  State<EventManagementScreen> createState() => _EventManagementScreenState();
}

class _EventManagementScreenState extends State<EventManagementScreen> {
  late final Future<String> _academyId = AcademyService.instance.academyId();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.purple,
        onPressed: () => _editor(),
        icon: const Icon(CupertinoIcons.add, color: Colors.white),
        label: const Text(
          'New Event',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
        ),
      ),
      body: AppScrollPage(
        child: FutureBuilder<String>(
          future: _academyId,
          builder: (context, academy) {
            if (academy.hasError) {
              return const ErrorBanner(
                message: 'Your academy scope could not be loaded.',
              );
            }
            if (!academy.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            return StreamBuilder(
              stream: CatalogService.instance.raw('events'),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const ErrorBanner(
                    message: 'Events could not be loaded.',
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final events = snapshot.data!.docs
                    .where((doc) => doc.data()['academyId'] == academy.data)
                    .toList();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PageTopBar(
                      title: 'Events',
                      onBack: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(height: 16),
                    if (events.isEmpty)
                      EmptyState(
                        icon: CupertinoIcons.rosette,
                        title: 'No events yet',
                        message: 'Create an event for your academy.',
                        action: 'Create Event',
                        onTap: _editor,
                      ),
                    for (final event in events)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: CardBox(
                          child: Row(
                            children: [
                              Icon(
                                CupertinoIcons.rosette,
                                color: AppColors.purple,
                                size: 34,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      (event.data()['title'] ?? 'Event')
                                          .toString(),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      (event.data()['date'] ?? 'Date not set')
                                          .toString(),
                                      style: TextStyle(
                                        color: AppColors.muted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Edit event',
                                onPressed: () =>
                                    _editor(id: event.id, data: event.data()),
                                icon: const Icon(CupertinoIcons.pencil),
                              ),
                              IconButton(
                                tooltip: 'Delete event',
                                onPressed: () => _deleteEvent(event.id),
                                icon: const Icon(
                                  CupertinoIcons.trash,
                                  color: AppColors.danger,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  Future<void> _deleteEvent(String id) async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: const Text('Delete this event?'),
        content: const Text('This removes it from the player app.'),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Keep'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await CatalogService.instance.delete('events', id);
    }
  }

  void _editor({String? id, Map<String, dynamic>? data}) {
    final title = TextEditingController(text: data?['title']?.toString() ?? '');
    final existingDateText = data?['date']?.toString() ?? '';
    DateTime? selectedDate;
    try {
      selectedDate = DateFormat('MMM d, yyyy').parse(existingDateText);
    } catch (_) {
      selectedDate = null;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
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
                id == null ? 'New Event' : 'Edit Event',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 16),
              AppTextField(
                controller: title,
                label: 'Event title',
                icon: CupertinoIcons.rosette,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: selectedDate ?? DateTime.now(),
                    firstDate: DateTime.now().subtract(const Duration(days: 1)),
                    lastDate: DateTime.now().add(const Duration(days: 730)),
                  );
                  if (picked != null) {
                    setSheetState(() => selectedDate = picked);
                  }
                },
                icon: const Icon(CupertinoIcons.calendar),
                label: Text(
                  selectedDate != null
                      ? DateFormat('MMM d, yyyy').format(selectedDate!)
                      : (existingDateText.isNotEmpty
                            ? existingDateText
                            : 'Choose event date'),
                ),
              ),
              const SizedBox(height: 16),
              PrimaryButton(
                label: 'Save Event',
                onPressed: () async {
                  if (title.text.trim().isEmpty || selectedDate == null) {
                    return;
                  }
                  final academyId = await _academyId;
                  await CatalogService.instance.upsert('events', id, {
                    'academyId': academyId,
                    'title': title.text.trim(),
                    'date': DateFormat('MMM d, yyyy').format(selectedDate!),
                    'prize': data?['prize']?.toString() ?? '',
                  });
                  if (context.mounted) Navigator.of(context).pop();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------

/// Streets in grey, so the courts are the only colour on the map.
Widget quietTile(BuildContext context, Widget tile, TileImage _) {
  final night = AppColors.night;
  final sign = night ? -.82 : 1.0;
  final add = night ? 226.0 : 0.0;
  final row = [.2126 * sign, .7152 * sign, .0722 * sign, 0.0, add];
  return ColorFiltered(
    colorFilter: ColorFilter.matrix([...row, ...row, ...row, 0, 0, 0, 1, 0]),
    child: tile,
  );
}
