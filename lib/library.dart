import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'feed.dart';
import 'models.dart';

/// Status of a running sync, as a localization key plus arguments.
class SyncStatus {
  const SyncStatus(this.key, [this.args = const {}]);
  final String key;
  final Map<String, Object> args;
}

/// Central offline library: episode metadata, articles, listening progress
/// and settings. Everything is stored as JSON in the app support directory.
class Library extends ChangeNotifier {
  late Directory root;
  late Directory audioDir;
  late Directory coverDir;
  late Directory translationDir;
  late Directory transcriptDir;
  late Directory modelDir;

  List<Episode> episodes = [];

  /// Blog articles (text only), newest first.
  List<Episode> blog = [];
  DateTime? _blogSyncedAt;
  final Set<String> downloaded = {};

  // Listening progress / settings
  final Map<String, int> positionsMs = {};
  final Set<String> finished = {};
  double fontSize = 19;
  double speed = 1.0;

  /// 'system', 'en', 'de' or 'fa'.
  String language = 'system';

  /// 'online' or 'device' (on-device ML Kit, Android/iOS only).
  String translationEngine = 'online';
  DateTime? lastSync;

  /// Audio transcription (opt-in, needs a downloaded speech model).
  bool transcriptionEnabled = false;
  String speechModelId = 'givia-v6';

  /// Process the German-version queue only while the phone is charging.
  bool voiceOnlyCharging = true;

  /// Run whisper on the GPU (OpenCL) where available.
  bool useGpu = false;

  /// Android TTS voice name for German read-aloud ('' = engine default).
  String ttsVoice = '';
  double ttsRate = 0.5;

  /// Cache of the HTML fallback matching: wpId -> acastId ('' = no match).
  final Map<int, String> _scrapedMap = {};

  bool syncing = false;
  SyncStatus? syncStatus;

  /// Localization key of the last sync error, if any.
  String? syncError;
  String? syncErrorDetail;

  final http.Client client = http.Client();
  final Map<String, Future<File?>> _coverJobs = {};

  File get _libraryFile => File('${root.path}/library.json');
  File get _stateFile => File('${root.path}/state.json');
  File get _blogFile => File('${root.path}/blog.json');

  File audioFile(Episode e) => File('${audioDir.path}/${e.id}.mp3');
  File coverFile(Episode e) => File('${coverDir.path}/${e.baseId}.jpg');
  File translationFile(Episode e, String lang) =>
      File('${translationDir.path}/${e.id}_$lang.json');

  /// Per-paragraph translation cache, so an interrupted or partly failed
  /// translation resumes instead of starting over. [key] names the source
  /// text (an episode article or a transcript).
  File translationPartsFile(String key, String lang) =>
      File('${translationDir.path}/${key}_$lang.parts.json');

  /// Transcript of the episode audio in [lang] ('fa' = original).
  File transcriptFile(Episode e, String lang) =>
      File('${transcriptDir.path}/${e.baseId}_$lang.json');

  /// Generated read-aloud audio of the translated transcript.
  File voiceAudioFile(Episode e, String lang) =>
      File('${audioDir.path}/${e.baseId}_$lang.m4a');

  bool isDownloaded(Episode e) => downloaded.contains(e.id);

  Episode? byId(String id) {
    for (final e in episodes) {
      if (e.id == id) return e;
    }
    for (final e in blog) {
      if (e.id == id) return e;
    }
    return null;
  }

