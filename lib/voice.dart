import 'dart:async';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:battery_plus/battery_plus.dart';
import 'package:crypto/crypto.dart';
import 'package:ffi/ffi.dart';
import 'package:ffmpeg_kit_flutter_new_min/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:whisper_ggml/whisper_ggml.dart';

import 'downloads.dart';
import 'library.dart';
import 'models.dart';
import 'translator.dart';

/// A downloadable Persian speech-recognition model (ggml, for whisper.cpp).
class SpeechModel {
  const SpeechModel({
    required this.id,
    required this.labelKey,
    required this.url,
    required this.fileName,
    required this.size,
    required this.sha256,
  });
  final String id;
  final String labelKey;
  final String url;
  final String fileName;
  final int size;
  final String sha256;
}

/// Persian fine-tunes of Whisper large-v3-turbo (CC BY 4.0). URLs are pinned
/// to a revision so the checksum stays valid.
const speechModels = [
  SpeechModel(
    id: 'givia-v6',
    labelKey: 'modelBest',
    url:
        'https://huggingface.co/givia/whisper-large-v3-turbo-persian/resolve/'
        'e817c3218df7ef652590f3e53b9035ab8f2c5fb2/ggml-persian-v3-turbo.bin',
    fileName: 'ggml-persian-v3-turbo-v6.bin',
    size: 1624555275,
    sha256: 'bca7276dbf3be1a99dd4d40e4fa91b0d2de1ebca54abdb61084d103c19dd7c83',
  ),
  SpeechModel(
    id: 'q5',
    labelKey: 'modelSmall',
    url:
        'https://huggingface.co/pejmans21/whisper-large-v3-turbo-persian-ggml/'
        'resolve/28739ad1094c007d67fc7e2276b1e9b709d58e2d/'
        'ggml-large-v3-turbo-persian-q5_0.bin',
    fileName: 'ggml-large-v3-turbo-persian-q5_0.bin',
    size: 574041195,
    sha256: 'd832fe5cd81c756bc1962765cff4a33cacde00a7701809837875245870b6d5a8',
  ),
];

SpeechModel speechModelById(String id) => speechModels.firstWhere(
  (m) => m.id == id,
  orElse: () => speechModels.first,
);

/// Generating German audio needs the Android/iOS text-to-speech engine.
bool get voiceSupported => Platform.isAndroid || Platform.isIOS;

/// One paragraph of a transcript, with its position in the original audio
/// and (after translation) in the generated read-aloud audio.
class TranscriptParagraph {
  TranscriptParagraph(this.startMs, this.endMs, this.text, {this.voiceStartMs});
  final int startMs;
  final int endMs;
  final String text;
  int? voiceStartMs;

  Map<String, dynamic> toJson() => {
    's': startMs,
    'e': endMs,
    't': text,
    if (voiceStartMs != null) 'v': voiceStartMs,
  };
  factory TranscriptParagraph.fromJson(Map<String, dynamic> j) =>
      TranscriptParagraph(
        j['s'] as int,
        j['e'] as int,
        j['t'] as String,
        voiceStartMs: j['v'] as int?,
      );
}

/// Groups whisper segments into readable paragraphs: a paragraph ends at a
/// longer pause or, once it is long enough, at the end of a sentence.
List<TranscriptParagraph> segmentsToParagraphs(
  List<({int startMs, int endMs, String text})> segments,
) {
  final out = <TranscriptParagraph>[];
  var buf = StringBuffer();
  int? start;
  var end = 0;
  void flush() {
    final text = buf.toString().trim();
    if (text.isNotEmpty && start != null) {
      out.add(TranscriptParagraph(start!, end, text));
    }
    buf = StringBuffer();
    start = null;
  }

  for (var i = 0; i < segments.length; i++) {
    final s = segments[i];
    final text = s.text.trim();
    if (text.isEmpty || text.startsWith('[')) continue;
    start ??= s.startMs;
    end = s.endMs;
    if (buf.isNotEmpty) buf.write(' ');
    buf.write(text);
    final len = buf.length;
    final sentenceEnd = RegExp(r'[.!?؟…]$').hasMatch(text);
    final gap = i + 1 < segments.length ? segments[i + 1].startMs - s.endMs : 0;
    if (len >= 1200 || (len >= 450 && sentenceEnd) || gap > 2500) flush();
  }
  flush();
  return out;
}

/// Stage of a running German-version job.
enum VoiceStage { download, transcribe, translate, speak, encode }

class VoiceJob {
  VoiceJob(this.episodeId);
  final String episodeId;
  VoiceStage stage = VoiceStage.transcribe;
  double progress = 0;
  bool cancelled = false;
}

class _Cancelled implements Exception {}

