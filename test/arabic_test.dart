import 'package:flutter_test/flutter_test.dart';
import 'package:playup/i18n.dart';
import 'package:playup/strings_ar.dart';

void main() {
  setUp(() => AppLang.code.value = 'ar');
  tearDown(() => AppLang.code.value = 'en');

  test('every translation keeps its changing parts', () {
    int gaps(String text) => '{}'.allMatches(text).length;
    for (final entry in kArabic.entries) {
      expect(gaps(entry.value), gaps(entry.key), reason: entry.key);
      expect(entry.value.trim(), isNotEmpty, reason: entry.key);
    }
  });

  test('changing parts, lists and dates are translated', () {
    expect(tr('3 spots left'), 'ضايل 3 أماكن');
    expect(tr('Your Basketball rating'), 'تقييمك في كرة سلة');
    expect(tr('Basketball · Padel'), 'كرة سلة · بادل');
    expect(tr('Sat, 2 Jan'), contains('كانون الثاني'));
    expect(tr('8:00 PM'), '8:00 م');
    expect(tr('JOD 24 / hr'), contains('ساعة'));
  });

  test('names stay as they are and English is never touched', () {
    expect(tr('Omar Haddad'), 'Omar Haddad');
    expect(gameName('Easy morning run'), 'Easy morning run');
    expect(gameName('Saturday padel'), 'بادل السبت');
    AppLang.code.value = 'en';
    expect(tr('Home'), 'Home');
  });
}
