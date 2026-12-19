import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import 'models.dart';

const acastShowId = '65417dfc6143f1001280fb90';
const acastFeedUrl = 'https://feeds.acast.com/public/shows/$acastShowId';
const wpBase = 'https://bpluspodcast.com/wp-json/wp/v2';
const wpPodcastCategoryFallback = 1918;

/// A website post (podcast category only).
class WpPost {
  WpPost(this.id, this.date, this.title, this.link, this.contentHtml);
  final int id;
  final DateTime date;
  final String title;
  final String link;
  final String contentHtml;
}

/// Fetches a URL with timeout and retries – the website is often slow.
Future<http.Response> fetchWithRetry(
  http.Client client,
  Uri uri, {
  Duration timeout = const Duration(seconds: 60),
  int retries = 3,
}) async {
  Object? lastError;
  for (var attempt = 0; attempt < retries; attempt++) {
    try {
      final r = await client
          .get(uri, headers: {'User-Agent': 'BPlusOffline/1.0 (Podcast-App)'})
          .timeout(timeout);
      if (r.statusCode == 200) return r;
      lastError = HttpException('HTTP ${r.statusCode}', uri: uri);
      if (r.statusCode >= 400 && r.statusCode < 500) break;
    } catch (e) {
      lastError = e;
    }
    await Future<void>.delayed(Duration(seconds: 2 * (attempt + 1)));
  }
  throw lastError ?? Exception('Download failed: $uri');
}

XmlElement? _child(XmlElement e, String qualifiedName) {
  for (final c in e.childElements) {
    if (c.name.qualified == qualifiedName) return c;
  }
  return null;
}

int _parseDuration(String s) {
  s = s.trim();
  if (s.isEmpty) return 0;
  final parts = s.split(':').map((p) => int.tryParse(p.trim()) ?? 0).toList();
  var sec = 0;
  for (final p in parts) {
    sec = sec * 60 + p;
  }
  return sec;
}

/// Parses the Acast RSS feed.
List<Episode> parseAcastFeed(String xml) {
  final doc = XmlDocument.parse(xml);
  final out = <Episode>[];
  for (final item in doc.findAllElements('item')) {
    final guid =
        _child(item, 'acast:episodeId')?.innerText.trim() ??
        _child(item, 'guid')?.innerText.trim();
    if (guid == null || guid.isEmpty) continue;
    final enclosure = _child(item, 'enclosure');
    DateTime published;
    try {
      published = HttpDate.parse(
        _child(item, 'pubDate')?.innerText.trim() ?? '',
      );
    } catch (_) {
      published = DateTime.fromMillisecondsSinceEpoch(0);
    }
    out.add(
      Episode(
        id: guid,
        title: (_child(item, 'title')?.innerText ?? '').trim(),
        published: published,
        number: int.tryParse(
          _child(item, 'itunes:episode')?.innerText.trim() ?? '',
        ),
        season: int.tryParse(
          _child(item, 'itunes:season')?.innerText.trim() ?? '',
        ),
        subtitle: (_child(item, 'itunes:subtitle')?.innerText ?? '').trim(),
        durationSec: _parseDuration(
          _child(item, 'itunes:duration')?.innerText ?? '',
        ),
        audioUrl: enclosure?.getAttribute('url') ?? '',
        audioSize: int.tryParse(enclosure?.getAttribute('length') ?? '') ?? 0,
        imageUrl: _child(item, 'itunes:image')?.getAttribute('href') ?? '',
        notesHtml: _stripAcastFooter(
          _child(item, 'description')?.innerText ?? '',
        ),
        acastSlug: _child(item, 'acast:episodeUrl')?.innerText.trim(),
      ),
    );
  }
  return out;
}

String _stripAcastFooter(String html) {
  final i = html.lastIndexOf('<hr>');
  if (i >= 0 && html.substring(i).contains('Hosted on Acast')) {
    return html.substring(0, i).trim();
  }
  return html.trim();
}

/// Removes elements that don't work offline or get in the way.
String cleanArticleHtml(String html) {
  final frag = html_parser.parseFragment(html);
  for (final tag in [
    'img',
    'iframe',
    'script',
    'style',
    'figure',
    'video',
    'audio',
    'noscript',
  ]) {
    for (final e in frag.querySelectorAll(tag)) {
      e.remove();
    }
  }
  return frag.outerHtml.trim();
}

