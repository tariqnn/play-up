import 'package:flutter/material.dart' as m;
import 'package:flutter/widgets.dart' hide Text;
import 'package:shared_preferences/shared_preferences.dart';

import 'strings_ar.dart';

/// The app language. Every visible text goes through [tr], so switching
/// language needs no separate screens.
class AppLang {
  static final code = ValueNotifier<String>('en');
  static bool get ar => code.value == 'ar';

  static Future<void> initialize() async {
    final saved = (await SharedPreferences.getInstance()).getString('language');
    final device = WidgetsBinding.instance.platformDispatcher.locale;
    code.value = saved ?? (device.languageCode == 'ar' ? 'ar' : 'en');
  }

  static Future<void> set(String value) async {
    code.value = value;
    refreshWholeApp();
    await (await SharedPreferences.getInstance()).setString('language', value);
  }
}

/// Rebuilds every widget, including `const` ones, after the language or the
/// colours change, without losing the current page.
void refreshWholeApp() {
  void visit(Element element) {
    element.markNeedsBuild();
    element.visitChildren(visit);
  }

  WidgetsBinding.instance.addPostFrameCallback((_) {
    WidgetsBinding.instance.rootElement?.visitChildren(visit);
  });
  WidgetsBinding.instance.scheduleFrame();
}

class _Pattern {
  _Pattern(String source, this.target)
    : expression = RegExp(
        '^${source.split('{}').map(RegExp.escape).join('(.+?)')}\$',
        dotAll: true,
      );
  final RegExp expression;
  final String target;
}

final _patterns = <_Pattern>[
  for (final entry in kArabic.entries)
    if (entry.key.contains('{}')) _Pattern(entry.key, entry.value),
]..sort((a, b) => b.expression.pattern.length - a.expression.pattern.length);

final _cache = <String, String>{};

/// Translates [source] when the app is in Arabic and returns it unchanged when
/// it has no translation, such as a player's name.
String tr(String source) {
  if (!AppLang.ar || source.trim().isEmpty) return source;
  final cached = _cache[source];
  if (cached != null) return cached;
  if (_cache.length > 4000) _cache.clear();
  return _cache[source] = _translate(source, 0);
}

String _translate(String source, int depth) {
  final exact = kArabic[source];
  if (exact != null) return exact;
  if (depth > 4) return source;
  for (final separator in const ['  •  ', ' • ', ' · ', '\n', ' | ']) {
    if (source.contains(separator)) {
      return source
          .split(separator)
          .map((part) => _translate(part, depth + 1))
          .join(separator);
    }
  }
  for (final pattern in _patterns) {
    final match = pattern.expression.firstMatch(source);
    if (match == null) continue;
    var result = pattern.target;
    for (var i = 1; i <= match.groupCount; i++) {
      result = result.replaceFirst(
        '{}',
        _translate(match.group(i)!, depth + 1),
      );
    }
    return result;
  }
  return _dates(source);
}

const _days = {
  'Mon': 'الاثنين',
  'Tue': 'الثلاثاء',
  'Wed': 'الأربعاء',
  'Thu': 'الخميس',
  'Fri': 'الجمعة',
  'Sat': 'السبت',
  'Sun': 'الأحد',
};

/// Month names the way they are said in Jordan.
const _months = {
  'Jan': 'كانون الثاني',
  'Feb': 'شباط',
  'Mar': 'آذار',
  'Apr': 'نيسان',
  'May': 'أيار',
  'Jun': 'حزيران',
  'Jul': 'تموز',
  'Aug': 'آب',
  'Sep': 'أيلول',
  'Oct': 'تشرين الأول',
  'Nov': 'تشرين الثاني',
  'Dec': 'كانون الأول',
};

final _dayName = RegExp(
  r'\b(Mon|Tue|Wed|Thu|Fri|Sat|Sun)(day|sday|nesday|rsday|urday)?(?=$|,|،| \d{1,2}(?:$| |,|:\d\d [AP]M)| · )',
);
final _dayComma = RegExp('(${_days.values.join('|')}),');
final _monthName = RegExp(
  r'(\d{1,2}\s)(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\b',
);
final _clock = RegExp(r'(\d{1,2}(?::\d{2})?)[\s\u202f]?(AM|PM)\b');