  Future<void> init() async {
    final base = await getApplicationSupportDirectory();
    root = Directory('${base.path}/bplus');
    audioDir = Directory('${root.path}/audio');
    coverDir = Directory('${root.path}/covers');
    translationDir = Directory('${root.path}/translations');
    transcriptDir = Directory('${root.path}/transcripts');
    modelDir = Directory('${root.path}/models');
    for (final d in [
      root,
      audioDir,
      coverDir,
      translationDir,
      transcriptDir,
      modelDir,
    ]) {
      await d.create(recursive: true);
    }
    try {
      if (await _libraryFile.exists()) {
        final j = jsonDecode(
          await _libraryFile.readAsString(),
        ) as Map<String, dynamic>;
        episodes = (j['episodes'] as List)
            .map((e) => Episode.fromJson(e as Map<String, dynamic>))
            .toList();
        lastSync = DateTime.tryParse(j['lastSync'] as String? ?? '');
        (j['scraped'] as Map<String, dynamic>? ?? {}).forEach(
          (k, v) => _scrapedMap[int.parse(k)] = v as String,
        );
      }
    } catch (e) {
      debugPrint('library.json corrupt: $e');
    }
    try {
      if (await _blogFile.exists()) {
        final j =
            jsonDecode(await _blogFile.readAsString()) as Map<String, dynamic>;
        blog = (j['posts'] as List)
            .map((e) => Episode.fromJson(e as Map<String, dynamic>))
            .toList();
        _blogSyncedAt = DateTime.tryParse(j['syncedAt'] as String? ?? '');
      }
    } catch (e) {
      debugPrint('blog.json corrupt: $e');
    }
    try {
      if (await _stateFile.exists()) {
        final j =
            jsonDecode(await _stateFile.readAsString()) as Map<String, dynamic>;
        (j['positions'] as Map<String, dynamic>? ?? {}).forEach(
          (k, v) => positionsMs[k] = v as int,
        );
        finished.addAll((j['finished'] as List? ?? []).cast<String>());
        fontSize = (j['fontSize'] as num?)?.toDouble() ?? fontSize;
        speed = (j['speed'] as num?)?.toDouble() ?? speed;
        language = j['language'] as String? ?? language;
        translationEngine =
            j['translationEngine'] as String? ?? translationEngine;
        transcriptionEnabled =
            j['transcriptionEnabled'] as bool? ?? transcriptionEnabled;
        speechModelId = j['speechModelId'] as String? ?? speechModelId;
        voiceOnlyCharging =
            j['voiceOnlyCharging'] as bool? ?? voiceOnlyCharging;
        useGpu = j['useGpuOpenCl'] as bool? ?? useGpu;
        ttsVoice = j['ttsVoice'] as String? ?? ttsVoice;
        ttsRate = (j['ttsRate'] as num?)?.toDouble() ?? ttsRate;
      }
    } catch (e) {
      debugPrint('state.json corrupt: $e');
    }
    await for (final f in audioDir.list()) {
      if (f is File && f.path.endsWith('.mp3')) {
        downloaded.add(f.uri.pathSegments.last.replaceAll('.mp3', ''));
      }
    }
    notifyListeners();
  }

  Future<void> _writeAtomic(File f, String content) async {
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(content, flush: true);
    await tmp.rename(f.path);
  }

  Future<void> _saveLibrary() => _writeAtomic(
    _libraryFile,
    jsonEncode({
      'lastSync': lastSync?.toIso8601String(),
      'episodes': episodes.map((e) => e.toJson()).toList(),
      'scraped': _scrapedMap.map((k, v) => MapEntry('$k', v)),
    }),
  );

  Timer? _stateTimer;

  /// Persists progress and settings (debounced to limit disk writes).
  void saveState({bool immediate = false}) {
    _stateTimer?.cancel();
    Future<void> write() => _writeAtomic(
      _stateFile,
      jsonEncode({
        'positions': positionsMs,
        'finished': finished.toList(),
        'fontSize': fontSize,
        'speed': speed,
        'language': language,
        'translationEngine': translationEngine,
        'transcriptionEnabled': transcriptionEnabled,
        'speechModelId': speechModelId,
        'voiceOnlyCharging': voiceOnlyCharging,
        'useGpuOpenCl': useGpu,
        'ttsVoice': ttsVoice,
        'ttsRate': ttsRate,
      }),
    );
    if (immediate) {
      write();
    } else {
      _stateTimer = Timer(const Duration(seconds: 2), write);
    }
  }

  void setPosition(Episode e, Duration pos) {
    positionsMs[e.id] = pos.inMilliseconds;
    saveState();
  }

  Duration position(Episode e) =>
      Duration(milliseconds: positionsMs[e.id] ?? 0);

