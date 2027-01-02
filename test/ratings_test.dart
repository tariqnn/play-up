import 'package:flutter_test/flutter_test.dart';
import 'package:playup/near.dart';
import 'package:playup/ratings.dart';

void main() {
  test('a typed-in rating is never shown', () {
    expect(playerRating({'rating': '4.8 (128)'}), '');
    expect(playerRating({'ratingSum': 0, 'ratingCount': 0}), '');
    expect(playerRating({'ratingSum': 99, 'ratingCount': 2}), '');
  });
  test('players decide the rating', () {
    expect(playerRating({'ratingSum': 14, 'ratingCount': 3}), '4.7 (3)');
  });
  test('Google stars need a number of reviews and a real Google page', () {
    final d = <String, dynamic>{
      'googleRating': 4.7,
      'googleRatingCount': 19,
      'googleMapsUrl': 'https://www.google.com/maps?cid=1',
    };
    expect(GoogleRating.from(d)!.label, '4.7 (19)');
    expect(GoogleRating.from({...d, 'googleRatingCount': null}), isNull);
    expect(
      GoogleRating.from({...d, 'googleMapsUrl': 'https://notgoogle.com/x'}),
      isNull,
    );
  });
  test('the phone place gets old, a chosen area does not', () {
    final now = DateTime(2027, 1, 2, 12);
    bool old(DateTime? readAt, {bool phone = true}) =>
        placeIsOld(fromDevice: phone, readAt: readAt, now: now);
    expect(old(now.subtract(const Duration(minutes: 10))), isFalse);
    expect(old(now.subtract(const Duration(hours: 2))), isTrue);
    expect(old(null), isTrue);
    expect(old(null, phone: false), isFalse);
  });
}