String _dates(String source) => source
    .replaceAllMapped(_dayName, (match) => _days[match[1]]!)
    .replaceAllMapped(_dayComma, (match) => match[1]!)
    .replaceAll('، ', ' ')
    .replaceAllMapped(_monthName, (match) => '${match[1]}${_months[match[2]]}')
    .replaceAllMapped(
      _clock,
      (match) => '${match[1]} ${match[2] == 'AM' ? 'ص' : 'م'}',
    )
    .replaceAllMapped(RegExp(r'JOD ([\d.,]+)'), (match) => '${match[1]} د.أ')
    .replaceAll(' / hr', ' / ساعة');

/// Drop-in replacement for Flutter's Text that speaks the app language.
final _autoName = RegExp(
  r'^(Mon|Tues|Wednes|Thurs|Fri|Satur|Sun)day (basketball|football|padel|volleyball|tennis|run|ride)$',
);
const _gameWords = {
  'basketball': 'سلة',
  'football': 'كرة قدم',
  'padel': 'بادل',
  'volleyball': 'طائرة',
  'tennis': 'تنس',
  'run': 'ركضة',
  'ride': 'جولة دراجات',
};

/// A game's name as the host wrote it. Only the names PlayUp makes itself,
/// such as "Saturday padel", are translated.
String gameName(String title) {
  final match = AppLang.ar ? _autoName.firstMatch(title) : null;
  return match == null
      ? title
      : '${_gameWords[match[2]]} ${_dates(match[1]!.substring(0, 3))}';
}

final _arabicLetter = RegExp('[\\u0600-\\u06FF]');

class Text extends StatelessWidget {
  const Text(
    String this.data, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.textWidthBasis,
    this.textHeightBehavior,
  }) : span = null,
       asWritten = false;

  /// Shows words people wrote themselves, without translating them.
  const Text.asWritten(
    String this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.overflow,
    this.maxLines,
  }) : span = null,
       asWritten = true,
       strutStyle = null,
       textDirection = null,
       locale = null,
       softWrap = null,
       textScaler = null,
       semanticsLabel = null,
       textWidthBasis = null,
       textHeightBehavior = null;

  const Text.rich(
    InlineSpan this.span, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.textWidthBasis,
    this.textHeightBehavior,
  }) : data = null,
       asWritten = false;

  final String? data;
  final bool asWritten;
  final InlineSpan? span;
  final TextStyle? style;
  final StrutStyle? strutStyle;
  final TextAlign? textAlign;
  final TextDirection? textDirection;
  final Locale? locale;
  final bool? softWrap;
  final TextOverflow? overflow;
  final TextScaler? textScaler;
  final int? maxLines;
  final String? semanticsLabel;
  final TextWidthBasis? textWidthBasis;
  final TextHeightBehavior? textHeightBehavior;

  @override
  Widget build(BuildContext context) {
    if (span != null) {
      return m.Text.rich(
        span!,
        style: style,
        strutStyle: strutStyle,
        textAlign: textAlign,
        textDirection: textDirection,
        locale: locale,
        softWrap: softWrap,
        overflow: overflow,
        textScaler: textScaler,
        maxLines: maxLines,
        semanticsLabel: semanticsLabel,
        textWidthBasis: textWidthBasis,
        textHeightBehavior: textHeightBehavior,
      );
    }
    final shown = asWritten ? gameName(data!) : tr(data!);
    // English words and lone numbers keep their own order inside Arabic pages.
    final latin =
        AppLang.ar && textDirection == null && !_arabicLetter.hasMatch(shown);
    return m.Text(
      shown,
      style: style,
      strutStyle: strutStyle,
      textAlign: latin && (textAlign == null || textAlign == TextAlign.start)
          ? TextAlign.right
          : textAlign,
      textDirection: latin ? TextDirection.ltr : textDirection,
      locale: locale,
      softWrap: softWrap,
      overflow: overflow,
      textScaler: textScaler,
      maxLines: maxLines,
      semanticsLabel: semanticsLabel == null ? null : tr(semanticsLabel!),
      textWidthBasis: textWidthBasis,
      textHeightBehavior: textHeightBehavior,
    );
  }
}
