import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:playup/main.dart';
import 'package:playup/design_system.dart';
import 'package:playup/i18n.dart';
import 'package:playup/test_data_seed.dart';

void main() {
  test('native map tile layer accepts the PlayUp request headers', () {
    final layer = TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'com.playup.playup',
      tileProvider: NetworkTileProvider(
        headers: {
          'User-Agent':
              'PlayUp/1.0.0 (+https://play-up.fit; contact: info@creativnetworks.com)',
        },
      ),
    );

    expect(layer, isA<TileLayer>());
  });

  test('release builds reject Firebase emulator configuration', () {
    expect(
      () => validateFirebaseEnvironment(useEmulators: true, isRelease: true),
      throwsA(isA<StateError>()),
    );
    expect(
      () => validateFirebaseEnvironment(useEmulators: true, isRelease: false),
      returnsNormally,
    );
  });

  test('demo venues cover every home sport and activity category', () {
    const expectedCategories = {
      'Padel',
      'Football',
      'Tennis',
      'Basketball',
      'Volleyball',
      'Sea Sports',
      'Dodgeball',
      'Kayaking',
      'Hiking',
      'Climbing',
      'Badminton',
      'Fitness',
    };
    final demoCategories = kTestCourts.map((venue) => venue.sport).toSet();

    expect(demoCategories, containsAll(expectedCategories));
    expect(kTestCourts.every((venue) => venue.imageUrl.isNotEmpty), isTrue);
    expect(
      kTestCourts.every((venue) => venue.galleryImages.length >= 3),
      isTrue,
    );

    final academySports = kTestAcademies
        .map((academy) => academy.sports.toLowerCase())
        .join(' ');
    for (final category in expectedCategories) {
      expect(
        academySports,
        contains(category.toLowerCase()),
        reason: '$category needs demo training or academy data',
      );
    }

    final activityTitles = kSportActivities
        .map((activity) => activity.title.toLowerCase())
        .join(' ');
    expect(activityTitles, contains('kayak'));
    expect(activityTitles, contains('hiking'));
    expect(activityTitles, contains('climbing'));
  });

  test('emulator mode is disabled in the production app configuration', () {
    expect(useFirebaseEmulators, isFalse);
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'welcome supports narrow screens and large text in $brightness',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: playUpTheme(brightness),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: const WelcomeScreen(),
          ),
        );
        await tester.pump(const Duration(seconds: 3));
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('Look around first'));
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('welcome offers an account, sign in and looking around', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: WelcomeScreen()));
    await tester.pump(const Duration(seconds: 3));

    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Continue with email'), findsOneWidget);
    expect(find.text('Look around first'), findsOneWidget);
  });

  testWidgets('welcome is fully Arabic when the app is', (tester) async {
    AppLang.code.value = 'ar';
    addTearDown(() => AppLang.code.value = 'en');
    await tester.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: WelcomeScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 3));

    expect(find.text('كمّل بالإيميل'), findsOneWidget);
    expect(find.text('مباراتك الجاية قريبة.'), findsOneWidget);
    expect(find.textContaining('Continue'), findsNothing);
  });

  testWidgets('court cards prefer the venue photo over generic sport art', (
    tester,
  ) async {
    const court = Court(
      id: 'infinity-fiba-5x5',
      name: 'Infinity Basketball Court',
      subtitle: 'Indoor basketball court',
      rating: 'Not rated',
      distance: 'Distance unavailable',
      price: 'Contact venue',
      gradient: [Color(0xFF102A43), Color(0xFF1F7A8C)],
      icon: Icons.sports_basketball,
      imageUrl: 'asset:assets/images/infinity_sports/court_basketball_ac.jpeg',
      sport: 'Basketball',
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: CourtCarouselCard(court: court)),
      ),
    );

    final picture = tester.widget<SportPicture>(find.byType(SportPicture));
    expect(
      picture.url,
      'asset:assets/images/infinity_sports/court_basketball_ac.jpeg',
    );
  });
}
