import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'library.dart';
import 'models.dart';

class _Cancelled implements Exception {}

/// Sequential download queue with resumable downloads (HTTP Range).
///
/// Acast stitches ads into the MP3 dynamically, so the file size may differ
/// between requests. The expected total size is stored next to the partial
/// file; if a resumed request reports a different total, the download starts
/// over to avoid a corrupted file.
class Downloader extends ChangeNotifier {
  Downloader(this.lib);
  final Library lib;

  final List<String> _queue = [];
  final Map<String, double> progress = {};
  final Map<String, String> errors = {};
  final Set<String> _cancel = {};
  String? current;
  bool _running = false;

  bool isQueued(Episode e) => _queue.contains(e.id) || current == e.id;
  int get pending => _queue.length + (current == null ? 0 : 1);

  void enqueue(Episode e) {
    if (!e.hasAudio || lib.isDownloaded(e) || isQueued(e)) return;
    errors.remove(e.id);
    _queue.add(e.id);
    progress[e.id] = progress[e.id] ?? 0;
    notifyListeners();
    _run();
  }

  void enqueueAll(Iterable<Episode> episodes) {
    for (final e in episodes) {
      enqueue(e);
    }
  }

  void cancel(Episode e) {
    _queue.remove(e.id);
    if (current == e.id) _cancel.add(e.id);
    progress.remove(e.id);
    notifyListeners();
  }

  void cancelAll() {
    for (final id in [..._queue]) {
      progress.remove(id);
    }
    _queue.clear();
    if (current != null) _cancel.add(current!);
    notifyListeners();
  }

  Future<void> _run() async {
    if (_running) return;
    _running = true;
    try {
      while (_queue.isNotEmpty) {
        final id = _queue.removeAt(0);
        final e = lib.byId(id);
        if (e == null) continue;
        current = id;
        notifyListeners();
        try {
          await _downloadWithRetry(e);
          progress.remove(id);
          lib.markDownloaded(e, true);
          unawaited(lib.ensureCover(e));
        } on _Cancelled {
          progress.remove(id);
        } catch (err) {
          errors[id] = '$err';
          progress.remove(id);
        } finally {
          _cancel.remove(id);
          current = null;
          notifyListeners();
        }
      }
    } finally {
      _running = false;
    }
  }

  Future<void> _downloadWithRetry(Episode e) async {
    Object? last;
    for (var attempt = 0; attempt < 6; attempt++) {
      try {
        await _download(e);
        return;
      } on _Cancelled {
        rethrow;
      } catch (err) {
        last = err;
        debugPrint('Download ${e.id} attempt ${attempt + 1} failed: $err');
        await Future<void>.delayed(Duration(seconds: 3 * (attempt + 1)));
        if (_cancel.contains(e.id)) throw _Cancelled();
      }
    }
    throw last!;
  }

