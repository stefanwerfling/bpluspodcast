import 'dart:convert';
import 'dart:io';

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

  Future<void> deleteCached(Episode e, String target) async {
    final f = lib.translationFile(e, target);
    if (await f.exists()) await f.delete();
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
      onProgress: onProgress,
    );

    final f = lib.translationFile(e, target);
    await f.writeAsString(
      jsonEncode(result.map((b) => b.toJson()).toList()),
      flush: true,
    );
    return result;
  }

  /// Translates Persian [blocks] with the configured engine, falling back to
  /// the on-device model when the online service is unreachable.
  Future<List<TextBlock>> translateBlocks(
    List<TextBlock> blocks,
    String target, {
    void Function(double)? onProgress,
  }) async {
    final useDevice =
        lib.translationEngine == 'device' && deviceTranslationSupported;
    try {
      return useDevice
          ? await _translateOnDevice(blocks, target, onProgress)
          : await _translateOnline(blocks, target, onProgress);
    } catch (err) {
      if (!useDevice && deviceTranslationSupported) {
        try {
          return await _translateOnDevice(blocks, target, onProgress);
        } catch (err2) {
          throw TranslationUnavailable(err2);
        }
      }
      throw TranslationUnavailable(err);
    }
  }

  Future<List<TextBlock>> _translateOnline(
    List<TextBlock> blocks,
    String target,
    void Function(double)? onProgress,
  ) async {
    // A few requests in parallel – one request per paragraph is slow otherwise.
    final out = List<TextBlock?>.filled(blocks.length, null);
    var next = 0;
    var done = 0;
    Future<void> worker() async {
      while (next < blocks.length) {
        final i = next++;
        out[i] = TextBlock(
          blocks[i].tag,
          await _onlineRequest(blocks[i].text, target),
        );
        onProgress?.call(++done / blocks.length);
      }
    }

    await Future.wait(List.generate(4, (_) => worker()));
    return out.cast<TextBlock>();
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

  Future<List<TextBlock>> _translateOnDevice(
    List<TextBlock> blocks,
    String target,
    void Function(double)? onProgress,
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
      final out = <TextBlock>[];
      for (var i = 0; i < blocks.length; i++) {
        out.add(
          TextBlock(
            blocks[i].tag,
            await translator.translateText(blocks[i].text),
          ),
        );
        onProgress?.call((i + 1) / blocks.length);
      }
      return out;
    } finally {
      await translator.close();
    }
  }
}
