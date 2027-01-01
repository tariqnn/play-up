import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playup/i18n.dart' show AppLang;
import 'package:playup/location_service.dart';
import 'package:playup/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Distances on the real pages, in both languages and on a small phone.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupFirebaseCoreMocks();
  const home = AppLocation(latitude: 31.985, longitude: 35.86, label: 'Khalda');

  setUpAll(() => Firebase.initializeApp());
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocationService.instance.current.value = home;
  });
  tearDown(() {
    AppLang.code.value = 'en';
    LocationService.instance.current.value = null;
  });

  OpenMatch game(String id, {double? lat, double? lon, int inHours = 3}) =>
      OpenMatch.fromMap({
        'title': 'Game $id',
        'sport': 'Basketball',
        'courtName': 'Court $id',
        'players': ['a', 'b'],
        'playerNames': ['Aya A', 'Basel B'],
        'capacity': 10,
        'latitude': lat,
        'longitude': lon,
        'startUtc': Timestamp.fromDate(
          DateTime.now().add(Duration(hours: inHours)),
        ),
      }, id: id);

  Future<void> show(WidgetTester tester, Widget page, {double text = 1}) async {
    tester.view.physicalSize = const Size(340, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: TextScaler.linear(text),
          ),
          child: Directionality(
            textDirection: AppLang.ar ? TextDirection.rtl : TextDirection.ltr,
            child: child!,
          ),
        ),
        home: page,
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
  }

  test('nearest first puts games without a place last', () {
    final far = game('far', lat: 32.55, lon: 35.85, inHours: 1);
    final near = game('near', lat: 31.99, lon: 35.86, inHours: 9);
    final lost = game('lost', inHours: 1);
    final zero = game('zero', lat: 0, lon: 0, inHours: 2);
    expect(
      nearestFirst([lost, zero, far, near], home).map((g) => g.id).toList(),
      ['near', 'far', 'lost', 'zero'],
    );
  });

  test('the day is said the way people say it', () {
    final now = DateTime(2027, 1, 2, 15);
    expect(dayWord(DateTime(2027, 1, 2, 20), now), 'Tonight');
    expect(dayWord(DateTime(2027, 1, 2, 16), now), 'Today');
    expect(dayWord(DateTime(2027, 1, 3, 0, 30), now), 'Tomorrow');
    expect(dayWord(DateTime(2027, 1, 4, 9), now), 'Mon, 4 Jan');
  });

  testWidgets('the radar shows near and far games and counts the lost', (
    tester,
  ) async {
    await show(
      tester,
      RadarScreen(
        games: Stream.value([
          game('one', lat: 31.99, lon: 35.86),
          game('same', lat: 31.99, lon: 35.86),
          game('two', lat: 32.02, lon: 35.9),
          game('lost'),
        ]),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.textContaining('1 more has no place'), findsOneWidget);
    // Two games at one venue are one ball with a 2 on it.
    expect(find.text('2'), findsWidgets);
    expect(find.textContaining('550 m'), findsWidgets);
  });

  testWidgets('without my place the radar asks instead of guessing', (
    tester,
  ) async {
    LocationService.instance.current.value = null;
    await show(
      tester,
      RadarScreen(games: Stream.value([game('one', lat: 31.99, lon: 35.86)])),
    );
    expect(find.text('Use my location'), findsOneWidget);
    expect(find.textContaining('km ·'), findsNothing);
    LocationService.instance.current.value = home;
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Use my location'), findsNothing);
    expect(find.textContaining('550 m'), findsWidgets);
  });

  for (final lang in ['en', 'ar']) {
    for (final text in [1.0, 1.5]) {
      testWidgets('a game row fits a small phone in $lang at $text', (
        tester,
      ) async {
        AppLang.code.value = lang;
        await show(
          tester,
          Scaffold(
            body: ListView(
              children: [
                OpenMatchCard(match: game('one', lat: 31.99, lon: 35.9)),
                GameHero(
                  game: game('two', lat: 32.3, lon: 35.9),
                  above: 'Your next game',
                ),
              ],
            ),
          ),
          text: text,
        );
        expect(tester.takeException(), isNull);
        expect(find.textContaining(lang == 'ar' ? 'كم' : 'km'), findsWidgets);
        expect(
          find.textContaining(lang == 'ar' ? 'اطلع قبل' : 'Leave by'),
          findsOneWidget,
        );
      });
    }
  }

  testWidgets('the ball waits while the app gets ready, and it can try again', (
    tester,
  ) async {
    var tries = 0;
    await tester.pumpWidget(
      PlayUpStart(
        prepare: () async {
          tries++;
          await Future<void>.delayed(const Duration(seconds: 1));
          throw StateError('no connection');
        },
      ),
    );
    await tester.pump();
    expect(find.byType(LaunchLoadingScreen), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(StartupErrorScreen), findsOneWidget);
    await tester.tap(find.byType(PrimaryButton).first);
    await tester.pump();
    await tester.pump();
    expect(tries, 2);
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(LaunchLoadingScreen), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });
}
