import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'package:google_mlkit_translation/google_mlkit_translation.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;

import 'library.dart';
import 'models.dart';

/// A structural block of an article (heading, paragraph, list item).
class TextBlock {
  TextBlock(this.tag, this.text);
  final String tag;
  final String text;

  bool get isHeading => tag.length == 2 && tag[0] == 'h';

  Map<String, String> toJson() => {'tag': tag, 'text': text};
  factory TextBlock.fromJson(Map<String, dynamic> j) =>
      TextBlock(j['tag'] as String, j['text'] as String);
}

const _blockTags = {
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'p',
  'li',
  'blockquote',
};

/// Splits article HTML into translatable text blocks, keeping the structure.
List<TextBlock> htmlToBlocks(String html) {
  final out = <TextBlock>[];
  void walk(dom.Node node) {
    for (final child in node.nodes) {
      if (child is dom.Element) {
        final tag = child.localName ?? '';
        if (_blockTags.contains(tag)) {
          final text = child.text.replaceAll(RegExp(r'[ \t ]+'), ' ').trim();
          if (text.isNotEmpty) out.add(TextBlock(tag, text));
        } else {
          walk(child);
        }
      } else if (child is dom.Text) {
        final text = child.text.trim();
        if (text.isNotEmpty) out.add(TextBlock('p', text));
      }
    }
  }

  walk(html_parser.parseFragment(html));
  return out;
}

/// Thrown when no translation engine is usable (e.g. offline on desktop).
class TranslationUnavailable implements Exception {
  TranslationUnavailable(this.cause);
  final Object cause;
  @override
  String toString() => 'TranslationUnavailable: $cause';
}

bool get deviceTranslationSupported => Platform.isAndroid || Platform.isIOS;

/// Translates article text from Persian and caches the result on disk so it
/// stays readable offline.
class ArticleTranslator {
  ArticleTranslator(this.lib);
  final Library lib;

  static const sourceLang = 'fa';