/// Manages the speech model and turns an episode into a German transcript and
/// read-aloud audio: download -> transcribe (whisper.cpp, on device) ->
/// translate -> text-to-speech -> AAC file.
class VoiceService extends ChangeNotifier {
  VoiceService(this.lib, this.downloader, this.translator);
  final Library lib;
  final Downloader downloader;
  final ArticleTranslator translator;

  // ---------------------------------------------------------------- model --

  /// Download progress of the speech model (null = not downloading).
  double? modelProgress;
  String? modelDownloadingId;
  String? modelError;
  bool _modelCancel = false;
  bool verifying = false;

  File modelFile(SpeechModel m) => File('${lib.modelDir.path}/${m.fileName}');
  bool isModelReady(SpeechModel m) => modelFile(m).existsSync();
  SpeechModel get selectedModel => speechModelById(lib.speechModelId);

  /// Transcription is usable: enabled in settings and the model is present.
  bool get transcriptionReady =>
      lib.transcriptionEnabled && isModelReady(selectedModel);

  Future<void> downloadModel(SpeechModel m) async {
    debugPrint('Model download requested: ${m.id}');
    if (modelDownloadingId != null) return;
    modelDownloadingId = m.id;
    modelProgress = 0;
    modelError = null;
    _modelCancel = false;
    notifyListeners();
    final target = modelFile(m);
    final part = File('${target.path}.part');
    try {
      await downloadResumable(
        lib.client,
        Uri.parse(m.url),
        part,
        isCancelled: () => _modelCancel,
        onProgress: (received, total) {
          modelProgress = received / (total > 0 ? total : m.size);
          notifyListeners();
        },
      );
      if (await part.length() != m.size) {
        throw Exception('Unexpected size ${await part.length()}');
      }
      verifying = true;
      notifyListeners();
      // Top-level function + plain String: nothing of this async method's
      // state may be captured, or the isolate message is unsendable.
      final hash = await compute(_sha256File, part.path);
      if (hash != m.sha256) {
        await part.delete();
        throw Exception('Checksum mismatch');
      }
      await part.rename(target.path);
      lib.setSpeechModel(m.id);
    } on DownloadCancelled {
      // keep the partial file so the download can resume later
    } catch (e) {
      debugPrint('Model download failed: $e');
      modelError = '$e';
    } finally {
      verifying = false;
      modelDownloadingId = null;
      modelProgress = null;
      notifyListeners();
    }
  }

  void cancelModelDownload() => _modelCancel = true;

  Future<void> deleteModel(SpeechModel m) async {
    for (final f in [modelFile(m), File('${modelFile(m).path}.part')]) {
      if (await f.exists()) await f.delete();
    }
    if (lib.speechModelId == m.id) lib.setTranscriptionEnabled(false);
    notifyListeners();
  }

  /// Bytes of a partially downloaded model (to show "resume").
  int partialBytes(SpeechModel m) {
    final f = File('${modelFile(m).path}.part');
    return f.existsSync() ? f.lengthSync() : 0;
  }

  // ----------------------------------------------------------- transcripts --

