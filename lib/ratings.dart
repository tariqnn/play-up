/// Ratings of places. Only two kinds exist: what PlayUp players gave after
/// playing there, and what Google Maps says. Nothing is ever made up.
library;

/// "4.6 (5)" from the scores players gave, or empty while nobody has.
///
/// The old free-text "rating" on a record was typed in by hand and is ignored.
String playerRating(Map<String, dynamic> d) {
  final sum = d['ratingSum'], count = d['ratingCount'];
  if (sum is! num || count is! num || count < 1) return '';
  final average = sum / count;
  if (!average.isFinite || average < 1 || average > 5) return '';
  return '${average.toStringAsFixed(1)} (${count.toInt()})';
}

/// The venue's own stars on Google Maps, with the page they come from.
class GoogleRating {
  const GoogleRating({
    required this.stars,
    required this.count,
    required this.url,
  });
  final double stars;
  final int count;
  final Uri url;

  String get label => '${stars.toStringAsFixed(1)} ($count)';

  static GoogleRating? from(Map<String, dynamic> d) {
    final stars = d['googleRating'], count = d['googleRatingCount'];
    final url = Uri.tryParse('${d['googleMapsUrl'] ?? ''}');
    if (stars is! num ||
        count is! num ||
        stars < 1 ||
        stars > 5 ||
        count < 1 ||
        url == null ||
        url.scheme != 'https' ||
        !(url.host == 'google.com' || url.host.endsWith('.google.com'))) {
      return null;
    }
    return GoogleRating(
      stars: stars.toDouble(),
      count: count.toInt(),
      url: url,
    );
  }
}