String htmlToText(String html) => html_parser.parseFragment(html).text ?? '';

Future<int> _podcastCategoryId(http.Client client) async {
  try {
    final r = await fetchWithRetry(
      client,
      Uri.parse('$wpBase/categories?slug=podcast&_fields=id'),
      retries: 2,
    );
    final list = jsonDecode(r.body) as List;
    if (list.isNotEmpty) return (list.first as Map)['id'] as int;
  } catch (_) {}
  return wpPodcastCategoryFallback;
}

/// Loads all episode posts via the WordPress REST API
/// (much faster than the HTML pages).
Future<List<WpPost>> fetchWpPodcastPosts(http.Client client) async {
  final cat = await _podcastCategoryId(client);
  final out = <WpPost>[];
  var page = 1;
  var totalPages = 1;
  do {
    final r = await fetchWithRetry(
      client,
      Uri.parse(
        '$wpBase/posts?categories=$cat&per_page=100&page=$page'
        '&_fields=id,date_gmt,title,link,content',
      ),
      timeout: const Duration(seconds: 120),
    );
    totalPages = int.tryParse(r.headers['x-wp-totalpages'] ?? '') ?? 1;
    for (final p in jsonDecode(r.body) as List) {
      final m = p as Map<String, dynamic>;
      out.add(
        WpPost(
          m['id'] as int,
          DateTime.tryParse('${m['date_gmt']}Z') ??
              DateTime.fromMillisecondsSinceEpoch(0),
          htmlToText((m['title'] as Map)['rendered'] as String? ?? '').trim(),
          m['link'] as String? ?? '',
          cleanArticleHtml((m['content'] as Map)['rendered'] as String? ?? ''),
        ),
      );
    }
    page++;
  } while (page <= totalPages);
  return out;
}

final _acastEmbed = RegExp(r'embed\.acast\.com/[^/"]+/([^?"/&\s]+)');

/// Fallback: reads the (slow) HTML page and looks for the embedded Acast
/// player to match the episode unambiguously.
Future<String?> scrapeAcastIdFromPage(http.Client client, String url) async {
  final r = await fetchWithRetry(
    client,
    Uri.parse(url),
    timeout: const Duration(seconds: 90),
    retries: 2,
  );
  return _acastEmbed.firstMatch(r.body)?.group(1);
}

/// Normalizes Persian titles for comparison.
String normalizeTitle(String s) {
  s = s
      .replaceAll('ي', 'ی')
      .replaceAll('ك', 'ک')
      .replaceAll('‌ی', '') // "نقطه‌ی" == "نقطه‌"
      .replaceAll(RegExp(r'خلاصه(ی)?|کتاب'), '')
      .toLowerCase();
  return s.replaceAll(RegExp(r'[\s‌‏‎«»"“”:;؛،,.\-–—|!?؟()\[\]0-9۰-۹]'), '');
}

/// Matches website posts to Acast episodes by title.
/// Returns wpId -> acastId (confident matches only).
Map<int, String> matchByTitle(List<WpPost> posts, List<Episode> episodes) {
  final normEp = {for (final e in episodes) e.id: normalizeTitle(e.title)};
  final result = <int, String>{};
  final used = <String>{};
  for (final p in posts) {
    final n = normalizeTitle(p.title);
    if (n.length < 3) continue;
    final candidates = episodes.where((e) {
      final en = normEp[e.id]!;
      // The website title is usually contained in the (longer) Acast title.
      // The reverse is only trusted if the Acast title is not much shorter,
      // otherwise a short title like "تغییر" would match many posts.
      return en.isNotEmpty &&
          (en.contains(n) || (n.contains(en) && en.length >= n.length * 0.6));
    }).toList();
    if (candidates.isEmpty) continue;
    // Multiple candidates: pick the closest by date, at most 60 days apart.
    candidates.sort(
      (a, b) => (a.published.difference(p.date).abs()).compareTo(
        b.published.difference(p.date).abs(),
      ),
    );
    final best = candidates.first;
    if (candidates.length > 1 &&
        best.published.difference(p.date).abs() > const Duration(days: 60)) {
      continue;
    }
    if (used.contains(best.id)) continue;
    used.add(best.id);
    result[p.id] = best.id;
  }
  return result;
}