  Future<List<TranscriptParagraph>?> transcript(Episode e, String lang) async {
    final f = lib.transcriptFile(e, lang);
    if (!await f.exists()) return null;
    try {
      return (jsonDecode(await f.readAsString()) as List)
          .map((p) => TranscriptParagraph.fromJson(p as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return null;
    }
  }

  bool hasTranscript(Episode e, String lang) =>
      lib.transcriptFile(e, lang).existsSync();
  bool hasVoice(Episode e, String lang) =>
      lib.voiceAudioFile(e, lang).existsSync();

  Future<void> _save(
    Episode e,
    String lang,
    List<TranscriptParagraph> p,
  ) async {
    final f = lib.transcriptFile(e, lang);
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(p.map((x) => x.toJson()).toList()));
    await tmp.rename(f.path);
  }

  /// Whether a transcription of [e] was started and can be resumed.
  bool hasPartialTranscript(Episode e) => _partialFile(e).existsSync();

  String _partsKey(Episode e) => '${e.baseId}_transcript';

  /// Deletes the translated transcript and its read-aloud audio, keeping the
  /// Persian transcript. With [clearCache] the paragraph cache goes too, so
  /// the next run translates everything from scratch.
  Future<void> deleteTranslation(
    Episode e,
    String target, {
    bool clearCache = true,
  }) async {
    for (final f in [
      lib.transcriptFile(e, target),
      lib.voiceAudioFile(e, target),
      if (clearCache) lib.translationPartsFile(_partsKey(e), target),
    ]) {
      if (await f.exists()) await f.delete();
    }
    lib.touch();
    notifyListeners();
  }

  /// Creates the read-aloud audio again from the stored translation.
  Future<void> recreateVoice(Episode e, String target) async {
    final f = lib.voiceAudioFile(e, target);
    if (await f.exists()) await f.delete();
    lib.touch();
    await enqueue(e, target);
  }

  /// Translates the transcript again (ignoring the cache) and re-creates
  /// the read-aloud audio.
  Future<void> retranslate(Episode e, String target) async {
    await deleteTranslation(e, target);
    await enqueue(e, target);
  }

  Future<void> deleteVoice(Episode e) async {
    for (final f in [
      lib.transcriptFile(e, 'fa'),
      _wavFile(e),
      _partialFile(e),
      for (final l in ['de', 'en']) ...[
        lib.transcriptFile(e, l),
        lib.voiceAudioFile(e, l),
        lib.translationPartsFile(_partsKey(e), l),
      ],
    ]) {
      if (await f.exists()) await f.delete();
    }
    lib.touch();
    notifyListeners();
  }

  /// A virtual episode that plays the generated audio in the normal player.
  Episode voiceEpisode(Episode e, String lang) => Episode(
    id: '${e.baseId}#$lang',
    title: e.title,
    subtitle: lang.toUpperCase(),
    published: e.published,
    imageUrl: e.imageUrl,
    audioUrl: lib.voiceAudioFile(e, lang).uri.toString(),
  );

  // ------------------------------------------------------------------ jobs --

  VoiceJob? job;
  String? jobError;
  String? jobErrorEpisode;

  /// Episodes waiting to be processed, in order: (baseId, target language).
  final List<({String id, String target})> queue = [];

  /// True while the queue waits for a charger ("only while charging").
  bool waitingForCharger = false;
  bool _ignoreChargerOnce = false;
  bool _pumping = false;
  StreamSubscription<BatteryState>? _batterySub;
  BatteryState _battery = BatteryState.unknown;

  File get _queueFile => File('${lib.root.path}/voice_queue.json');

  bool isRunning(Episode e) => job?.episodeId == e.baseId;

  /// 1-based queue position of [e] (0 = not queued).
  int queuePosition(Episode e) => queue.indexWhere((q) => q.id == e.baseId) + 1;

  bool get _charging =>
      _battery == BatteryState.charging || _battery == BatteryState.full;

  /// Restores the queue from disk and resumes processing.
  Future<void> init() async {
    await checkGpuCrash();
    try {
      if (await _queueFile.exists()) {
        for (final q in jsonDecode(await _queueFile.readAsString()) as List) {
          final m = q as Map<String, dynamic>;
          queue.add((id: m['id'] as String, target: m['target'] as String));
        }
      }
    } catch (_) {}
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        _battery = await Battery().batteryState;
        _batterySub = Battery().onBatteryStateChanged.listen((s) {
          _battery = s;
          if (waitingForCharger && _charging) _pump();
        });
      } catch (_) {}
    }
    if (queue.isNotEmpty) unawaited(_pump());
  }

  Future<void> _saveQueue() async {
    await _queueFile.writeAsString(
      jsonEncode([
        for (final q in queue) {'id': q.id, 'target': q.target},
      ]),
    );
  }

  /// Adds [e] to the processing queue (processing starts automatically).
  Future<void> enqueue(Episode e, String target) async {
    if (queue.any((q) => q.id == e.baseId)) return;
    queue.add((id: e.baseId, target: target));
    if (jobErrorEpisode == e.baseId) jobError = jobErrorEpisode = null;
    await _saveQueue();
    notifyListeners();
    unawaited(_pump());
  }

  Future<void> enqueueAll(Iterable<Episode> episodes, String target) async {
    for (final e in episodes) {
      if (!queue.any((q) => q.id == e.baseId) && !hasVoiceVersion(e, target)) {
        queue.add((id: e.baseId, target: target));
      }
    }
    await _saveQueue();
    notifyListeners();
    unawaited(_pump());
  }

  Future<void> dequeue(Episode e) => removeFromQueue(e.baseId);

  /// Removes the entry [id] from the queue (cancelling it if it runs).
  Future<void> removeFromQueue(String id) async {
    if (job?.episodeId == id) {
      job?.cancelled = true;
    } else {
      queue.removeWhere((q) => q.id == id);
      await _saveQueue();
    }
    notifyListeners();
    if (queue.isEmpty && job == null) await _stopForeground();
  }

  /// Moves a queue entry to [newIndex] (already adjusted for the removal,
  /// like [ReorderableListView.onReorderItem]). A running job keeps
  /// running; the order decides what comes next.
  Future<void> reorderQueue(int oldIndex, int newIndex) async {
    if (oldIndex < 0 || oldIndex >= queue.length) return;
    final item = queue.removeAt(oldIndex);
    queue.insert(newIndex.clamp(0, queue.length), item);
    await _saveQueue();
    notifyListeners();
  }

  /// Interrupts the running job but keeps it queued (at the end), so the
  /// next entry starts now. Finished steps and transcription chunks stay
  /// stored, so it later continues where it stopped.
  void postponeJob() {
    final j = job;
    if (j == null) return;
    _postponeId = j.episodeId;
    j.cancelled = true;
    notifyListeners();
  }

  String? _postponeId;

  Future<void> clearQueue() async {
    job?.cancelled = true;
    queue.removeWhere((q) => q.id != job?.episodeId);
    await _saveQueue();
    notifyListeners();
    if (job == null) await _stopForeground();
  }

  /// Re-checks the queue, e.g. after a settings change.
  void resume() => _pump();

  /// Starts the queue now even without a charger.
  void startNow() {
    _ignoreChargerOnce = true;
    _pump();
  }

  /// Whether everything for [target] already exists for [e].
  bool hasVoiceVersion(Episode e, String target) =>
      voiceSupported ? hasVoice(e, target) : hasTranscript(e, target);

  void cancelJob() {
    job?.cancelled = true;
    notifyListeners();
  }

  /// Processes queued episodes one after another.
  Future<void> _pump() async {
    if (_pumping) return;
    _pumping = true;
    try {
      while (queue.isNotEmpty) {
        // Episodes that are already transcribed only need translation and
        // speech synthesis: run them first, without waiting for a charger,
        // so they are not stuck behind an hour-long transcription.
        final light = queue.where((q) => _hasOriginal(q.id)).firstOrNull;
        if (light == null) {
          if (!transcriptionReady) break; // model missing or disabled
          final mustWait =
              lib.voiceOnlyCharging &&
              (Platform.isAndroid || Platform.isIOS) &&
              !_charging &&
              !_ignoreChargerOnce;
          if (mustWait) {
            waitingForCharger = true;
            notifyListeners();
            await _startForeground(null);
            _updateForegroundText(waitingText?.call() ?? '');
            break; // resumed by the battery listener or startNow()
          }
        }
        waitingForCharger = false;
        if (light != null && queue.first.id != light.id) {
          // Show what runs at the top of the queue.
          queue
            ..remove(light)
            ..insert(0, light);
          await _saveQueue();
        }
        final next = light ?? queue.first;
        final e = lib.byId(next.id);
        if (e != null) {
          await _run(e, next.target);
        }
        final idx = queue.indexWhere((q) => q.id == next.id);
        if (idx >= 0) {
          final entry = queue.removeAt(idx);
          if (_postponeId == next.id) queue.add(entry);
        }
        _postponeId = null;
        await _saveQueue();
        notifyListeners();
      }
      if (queue.isEmpty) {
        _ignoreChargerOnce = false;
        waitingForCharger = false;
        await _stopForeground();
      }
    } finally {
      _pumping = false;
      notifyListeners();
    }
  }

  bool _hasOriginal(String id) =>
      File('${lib.transcriptDir.path}/${id}_fa.json').existsSync();

  /// Starts (or queues) the German version of [e].
  Future<void> createVoiceVersion(Episode e, String target) =>
      enqueue(e, target);

  /// Runs every missing step for [e] towards a German (or [target]) version.
  /// Results of finished steps are stored, so an interrupted job resumes.
  Future<void> _run(Episode e, String target) async {
    final j = job = VoiceJob(e.baseId);
    jobError = null;
    jobErrorEpisode = null;
    notifyListeners();
    await _startForeground(e);
    try {
      var fa = await transcript(e, 'fa');
      if (fa == null) {
        if (!lib.isDownloaded(e)) {
          _stage(j, VoiceStage.download);
          await _waitForDownload(e, j);
        }
        _stage(j, VoiceStage.transcribe);
        fa = await _transcribe(e, j);
        await _save(e, 'fa', fa);
        lib.touch();
      }
      _check(j);

      var tr = await transcript(e, target);
      if (tr == null) {
        _stage(j, VoiceStage.translate);
        final blocks = await translator.translateBlocks(
          [for (final p in fa) TextBlock('p', p.text)],
          target,
          cacheKey: _partsKey(e),
          onProgress: (p) => _progress(j, p),
        );
        tr = [
          for (var i = 0; i < fa.length; i++)
            TranscriptParagraph(fa[i].startMs, fa[i].endMs, blocks[i].text),
        ];
        await _save(e, target, tr);
        lib.touch();
      }
      _check(j);

      if (voiceSupported && !hasVoice(e, target)) {
        _stage(j, VoiceStage.speak);
        await _synthesize(e, target, tr, j);
        await _save(e, target, tr); // with voice offsets
        lib.touch();
      }
    } on _Cancelled {
      // stopped by the user; finished steps stay stored
    } catch (err) {
      debugPrint('Voice job failed: $err');
      jobError = '$err';
      jobErrorEpisode = e.baseId;
    } finally {
      job = null;
      notifyListeners();
    }
  }

  void _stage(VoiceJob j, VoiceStage s) {
    j.stage = s;
    j.progress = 0;
    notifyListeners();
    _updateForeground(j);
  }

  DateTime _lastNotify = DateTime.fromMillisecondsSinceEpoch(0);
  void _progress(VoiceJob j, double p) {
    j.progress = p.clamp(0, 1);
    final now = DateTime.now();
    if (now.difference(_lastNotify) > const Duration(milliseconds: 500)) {
      _lastNotify = now;
      notifyListeners();
      _updateForeground(j);
    }
  }

  void _check(VoiceJob j) {
    if (j.cancelled) throw _Cancelled();
  }

  Future<void> _waitForDownload(Episode e, VoiceJob j) async {
    downloader.enqueue(e);
    final done = Completer<void>();
    void listener() {
      if (lib.isDownloaded(e)) {
        if (!done.isCompleted) done.complete();
      } else if (j.cancelled) {
        if (!done.isCompleted) done.completeError(_Cancelled());
      } else if (downloader.errors.containsKey(e.id)) {
        if (!done.isCompleted) {
          done.completeError(Exception(downloader.errors[e.id]));
        }
      } else {
        _progress(j, downloader.progress[e.id] ?? 0);
      }
    }

    downloader.addListener(listener);
    lib.addListener(listener);
    addListener(listener);
    listener();
    try {
      await done.future;
    } finally {
      downloader.removeListener(listener);
      lib.removeListener(listener);
      removeListener(listener);
    }
  }

  /// Length of one transcription chunk. After each chunk the result is
  /// stored, so an interrupted job (app killed, phone restarted, cancelled)
  /// resumes where it stopped and loses at most one chunk. A running chunk
  /// cannot be interrupted, so cancelling or postponing also waits for it:
  /// on a phone CPU 3 minutes of audio take a few minutes (more when the
  /// phone throttles), 10 minutes could take over an hour.
  static const chunkMs = 3 * 60 * 1000;

  File _wavFile(Episode e) => File('${lib.transcriptDir.path}/${e.baseId}.wav');
  File _partialFile(Episode e) =>
      File('${lib.transcriptDir.path}/${e.baseId}_fa.partial.json');

  Future<List<TranscriptParagraph>> _transcribe(Episode e, VoiceJob j) async {
    final model = selectedModel;
    if (!isModelReady(model)) throw Exception('Speech model missing');
    // Big cores only: phones have 2-4 efficiency cores (S23: 3 of 8), and
    // ggml's threads all wait for the slowest one.
    final cpus = Platform.numberOfProcessors;
    final threads = Platform.isAndroid
        ? (cpus >= 8 ? 5 : math.max(2, cpus - 2))
        : math.max(2, math.min(6, cpus - 2));
    final gpu = gpuSupported && lib.useGpu;
    await _configureNative(gpu);

    // 16 kHz mono WAV, converted once and kept until the transcript is done.
    final wav = _wavFile(e);
    var info = await readWavInfo(wav);
    if (info == null) {
      // ffmpeg picks the output format from the extension: keep ".wav".
      final tmp = File('${lib.transcriptDir.path}/${e.baseId}.tmp.wav');
      if (await tmp.exists()) await tmp.delete();
      final out = await WhisperAudioConvert(
        audioInput: lib.audioFile(e),
        audioOutput: tmp,
      ).convert();
      if (out == null) throw Exception('Audio conversion failed');
      await tmp.rename(wav.path);
      info = await readWavInfo(wav);
      if (info == null) throw Exception('Unexpected WAV format');
    }
    final totalMs = info.durationMs;

    // Resume state: segments of all finished chunks + where to continue.
    final partial = _partialFile(e);
    final segments = <({int startMs, int endMs, String text})>[];
    var doneMs = 0;
    if (await partial.exists()) {
      try {
        final m = jsonDecode(await partial.readAsString()) as Map;
        doneMs = m['doneMs'] as int;
        for (final s in m['segments'] as List) {
          final x = s as Map;
          segments.add((
            startMs: x['s'] as int,
            endMs: x['e'] as int,
            text: x['t'] as String,
          ));
        }
        debugPrint('whisper resuming at ${doneMs ~/ 1000}s');
      } catch (_) {
        doneMs = 0;
        segments.clear();
      }
    }

    // Marker: if the native GPU path crashes the process, the next start
    // falls back to the CPU instead of crashing in the queue again.
    final marker = File('${lib.root.path}/gpu_attempt');
    final chunkWav = File('${lib.transcriptDir.path}/${e.baseId}.chunk.wav');
    final sw = Stopwatch()..start();
    const whisper = Whisper(model: WhisperModel.large);
    try {
      while (doneMs < totalMs - 1000) {
        _check(j);
        final startMs = doneMs;
        final endMs = math.min(startMs + chunkMs, totalMs);
        await writeWavSlice(wav, info, startMs, endMs, chunkWav);
        if (gpu) await marker.writeAsString('${DateTime.now()}');
        var lastPct = -1;
        final res = await whisper.transcribe(
          transcribeRequest: TranscribeRequest(
            audio: chunkWav.path,
            language: 'fa',
            threads: threads,
            // Timestamp mode: the model card reports far fewer
            // hallucinations on silence and proper sentence segments.
            isNoTimestamps: false,
            keepModelLoaded: true,
          ),
          modelPath: modelFile(model).path,
          onProgress: (pct) {
            if (pct != lastPct) {
              lastPct = pct;
              debugPrint(
                'whisper ${gpu ? 'GPU' : 'CPU'} chunk ${startMs ~/ 60000}min '
                '$pct% after ${sw.elapsed}',
              );
            }
            _progress(j, (startMs + (endMs - startMs) * pct / 100) / totalMs);
          },
        );
        if (await marker.exists()) await marker.delete();

        final chunk = [
          for (final s in res.segments ?? const <WhisperTranscribeSegment>[])
            (
              startMs: startMs + s.fromTs.inMilliseconds,
              endMs: startMs + s.toTs.inMilliseconds,
              text: s.text,
            ),
        ];
        var next = endMs;
        if (endMs < totalMs && chunk.length > 1) {
          // The last segment may be cut off at the chunk end: drop it and
          // start the next chunk exactly there, so no word is lost.
          final cut = chunk.removeLast();
          if (cut.startMs > startMs + 60 * 1000) next = cut.startMs;
        }
        segments.addAll(chunk);
        doneMs = next;
        await partial.writeAsString(
          jsonEncode({
            'doneMs': doneMs,
            'segments': [
              for (final s in segments)
                {'s': s.startMs, 'e': s.endMs, 't': s.text},
            ],
          }),
          flush: true,
        );
        _progress(j, doneMs / totalMs);
        debugPrint(
          'whisper ${gpu ? 'GPU' : 'CPU'} saved ${doneMs ~/ 1000}s of '
          '${totalMs ~/ 1000}s after ${sw.elapsed} ($threads threads)',
        );
      }
    } finally {
      if (await chunkWav.exists()) await chunkWav.delete();
      await whisper.releaseModel();
    }

    debugPrint('whisper ${gpu ? 'GPU' : 'CPU'} done in ${sw.elapsed}');
    final paragraphs = segmentsToParagraphs(segments);
    // The final transcript is saved by the caller; clean up resume state.
    if (await partial.exists()) await partial.delete();
    if (await wav.exists()) await wav.delete();
    return paragraphs;
  }

  /// Passes backend settings to the native whisper library (environment
  /// variables are process-wide, so they also reach its isolate).
  Future<void> _configureNative(bool gpu) async {
    if (!Platform.isAndroid) return;
    final cache = Directory(
      '${(await getApplicationCacheDirectory()).path}/opencl',
    );
    await cache.create(recursive: true);
    _setEnv('WHISPER_GGML_USE_GPU', gpu ? '1' : '0');
    _setEnv('GGML_OPENCL_KERNEL_CACHE_DIR', cache.path);
  }

  /// Called once at startup: disables the GPU after a native crash.
  Future<bool> checkGpuCrash() async {
    final marker = File('${lib.root.path}/gpu_attempt');
    if (!await marker.exists()) return false;
    await marker.delete();
    lib.setUseGpu(false);
    gpuCrashed = true;
    return true;
  }

  bool gpuCrashed = false;

  /// Sample rate of the generated read-aloud audio.
  static const _voiceRate = 24000;

  Future<void> _synthesize(
    Episode e,
    String target,
    List<TranscriptParagraph> paragraphs,
    VoiceJob j,
  ) async {
    final tts = FlutterTts();
    await tts.awaitSynthCompletion(true);
    final locale = target == 'de' ? 'de-DE' : 'en-US';
    await tts.setLanguage(locale);
    if (lib.ttsVoice.isNotEmpty) {
      await tts.setVoice({'name': lib.ttsVoice, 'locale': locale});
    }
    await tts.setSpeechRate(lib.ttsRate);
    final maxLen = math.min(
      3500,
      (Platform.isAndroid ? await tts.getMaxSpeechInputLength : null) ?? 3500,
    );

    final work = await (await getTemporaryDirectory()).createTemp('voice_');
    try {
      final parts = <String>[];
      var offsetMs = 0;
      for (var i = 0; i < paragraphs.length; i++) {
        _check(j);
        paragraphs[i].voiceStartMs = offsetMs;
        var k = 0;
        for (final chunk in _splitForTts(paragraphs[i].text, maxLen)) {
          final path = '${work.path}/p${i.toString().padLeft(5, '0')}_$k.wav';
          k++;
          final raw = '$path.raw.wav';
          final ok = await tts.synthesizeToFile(chunk, raw, true);
          if (ok != 1 || !File(raw).existsSync()) {
            throw Exception('Text-to-speech failed (paragraph $i)');
          }
          // The engine may switch between its network and local variant
          // (48 vs 22 kHz). ffmpeg's concat demuxer reads every part with
          // the first part's sample rate, so mixed parts would play at the
          // wrong speed and pitch: bring every part to one format first.
          final conv = await FFmpegKit.executeWithArguments([
            '-y', '-i', raw, '-ar', '$_voiceRate', '-ac', '1', //
            '-c:a', 'pcm_s16le', path,
          ]);
          if (!ReturnCode.isSuccess(await conv.getReturnCode())) {
            throw Exception('Resampling failed (paragraph $i)');
          }
          await File(raw).delete();
          parts.add(path);
          offsetMs += _wavDurationMs(File(path));
        }
        _progress(j, (i + 1) / paragraphs.length);
      }

      _stage(j, VoiceStage.encode);
      final list = File('${work.path}/list.txt');
      await list.writeAsString(
        parts.map((p) => "file '${p.replaceAll("'", r"'\''")}'").join('\n'),
      );
      final out = lib.voiceAudioFile(e, target);
      final tmpOut = '${out.path}.tmp.m4a';
      final session = await FFmpegKit.executeWithArguments([
        '-y', '-f', 'concat', '-safe', '0', '-i', list.path, //
        '-c:a', 'aac', '-b:a', '64k', '-ac', '1', tmpOut,
      ]);
      if (!ReturnCode.isSuccess(await session.getReturnCode())) {
        throw Exception('Encoding failed: ${await session.getOutput()}');
      }
      await File(tmpOut).rename(out.path);
    } finally {
      await tts.stop();
      try {
        await work.delete(recursive: true);
      } catch (_) {}
    }
  }

  // --------------------------------------------- Android foreground service --

  static void initForegroundTask() {
    if (!Platform.isAndroid) return;
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'com.bpluspodcast.bpluspodcast.voice',
        channelName: 'Transcription',
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
  }

  /// Localized notification text for a job; set by the UI.
  String Function(VoiceJob j)? notificationText;

  /// Localized "waiting for charger" notification text; set by the UI.
  String Function()? waitingText;

  /// Keeps the process alive (and the CPU awake) while long jobs run in the
  /// background; Android would otherwise kill it.
  Future<void> _startForeground(Episode? e) async {
    if (!Platform.isAndroid) return;
    try {
      if (await FlutterForegroundTask.isRunningService) {
        if (e != null) {
          await FlutterForegroundTask.updateService(notificationTitle: e.title);
        }
        return;
      }
      await FlutterForegroundTask.requestNotificationPermission();
      await FlutterForegroundTask.startService(
        serviceId: 4711,
        serviceTypes: [ForegroundServiceTypes.dataSync],
        notificationTitle: e?.title ?? 'BPlus',
        notificationText: job != null
            ? (notificationText?.call(job!) ?? '')
            : (waitingText?.call() ?? ''),
      );
    } catch (err) {
      debugPrint('Foreground service not started: $err');
    }
  }

  void _updateForegroundText(String text) {
    if (!Platform.isAndroid) return;
    FlutterForegroundTask.updateService(notificationText: text);
  }

  void _updateForeground(VoiceJob j) {
    if (!Platform.isAndroid || notificationText == null) return;
    FlutterForegroundTask.updateService(notificationText: notificationText!(j));
  }

  Future<void> _stopForeground() async {
    if (!Platform.isAndroid) return;
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.stopService();
    }
  }

  @override
  void dispose() {
    _batterySub?.cancel();
    super.dispose();
  }
}

