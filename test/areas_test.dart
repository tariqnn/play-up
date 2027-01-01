import 'package:flutter_test/flutter_test.dart';
import 'package:playup/areas.dart';

void main() {
  test('people find their area however they spell it', () {
    String? first(String text) => findAreas(text).firstOrNull?.en;
    expect(first('Khalda'), 'Khalda');
    expect(first('khelda'), 'Khalda');
    expect(first('خلدا'), 'Khalda');
    expect(first('شميساني'), 'Shmeisani');
    expect(first('الشميساني'), 'Shmeisani');
    expect(first('Shemisani'), 'Shmeisani');
    expect(first('ام اذينه'), 'Um Uthaina');
    expect(first('hussein'), 'Jabal Al-Hussein');
    expect(first('اربد'), 'Irbid');
    expect(first('London'), isNull);
    expect(first('a'), isNull);
  });

  test('every area is in Jordan, and Amman areas are in Amman', () {
    for (final area in ammanAreas) {
      expect(area.latitude, inInclusiveRange(31.85, 32.1), reason: area.en);
      expect(area.longitude, inInclusiveRange(35.75, 36.05), reason: area.en);
      expect(area.place.label, '${area.en}, Amman');
    }
    for (final area in cityAreas) {
      expect(area.latitude, inInclusiveRange(29.4, 32.7), reason: area.en);
      expect(area.longitude, inInclusiveRange(34.9, 36.2), reason: area.en);
      expect(area.place.label, '${area.en}, Jordan');
    }
  });
}