  double progress(Episode e) {
    if (finished.contains(e.id)) return 1;
    if (e.durationSec <= 0) return 0;
    return (position(e).inMilliseconds / (e.durationSec * 1000)).clamp(0, 1);
  }

  void setFinished(Episode e, bool value) {
    if (value) {
      finished.add(e.id);
      positionsMs.remove(e.id);
    } else {
      finished.remove(e.id);
    }
    saveState();
    notifyListeners();
  }

  void _setAndSave(void Function() change) {
    change();
    saveState();
    notifyListeners();
  }

  void setFontSize(double v) => _setAndSave(() => fontSize = v);
  void setSpeed(double v) => _setAndSave(() => speed = v);
  void setLanguage(String v) => _setAndSave(() => language = v);
  void setTranslationEngine(String v) =>
      _setAndSave(() => translationEngine = v);
  void setTranscriptionEnabled(bool v) =>
      _setAndSave(() => transcriptionEnabled = v);
  void setSpeechModel(String v) => _setAndSave(() => speechModelId = v);
  void setUseGpu(bool v) => _setAndSave(() => useGpu = v);
  void setVoiceOnlyCharging(bool v) => _setAndSave(() => voiceOnlyCharging = v);
  void setTtsVoice(String v) => _setAndSave(() => ttsVoice = v);
  void setTtsRate(double v) => _setAndSave(() => ttsRate = v);

  /// Notifies listeners after an external change (e.g. a new transcript).
  void touch() => notifyListeners();

  void markDownloaded(Episode e, bool value) {
    value ? downloaded.add(e.id) : downloaded.remove(e.id);
    notifyListeners();
  }

  Future<void> deleteAudio(Episode e) async {
    final f = audioFile(e);
    if (await f.exists()) await f.delete();
    markDownloaded(e, false);
  }

  Future<int> usedBytes() async {
    var total = 0;
    await for (final f in root.list(recursive: true)) {
      if (f is File) total += await f.length();
    }
    return total;
  }

  /// Returns the local cover, downloading it once if needed.
  Future<File?> ensureCover(Episode e) {
    final f = coverFile(e);
    if (f.existsSync()) return Future.value(f);
    if (e.imageUrl.isEmpty) return Future.value(null);
    return _coverJobs.putIfAbsent(e.id, () async {
      try {
        final r = await fetchWithRetry(
          client,
          Uri.parse(e.thumbUrl),
          retries: 2,
          timeout: const Duration(seconds: 30),
        );
        final tmp = File('${f.path}.tmp');
        await tmp.writeAsBytes(r.bodyBytes, flush: true);
        await tmp.rename(f.path);
        return f;
      } catch (_) {
        return null;
      } finally {
        // Allow a retry later if it failed.
        unawaited(
          Future<void>.delayed(
            const Duration(minutes: 2),
            () => _coverJobs.remove(e.id),
          ),
        );
      }
    });
  }