Future<String> _sha256File(String path) async {
  final digest = await sha256.bind(File(path).openRead()).first;
  return digest.toString();
}

/// Splits text into chunks below [maxLen], preferring sentence boundaries.
List<String> _splitForTts(String text, int maxLen) {
  if (text.length <= maxLen) return [text];
  final sentences = text.split(RegExp(r'(?<=[.!?…])\s+'));
  final out = <String>[];
  var buf = StringBuffer();
  for (final s in sentences) {
    if (buf.length + s.length + 1 > maxLen && buf.isNotEmpty) {
      out.add(buf.toString());
      buf = StringBuffer();
    }
    if (s.length > maxLen) {
      for (var i = 0; i < s.length; i += maxLen) {
        out.add(s.substring(i, math.min(s.length, i + maxLen)));
      }
    } else {
      if (buf.isNotEmpty) buf.write(' ');
      buf.write(s);
    }
  }
  if (buf.isNotEmpty) out.add(buf.toString());
  return out;
}

/// Duration of a PCM WAV file, read from its header.
int _wavDurationMs(File f) {
  final bytes = f.readAsBytesSync();
  if (bytes.length < 44) return 0;
  final data = ByteData.sublistView(bytes);
  var byteRate = 0;
  var dataSize = 0;
  var pos = 12;
  while (pos + 8 <= bytes.length) {
    final id = String.fromCharCodes(bytes.sublist(pos, pos + 4));
    final size = data.getUint32(pos + 4, Endian.little);
    if (id == 'fmt ') byteRate = data.getUint32(pos + 16, Endian.little);
    if (id == 'data') {
      dataSize = math.min(size, bytes.length - pos - 8);
      if (dataSize <= 0) dataSize = bytes.length - pos - 8;
      break;
    }
    pos += 8 + size + (size.isOdd ? 1 : 0);
  }
  if (byteRate <= 0) return 0;
  return (dataSize * 1000 / byteRate).round();
}