  Future<List<TextBlock>?> cached(Episode e, String target) async {
    final f = lib.translationFile(e, target);
    if (!await f.exists()) return null;
    try {
      return (jsonDecode(await f.readAsString()) as List)
          .map((b) => TextBlock.fromJson(b as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return null;
    }
  }

  /// Deletes the finished translation and its per-paragraph cache.
  Future<void> deleteCached(Episode e, String target) async {
    for (final f in [
      lib.translationFile(e, target),
      lib.translationPartsFile(e.id, target),
    ]) {
      if (await f.exists()) await f.delete();
    }
  }

  /// Deletes every cached translation (articles and transcripts).
  Future<void> clearAll() async {
    if (!await lib.translationDir.exists()) return;
    await for (final f in lib.translationDir.list()) {
      if (f is File) await f.delete();
    }
  }

  /// Bytes used by cached translations.
  Future<int> cacheSize() async {
    var total = 0;
    if (!await lib.translationDir.exists()) return 0;
    await for (final f in lib.translationDir.list()) {
      if (f is File) total += await f.length();
    }
    return total;
  }

  /// Translates the episode's article (or show notes if there is no article).
  /// [onProgress] receives values from 0 to 1.
  Future<List<TextBlock>> translate(
    Episode e,
    String target, {
    void Function(double)? onProgress,
  }) async {
    final cachedBlocks = await cached(e, target);
    if (cachedBlocks != null) return cachedBlocks;

    final source = htmlToBlocks(e.hasArticle ? e.articleHtml! : e.notesHtml);
    final title = TextBlock('h1', e.articleTitle ?? e.title);
    final result = await translateBlocks(
      [title, ...source],
      target,
      cacheKey: e.id,
      onProgress: onProgress,
    );

    final f = lib.translationFile(e, target);
    await f.writeAsString(
      jsonEncode(result.map((b) => b.toJson()).toList()),
      flush: true,
    );
    final parts = lib.translationPartsFile(e.id, target);
    if (await parts.exists()) await parts.delete();
    return result;
  }

  /// Translates Persian [blocks] with the configured engine, falling back to
  /// the on-device model when the online service is unreachable.
  ///
  /// With a [cacheKey], every translated paragraph is stored right away, so
  /// a failed or interrupted run continues with the missing paragraphs only.
  Future<List<TextBlock>> translateBlocks(
    List<TextBlock> blocks,
    String target, {
    String? cacheKey,
    void Function(double)? onProgress,
  }) async {
    final cache = _PartsCache(
      cacheKey == null ? null : lib.translationPartsFile(cacheKey, target),
    );
    await cache.load();
    final out = List<String?>.generate(
      blocks.length,
      (i) => cache[blocks[i].text],
    );
    void progress() =>
        onProgress?.call(out.where((t) => t != null).length / blocks.length);
    progress();

    void store(int i, String text) {
      out[i] = text;
      cache[blocks[i].text] = text;
      progress();
    }

    final useDevice =
        lib.translationEngine == 'device' && deviceTranslationSupported;
    try {
      if (useDevice) {
        await _translateOnDevice(blocks, target, out, store);
      } else {
        try {
          await _translateOnline(blocks, target, out, store);
        } catch (err) {
          if (!deviceTranslationSupported) rethrow;
          debugPrint('Online translation failed, using the device: $err');
          await _translateOnDevice(blocks, target, out, store);
        }
      }
    } catch (err) {
      throw TranslationUnavailable(err);
    } finally {
      await cache.flush();
    }
    return [
      for (var i = 0; i < blocks.length; i++) TextBlock(blocks[i].tag, out[i]!),
    ];
  }

  Future<void> _translateOnline(
    List<TextBlock> blocks,
    String target,
    List<String?> out,
    void Function(int, String) store,
  ) async {
    // A few requests in parallel – one request per paragraph is slow otherwise.
    final todo = [
      for (var i = 0; i < blocks.length; i++)
        if (out[i] == null) i,
    ];
    var next = 0;
    Object? failure;
    Future<void> worker() async {
      while (next < todo.length && failure == null) {
        final i = todo[next++];
        try {
          store(i, await _onlineWithRetry(blocks[i].text, target));
        } catch (err) {
          failure ??= err;
        }
      }
    }

    await Future.wait(List.generate(3, (_) => worker()));
    if (failure != null) throw failure!;
  }

  /// The free endpoint rate-limits long texts (HTTP 429) and drops requests
  /// on flaky mobile connections: retry with growing pauses.
  Future<String> _onlineWithRetry(String text, String target) async {
    const attempts = 5;
    for (var a = 1; ; a++) {
      try {
        return await _onlineRequest(text, target);
      } catch (err) {
        if (a >= attempts) rethrow;
        debugPrint('Translation request failed ($a/$attempts): $err');
        await Future<void>.delayed(Duration(seconds: 2 * a * a));
      }
    }
  }

  Future<String> _onlineRequest(String text, String target) async {
    final uri = Uri.https('translate.googleapis.com', '/translate_a/single', {
      'client': 'gtx',
      'sl': sourceLang,
      'tl': target,
      'dt': 't',
    });
    final r = await lib.client
        .post(
          uri,
          body: {'q': text},
          headers: {'User-Agent': 'BPlusOffline/1.0'},
        )
        .timeout(const Duration(seconds: 30));
    if (r.statusCode != 200) {
      throw http.ClientException('HTTP ${r.statusCode}', uri);
    }
    final data = jsonDecode(utf8.decode(r.bodyBytes)) as List;
    final segments = data.first as List;
    return segments.map((s) => (s as List).first as String? ?? '').join();
  }

  static TranslateLanguage _mlLang(String code) => switch (code) {
    'de' => TranslateLanguage.german,
    'fa' => TranslateLanguage.persian,
    _ => TranslateLanguage.english,
  };

  /// Whether the on-device models for fa -> [target] are already present.
  Future<bool> deviceModelsReady(String target) async {
    if (!deviceTranslationSupported) return false;
    final mm = OnDeviceTranslatorModelManager();
    for (final code in {sourceLang, target}) {
      if (!await mm.isModelDownloaded(_mlLang(code).bcpCode)) return false;
    }
    return true;
  }

  Future<void> _translateOnDevice(
    List<TextBlock> blocks,
    String target,
    List<String?> out,
    void Function(int, String) store,
  ) async {
    final mm = OnDeviceTranslatorModelManager();
    for (final code in {sourceLang, target}) {
      final bcp = _mlLang(code).bcpCode;
      if (!await mm.isModelDownloaded(bcp)) {
        // One-time model download (~30 MB per language), then fully offline.
        final ok = await mm.downloadModel(bcp, isWifiRequired: false);
        if (!ok) throw Exception('Model download failed: $bcp');
      }
    }
    final translator = OnDeviceTranslator(
      sourceLanguage: _mlLang(sourceLang),
      targetLanguage: _mlLang(target),
    );
    try {
      for (var i = 0; i < blocks.length; i++) {
        if (out[i] != null) continue;
        store(i, await translator.translateText(blocks[i].text));
      }
    } finally {
      await translator.close();
    }
  }
}

/// Source paragraph -> translation, written to disk every few entries.
class _PartsCache {
  _PartsCache(this.file);
  final File? file;
  final Map<String, String> _map = {};
  var _dirty = 0;
  Future<void>? _writing;

  static String _key(String text) => sha1.convert(utf8.encode(text)).toString();

  Future<void> load() async {
    final f = file;
    if (f == null || !await f.exists()) return;
    try {
      (jsonDecode(await f.readAsString()) as Map).forEach(
        (k, v) => _map[k as String] = v as String,
      );
    } catch (_) {
      // broken cache: start over
    }
  }

  String? operator [](String text) => _map[_key(text)];

  void operator []=(String text, String translation) {
    if (translation.trim().isEmpty && text.trim().isNotEmpty) return;
    _map[_key(text)] = translation;
    if (++_dirty >= 10) unawaited(flush());
  }

  Future<void> flush() async {
    final f = file;
    if (f == null) return;
    while (_writing != null) {
      final w = _writing;
      await w;
      if (identical(w, _writing)) _writing = null;
    }
    if (_dirty == 0) return;
    _dirty = 0;
    final tmp = File('${f.path}.tmp');
    _writing = tmp
        .writeAsString(jsonEncode(_map), flush: true)
        .then((_) => tmp.rename(f.path))
        .then((_) {});
    await _writing;
    _writing = null;
  }
}