  /// Refreshes episodes (Acast) and articles (website).
  /// On failure the existing offline state is kept.
  Future<void> sync() async {
    if (syncing) return;
    syncing = true;
    syncError = null;
    syncErrorDetail = null;
    _status(const SyncStatus('syncEpisodes'));
    try {
      final feed = await fetchWithRetry(client, Uri.parse(acastFeedUrl));
      final fresh = parseAcastFeed(utf8.decode(feed.bodyBytes));
      if (fresh.isEmpty) throw Exception('Feed contains no episodes');

      // Keep articles from the previous state (in case the website is down).
      final old = {for (final e in episodes) e.id: e};
      for (final e in fresh) {
        final o = old[e.id];
        if (o != null) {
          e.articleHtml = o.articleHtml;
          e.articleTitle = o.articleTitle;
          e.webUrl = o.webUrl;
          e.wpId = o.wpId;
        }
      }
      final textOnlyOld = episodes.where((e) => !e.hasAudio).toList();
      episodes = [...fresh, ...textOnlyOld];
      _sort();
      await _saveLibrary();
      notifyListeners();

      _status(const SyncStatus('syncArticles'));
      List<WpPost> posts;
      try {
        posts = await fetchWpPodcastPosts(client);
      } catch (e) {
        syncError = 'errorWebsite';
        syncErrorDetail = '$e';
        lastSync = DateTime.now();
        await _saveLibrary();
        return;
      }
      _applyPosts(posts, fresh);
      await _saveLibrary();
      notifyListeners();

      // Resolve posts that could not be matched by title via their HTML page.
      final unmatched = posts
          .where(
            (p) =>
                !episodes.any((e) => e.wpId == p.id) &&
                !_scrapedMap.containsKey(p.id),
          )
          .toList();
      var done = 0;
      for (final p in unmatched) {
        _status(
          SyncStatus('syncMatching', {
            'done': ++done,
            'total': unmatched.length,
          }),
        );
        try {
          final ref = await scrapeAcastIdFromPage(client, p.link);
          _scrapedMap[p.id] = ref == null
              ? ''
              : (fresh
                        .where((e) => e.id == ref || e.acastSlug == ref)
                        .firstOrNull
                        ?.id ??
                    '');
        } catch (_) {
          // retry on next sync
        }
      }
      _applyPosts(posts, fresh);
      await _saveLibrary();
      notifyListeners();

      await _syncBlog();
      lastSync = DateTime.now();
      await _saveLibrary();
    } catch (e) {
      syncError = episodes.isEmpty ? 'errorNoConnection' : 'errorSync';
      syncErrorDetail = '$e';
    } finally {
      syncing = false;
      syncStatus = null;
      notifyListeners();
    }
  }

  void _applyPosts(List<WpPost> posts, List<Episode> fresh) {
    final map = matchByTitle(posts, fresh);
    _scrapedMap.forEach((wp, ac) {
      if (ac.isNotEmpty) map[wp] = ac; // page matching is unambiguous -> wins
    });
    final byId = {for (final e in episodes) e.id: e};
    final textOnly = <Episode>[];
    for (final p in posts) {
      final target = byId[map[p.id]];
      if (target != null) {
        target
          ..articleHtml = p.contentHtml
          ..articleTitle = p.title
          ..webUrl = p.link
          ..wpId = p.id;
      } else if (_scrapedMap[p.id] == '') {
        // Post without a matching audio episode: keep it as text only.
        textOnly.add(
          Episode(
            id: 'wp-${p.id}',
            title: p.title,
            published: p.date,
            articleHtml: p.contentHtml,
            articleTitle: p.title,
            webUrl: p.link,
            wpId: p.id,
          ),
        );
      }
    }
    episodes = [...episodes.where((e) => e.hasAudio), ...textOnly];
    _sort();
  }

  /// Loads blog articles; after the first full load only changed posts.
  Future<void> _syncBlog() async {
    final started = DateTime.now().toUtc();
    final posts = await fetchWpPosts(
      client,
      categorySlug: 'blog',
      categoryFallback: wpBlogCategoryFallback,
      // Overlap a day so clock differences can't skip an edit.
      modifiedAfter: blog.isEmpty
          ? null
          : _blogSyncedAt?.subtract(const Duration(days: 1)),
      onPage: (page, total) =>
          _status(SyncStatus('syncBlog', {'page': page, 'total': total})),
    );
    final images = await fetchMediaUrls(
      client,
      posts.map((p) => p.featuredMedia),
    ).catchError((_) => <int, String>{});
    final byId = {for (final b in blog) b.id: b};
    for (final p in posts) {
      byId['blog-${p.id}'] = blogEntry(
        p,
        images[p.featuredMedia] ?? byId['blog-${p.id}']?.imageUrl ?? '',
      );
    }
    blog = byId.values.toList()
      ..sort((a, b) => b.published.compareTo(a.published));
    _blogSyncedAt = started;
    await _writeAtomic(
      _blogFile,
      jsonEncode({
        'syncedAt': _blogSyncedAt!.toIso8601String(),
        'posts': blog.map((e) => e.toJson()).toList(),
      }),
    );
    notifyListeners();
  }

  void _sort() => episodes.sort((a, b) => b.published.compareTo(a.published));

  void _status(SyncStatus s) {
    syncStatus = s;
    notifyListeners();
  }
}