/// GPU offload is built for Android arm64 (OpenCL, e.g. Qualcomm Adreno).
bool get gpuSupported => Platform.isAndroid;

typedef _SetEnvC = ffi.Int32 Function(
  ffi.Pointer<Utf8>,
  ffi.Pointer<Utf8>,
  ffi.Int32,
);
typedef _SetEnvDart = int Function(ffi.Pointer<Utf8>, ffi.Pointer<Utf8>, int);

void _setEnv(String key, String value) {
  final setenv = ffi.DynamicLibrary.process()
      .lookupFunction<_SetEnvC, _SetEnvDart>('setenv');
  final k = key.toNativeUtf8();
  final v = value.toNativeUtf8();
  try {
    setenv(k, v, 1);
  } finally {
    malloc.free(k);
    malloc.free(v);
  }
}

/// Layout of a PCM WAV file (only what slicing needs).
class WavInfo {
  WavInfo(
    this.dataOffset,
    this.dataLength,
    this.sampleRate,
    this.blockAlign,
    this.fmt,
  );
  final int dataOffset;
  final int dataLength;
  final int sampleRate;
  final int blockAlign;

  /// Raw "fmt " chunk body, copied into slices unchanged.
  final Uint8List fmt;

  int get durationMs => dataLength * 1000 ~/ (sampleRate * blockAlign);
}

