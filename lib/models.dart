/// A podcast episode: audio data from the Acast feed, optionally enriched
/// with the article text of the matching page on bpluspodcast.com.
class Episode {
  Episode({
    required this.id,
    required this.title,
    required this.published,
    this.number,
    this.season,
    this.subtitle = '',
    this.durationSec = 0,
    this.audioUrl = '',
    this.audioSize = 0,
    this.imageUrl = '',
    this.notesHtml = '',
    this.acastSlug,
    this.articleHtml,
    this.articleTitle,
    this.webUrl,
    this.wpId,
  });

  /// Acast GUID, `wp-<id>` for text-only episode pages or `blog-<id>` for
  /// blog articles.
  final String id;
  String title;
  DateTime published;
  int? number;
  int? season;
  String subtitle;
  int durationSec;
  String audioUrl;
  int audioSize;
  String imageUrl;

  /// Show notes from the Acast feed (HTML).
  String notesHtml;
  String? acastSlug;

  /// Article text from the website (HTML), if available.
  String? articleHtml;
  String? articleTitle;
  String? webUrl;
  int? wpId;

  bool get hasAudio => audioUrl.isNotEmpty;
  bool get isBlog => id.startsWith('blog-');

  /// Id of the underlying episode (strips the `#de` suffix of the German
  /// audio version).
  String get baseId => id.split('#').first;
  bool get hasArticle => articleHtml != null && articleHtml!.isNotEmpty;

  /// Smaller cover via Acast's image resizer (saves a lot of storage).
  String get thumbUrl {
    const prefix = 'https://assets.pippa.io/';
    if (imageUrl.startsWith(prefix)) {
      return 'https://open-images.acast.com/${imageUrl.substring(prefix.length)}?height=500';
    }
    return imageUrl;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'published': published.toIso8601String(),
    'number': number,
    'season': season,
    'subtitle': subtitle,
    'durationSec': durationSec,
    'audioUrl': audioUrl,
    'audioSize': audioSize,
    'imageUrl': imageUrl,
    'notesHtml': notesHtml,
    'acastSlug': acastSlug,
    'articleHtml': articleHtml,
    'articleTitle': articleTitle,
    'webUrl': webUrl,
    'wpId': wpId,
  };

  factory Episode.fromJson(Map<String, dynamic> j) => Episode(
    id: j['id'] as String,
    title: j['title'] as String? ?? '',
    published:
        DateTime.tryParse(j['published'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
    number: j['number'] as int?,
    season: j['season'] as int?,
    subtitle: j['subtitle'] as String? ?? '',
    durationSec: j['durationSec'] as int? ?? 0,
    audioUrl: j['audioUrl'] as String? ?? '',
    audioSize: j['audioSize'] as int? ?? 0,
    imageUrl: j['imageUrl'] as String? ?? '',
    notesHtml: j['notesHtml'] as String? ?? '',
    acastSlug: j['acastSlug'] as String?,
    articleHtml: j['articleHtml'] as String?,
    articleTitle: j['articleTitle'] as String?,
    webUrl: j['webUrl'] as String?,
    wpId: j['wpId'] as int?,
  );
}

String formatDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

String formatDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

String formatBytes(int b) {
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
  if (b < 1024 * 1024 * 1024) {
    return '${(b / 1024 / 1024).toStringAsFixed(0)} MB';
  }
  return '${(b / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
}
