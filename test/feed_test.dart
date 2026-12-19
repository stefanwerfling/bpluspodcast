import 'package:bpluspodcast/feed.dart';
import 'package:bpluspodcast/models.dart';
import 'package:bpluspodcast/translator.dart';
import 'package:flutter_test/flutter_test.dart';

const _feed = '''<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd" xmlns:acast="https://schema.acast.com/1.0/">
<channel>
<item>
  <title>خلاصه کتاب  روانشناسی پول</title>
  <pubDate>Wed, 16 Dec 2026 15:33:30 GMT</pubDate>
  <itunes:duration>1:18:54</itunes:duration>
  <enclosure url="https://sphinx.acast.com/x/media.mp3" length="75758445" type="audio/mpeg"/>
  <guid isPermaLink="false">6b22adfe1deddfca6d076a47</guid>
  <acast:episodeId>6b22adfe1deddfca6d076a47</acast:episodeId>
  <itunes:episode>122</itunes:episode>
  <itunes:subtitle>روان‌شناسی تصمیم‌های مالی</itunes:subtitle>
  <itunes:image href="https://assets.pippa.io/shows/abc/cover.jpeg"/>
  <description><![CDATA[<p>متن</p><hr><p style='color:grey'> Hosted on Acast. See acast.com/privacy</p>]]></description>
</item>
<item>
  <title>1-9: The Tipping Point (خلاصه‌ی کتاب نقطه‌ی عطف)</title>
  <pubDate>Mon, 01 Jan 2024 10:00:00 GMT</pubDate>
  <itunes:duration>3600</itunes:duration>
  <enclosure url="https://sphinx.acast.com/y/media.mp3" length="100" type="audio/mpeg"/>
  <guid isPermaLink="false">aaaaaaaaaaaaaaaaaaaaaaaa</guid>
  <acast:episodeUrl>tipping</acast:episodeUrl>
</item>
<item>
  <title>6-91تغییر</title>
  <pubDate>Wed, 16 Dec 2026 10:00:00 GMT</pubDate>
  <guid isPermaLink="false">bbbbbbbbbbbbbbbbbbbbbbbb</guid>
</item>
</channel></rss>''';

void main() {
  test('parses the Acast feed', () {
    final eps = parseAcastFeed(_feed);
    expect(eps, hasLength(3));
    final e = eps.first;
    expect(e.id, '6b22adfe1deddfca6d076a47');
    expect(e.number, 122);
    expect(e.durationSec, 4734);
    expect(e.audioSize, 75758445);
    expect(e.published, DateTime.utc(2026, 12, 16, 15, 33, 30));
    expect(e.notesHtml, '<p>متن</p>');
    expect(
      e.thumbUrl,
      'https://open-images.acast.com/shows/abc/cover.jpeg?height=500',
    );
    expect(eps[1].durationSec, 3600);
    expect(eps[1].acastSlug, 'tipping');
  });

  test('matches website posts to episodes by title', () {
    final eps = parseAcastFeed(_feed);
    final posts = [
      WpPost(1, DateTime.utc(2026, 12, 16), 'کتاب روانشناسی پول', '', ''),
      WpPost(2, DateTime.utc(2024, 1, 1), 'نقطه‌ عطف', '', ''),
      WpPost(3, DateTime.utc(2025, 1, 1), 'چیز دیگری', '', ''),
      WpPost(
        4,
        DateTime.utc(2026, 12, 16),
        'کتاب حکومت‌داری چینی در دنیای درحال تغییر',
        '',
        '',
      ),
    ];
    final m = matchByTitle(posts, eps);
    expect(m[1], '6b22adfe1deddfca6d076a47');
    expect(m[2], 'aaaaaaaaaaaaaaaaaaaaaaaa');
    expect(m.containsKey(3), isFalse);
    expect(m.containsKey(4), isFalse);
  });

  test('cleans article HTML and splits it into blocks', () {
    final html = cleanArticleHtml(
      '<h3><b>عنوان</b></h3><p><span>یک</span> <img src="x.png"> دو</p>'
      '<iframe src="y"></iframe><ul><li>الف</li><li>ب</li></ul>',
    );
    expect(html.contains('img'), isFalse);
    expect(html.contains('iframe'), isFalse);
    final blocks = htmlToBlocks(html);
    expect(blocks.map((b) => b.tag), ['h3', 'p', 'li', 'li']);
    expect(blocks[1].text, 'یک دو');
    expect(blocks.first.isHeading, isTrue);
  });

  test('formats durations', () {
    expect(formatDuration(const Duration(seconds: 4734)), '1:18:54');
    expect(formatDuration(const Duration(seconds: 65)), '01:05');
  });
}