/// Reads the fmt/data layout of a 16 kHz PCM WAV; null if it is not one.
Future<WavInfo?> readWavInfo(File f) async {
  if (!await f.exists()) return null;
  final raf = await f.open();
  try {
    final len = await raf.length();
    final riff = await raf.read(12);
    if (riff.length < 12 ||
        String.fromCharCodes(riff.sublist(0, 4)) != 'RIFF' ||
        String.fromCharCodes(riff.sublist(8, 12)) != 'WAVE') {
      return null;
    }
    Uint8List? fmt;
    var pos = 12;
    while (pos + 8 <= len) {
      await raf.setPosition(pos);
      final h = await raf.read(8);
      final id = String.fromCharCodes(h.sublist(0, 4));
      final size = ByteData.sublistView(h).getUint32(4, Endian.little);
      if (id == 'fmt ') {
        fmt = await raf.read(size);
      } else if (id == 'data' && fmt != null) {
        final b = ByteData.sublistView(fmt);
        final rate = b.getUint32(4, Endian.little);
        final align = b.getUint16(12, Endian.little);
        if (rate != 16000 || align == 0) return null;
        // ffmpeg may write a placeholder size when streaming; trust the file.
        final dataLen = math.min(size, len - pos - 8);
        return WavInfo(pos + 8, dataLen - dataLen % align, rate, align, fmt);
      }
      pos += 8 + size + (size & 1);
    }
    return null;
  } finally {
    await raf.close();
  }
}

