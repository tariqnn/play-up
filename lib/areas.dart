import 'location_service.dart';
import 'i18n.dart';

/// The areas people name when they say where they are, so choosing one needs no
/// connection and never lands on a village with the same name abroad.
/// Places checked on OpenStreetMap.
class Area {
  const Area(this.en, this.ar, this.latitude, this.longitude, [this.also = '']);

  final String en;
  final String ar;
  final double latitude;
  final double longitude;

  /// Other ways people spell it.
  final String also;

  bool get _isCity => cityAreas.contains(this);

  AppLocation get place {
    final arabic = AppLang.code.value == 'ar';
    return AppLocation(
      latitude: latitude,
      longitude: longitude,
      label: _isCity
          ? (arabic ? '$ar، الأردن' : '$en, Jordan')
          : (arabic ? '$ar، عمّان' : '$en, Amman'),
    );
  }
}

const ammanAreas = [
  Area('Abdoun', 'عبدون', 31.94883, 35.89266),
  Area('Sweifieh', 'الصويفية', 31.95836, 35.86387, 'swefieh swaifyeh'),
  Area('Shmeisani', 'الشميساني', 31.97347, 35.89688, 'shemisani shmesani'),
  Area('Khalda', 'خلدا', 31.99005, 35.84484, 'khelda'),
  Area('Dabouq', 'دابوق', 31.98805, 35.81130, 'dabouk'),
  Area('Um Uthaina', 'أم أذينة', 31.96407, 35.87148, 'umm othaina uthayna'),
  Area('Um Al-Summaq', 'أم السماق', 31.98333, 35.85000, 'umm summaq sumaq'),
  Area('Tla’ Al-Ali', 'تلاع العلي', 32.00888, 35.86514, 'tlaa telaa ali'),
  Area('Al-Rabieh', 'الرابية', 31.97385, 35.88373, 'rabia rabiah'),
  Area('Al-Gardens', 'الجاردنز', 31.98532, 35.88069, 'gardenz'),
  Area('Jabal Amman', 'جبل عمّان', 31.95070, 35.92147),
  Area('Jabal Al-Weibdeh', 'جبل اللويبدة', 31.95570, 35.92785, 'lweibdeh'),
  Area('Jabal Al-Hussein', 'جبل الحسين', 31.96745, 35.91769, 'hussain'),
  Area('Downtown', 'وسط البلد', 31.95256, 35.93214, 'balad'),
  Area('Jubeiha', 'الجبيهة', 32.01890, 35.88193, 'jubaiha jbeiha'),
  Area('Sweileh', 'صويلح', 32.02500, 35.83805, 'swaileh suwaylih'),
  Area('Abu Nseir', 'أبو نصير', 32.05199, 35.88054, 'nusair'),
  Area('Shafa Badran', 'شفا بدران', 32.04016, 35.90721),
  Area('Tabarbour', 'طبربور', 32.00305, 35.94722),
  Area('Marka', 'ماركا', 31.97772, 35.98014),
  Area('Al-Bayader', 'البيادر', 31.94684, 35.83875),
  Area('Wadi Al-Seer', 'وادي السير', 31.95459, 35.82991, 'seir'),
  Area('Marj Al-Hamam', 'مرج الحمام', 31.90165, 35.85170, 'hammam'),
];

const cityAreas = [
  Area('Zarqa', 'الزرقاء', 32.06684, 36.08857, 'zarka'),
  Area('Irbid', 'إربد', 32.55560, 35.84930),
  Area('Salt', 'السلط', 32.03907, 35.72698),
  Area('Madaba', 'مادبا', 31.71659, 35.79438),
  Area('Aqaba', 'العقبة', 29.52664, 35.00754),
  Area('Jerash', 'جرش', 32.28123, 35.90100),
  Area('Karak', 'الكرك', 31.18472, 35.70472, 'kerak'),
  Area('Fuheis', 'الفحيص', 32.00974, 35.76898, 'fuhais'),
];

/// Small spelling differences do not matter: أ/ا, ة/ه, "Al-", dashes, capitals.
String _plain(String text) => text
    .toLowerCase()
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ة', 'ه')
    .replaceAll('ى', 'ي')
    .replaceAll(RegExp('[\u064B-\u0652’\'`]'), '')
    .replaceAll('-', ' ')
    .split(RegExp(r'\s+'))
    .where((word) => word.isNotEmpty && word != 'al')
    .map(
      (word) =>
          word.length > 4 && word.startsWith('ال') ? word.substring(2) : word,
    )
    .join(' ');

List<Area> findAreas(String query) {
  final wanted = _plain(query);
  if (wanted.length < 2) return const [];
  bool starts(String name) => ' ${_plain(name)}'.contains(' $wanted');
  return [
    for (final area in const [...ammanAreas, ...cityAreas])
      if (starts(area.en) || starts(area.ar) || starts(area.also)) area,
  ];
}