  Future<void> _download(Episode e) async {
    final target = lib.audioFile(e);
    final part = File('${target.path}.part');
    final sizeFile = File('${target.path}.size');

    var offset = await part.exists() ? await part.length() : 0;
    final knownTotal = await sizeFile.exists()
        ? int.tryParse((await sizeFile.readAsString()).trim())
        : null;
    if (knownTotal == null) offset = 0;

    final req = http.Request('GET', Uri.parse(e.audioUrl))
      ..headers['User-Agent'] = 'BPlusOffline/1.0 (Podcast-App)';
    if (offset > 0) req.headers['Range'] = 'bytes=$offset-';

    final resp = await lib.client
        .send(req)
        .timeout(const Duration(seconds: 45));
    int total;
    var append = false;
    if (resp.statusCode == 206 && offset > 0) {
      final m = RegExp(r'/(\d+)$')
          .firstMatch(resp.headers['content-range'] ?? '');
      total = int.tryParse(m?.group(1) ?? '') ?? -1;
      if (total != knownTotal) {
        // Different file than before (ad stitching) -> start over.
        await resp.stream.drain<void>();
        await _reset(part, sizeFile);
        return _download(e);
      }
      append = true;
    } else if (resp.statusCode == 200) {
      offset = 0;
      total = resp.contentLength ?? -1;
    } else {
      await resp.stream.drain<void>();
      if (resp.statusCode == 416) await _reset(part, sizeFile);
      throw HttpException('HTTP ${resp.statusCode}');
    }
    await sizeFile.writeAsString('$total');

    final sink = part.openWrite(
      mode: append ? FileMode.append : FileMode.write,
    );
    var received = offset;
    var lastNotify = DateTime.now();
    try {
      await for (final chunk in resp.stream.timeout(
        const Duration(seconds: 60),
      )) {
        if (_cancel.contains(e.id)) throw _Cancelled();
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now();
        if (now.difference(lastNotify) > const Duration(milliseconds: 300)) {
          lastNotify = now;
          final t = total > 0 ? total : e.audioSize;
          progress[e.id] = t > 0 ? (received / t).clamp(0, 1) : 0;
          notifyListeners();
        }
      }
    } finally {
      await sink.flush();
      await sink.close();
    }
    if (total > 0 && received != total) {
      throw HttpException('Incomplete download ($received/$total bytes)');
    }
    await part.rename(target.path);
    if (await sizeFile.exists()) await sizeFile.delete();
  }

  Future<void> _reset(File part, File sizeFile) async {
    if (await part.exists()) await part.delete();
    if (await sizeFile.exists()) await sizeFile.delete();
  }
}

/// Thrown by [downloadResumable] when [isCancelled] returns true.
class DownloadCancelled implements Exception {}

/// Downloads a static file into [part], resuming an existing partial file via
/// HTTP Range. Retries network errors with backoff. Intended for large,
/// immutable files (e.g. speech models), not for ad-stitched podcast audio.
Future<void> downloadResumable(
  http.Client client,
  Uri uri,
  File part, {
  required bool Function() isCancelled,
  void Function(int received, int total)? onProgress,
  int retries = 8,
}) async {
  Object? last;
  for (var attempt = 0; attempt <= retries; attempt++) {
    if (isCancelled()) throw DownloadCancelled();
    try {
      var offset = await part.exists() ? await part.length() : 0;
      final req = http.Request('GET', uri)
        ..headers['User-Agent'] = 'BPlusOffline/1.0';
      if (offset > 0) req.headers['Range'] = 'bytes=$offset-';
      final resp = await client.send(req).timeout(const Duration(seconds: 45));
      int total;
      if (resp.statusCode == 206) {
        final m = RegExp(r'/(\d+)$')
            .firstMatch(resp.headers['content-range'] ?? '');
        total = int.tryParse(m?.group(1) ?? '') ?? -1;
      } else if (resp.statusCode == 200) {
        offset = 0;
        total = resp.contentLength ?? -1;
      } else if (resp.statusCode == 416) {
        await resp.stream.drain<void>();
        return; // already complete
      } else {
        await resp.stream.drain<void>();
        throw HttpException('HTTP ${resp.statusCode}');
      }
      final sink = part.openWrite(
        mode: offset > 0 ? FileMode.append : FileMode.write,
      );
      var received = offset;
      var lastNotify = DateTime.now();
      try {
        await for (final chunk in resp.stream.timeout(
          const Duration(seconds: 60),
        )) {
          if (isCancelled()) throw DownloadCancelled();
          sink.add(chunk);
          received += chunk.length;
          final now = DateTime.now();
          if (now.difference(lastNotify) > const Duration(milliseconds: 400)) {
            lastNotify = now;
            onProgress?.call(received, total);
          }
        }
      } finally {
        await sink.flush();
        await sink.close();
      }
      if (total > 0 && received < total) {
        throw HttpException('Incomplete ($received/$total)');
      }
      return;
    } on DownloadCancelled {
      rethrow;
    } catch (err) {
      last = err;
      await Future<void>.delayed(Duration(seconds: 3 * (attempt + 1)));
    }
  }
  throw last ?? Exception('Download failed');
}