/// Writes [startMs, endMs) of [src] as a standalone WAV file to [out].
Future<void> writeWavSlice(
  File src,
  WavInfo info,
  int startMs,
  int endMs,
  File out,
) async {
  int byteAt(int ms) {
    final b = ms * info.sampleRate ~/ 1000 * info.blockAlign;
    return b.clamp(0, info.dataLength);
  }

  final from = byteAt(startMs);
  final to = byteAt(endMs);
  final dataLen = to - from;
  final header = BytesBuilder()
    ..add('RIFF'.codeUnits)
    ..add(_u32(4 + 8 + info.fmt.length + 8 + dataLen))
    ..add('WAVE'.codeUnits)
    ..add('fmt '.codeUnits)
    ..add(_u32(info.fmt.length))
    ..add(info.fmt)
    ..add('data'.codeUnits)
    ..add(_u32(dataLen));
  final raf = await src.open();
  final sink = out.openWrite();
  try {
    sink.add(header.takeBytes());
    await raf.setPosition(info.dataOffset + from);
    var left = dataLen;
    while (left > 0) {
      final chunk = await raf.read(math.min(left, 1 << 20));
      if (chunk.isEmpty) break;
      sink.add(chunk);
      left -= chunk.length;
    }
  } finally {
    await sink.close();
    await raf.close();
  }
}

Uint8List _u32(int v) =>
    (ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List();
