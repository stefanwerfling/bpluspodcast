import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'library.dart';
import 'models.dart';

/// Wraps a single [AudioPlayer]; remembers the position per episode and
/// prefers the downloaded file over streaming.
class PlayerController extends ChangeNotifier {
  PlayerController(this.lib) {
    _subs.add(player.positionStream.listen(_onPosition));
    _subs.add(player.playerStateStream.listen(_onState));
  }

  final Library lib;
  final AudioPlayer player = AudioPlayer();
  final List<StreamSubscription<Object?>> _subs = [];
  Episode? current;
  String? error;
  DateTime _lastSave = DateTime.fromMillisecondsSinceEpoch(0);

  bool get playing => player.playing;

  Future<void> play(Episode e) async {
    error = null;
    if (current?.id == e.id && player.audioSource != null) {
      if (player.processingState == ProcessingState.completed) {
        await player.seek(Duration.zero);
      }
      unawaited(player.play());
      notifyListeners();
      return;
    }
    _savePosition();
    current = e;
    notifyListeners();

    final cover = lib.coverFile(e);
    final tag = MediaItem(
      id: e.id,
      title: e.title,
      album: 'BPlus',
      artist: 'BPlus Podcast',
      duration: e.durationSec > 0 ? Duration(seconds: e.durationSec) : null,
      artUri: cover.existsSync()
          ? Uri.file(cover.path)
          : (e.thumbUrl.isNotEmpty ? Uri.parse(e.thumbUrl) : null),
    );
    final source = lib.isDownloaded(e)
        ? AudioSource.file(lib.audioFile(e).path, tag: tag)
        : AudioSource.uri(Uri.parse(e.audioUrl), tag: tag);

    try {
      var start = lib.position(e);
      if (lib.finished.contains(e.id)) start = Duration.zero;
      await player.setAudioSource(source, initialPosition: start);
      await player.setSpeed(lib.speed);
      unawaited(player.play());
    } catch (err) {
      error = '$err';
      debugPrint('Playback failed: $err');
    }
    notifyListeners();
  }

  Future<void> toggle() async {
    if (player.playing) {
      await player.pause();
      _savePosition();
    } else if (current != null) {
      await play(current!);
    }
    notifyListeners();
  }

  Future<void> seekRelative(Duration delta) async {
    final dur = player.duration ?? Duration.zero;
    var target = player.position + delta;
    if (target < Duration.zero) target = Duration.zero;
    if (dur > Duration.zero && target > dur) target = dur;
    await player.seek(target);
  }

  Future<void> setSpeed(double s) async {
    lib.setSpeed(s);
    await player.setSpeed(s);
    notifyListeners();
  }

  void _onPosition(Duration pos) {
    final e = current;
    if (e == null || pos == Duration.zero) return;
    final now = DateTime.now();
    if (now.difference(_lastSave) > const Duration(seconds: 5)) {
      _lastSave = now;
      lib.setPosition(e, pos);
    }
  }

  void _onState(PlayerState s) {
    if (s.processingState == ProcessingState.completed && current != null) {
      lib.setFinished(current!, true);
      player.pause();
    }
    notifyListeners();
  }

  void _savePosition() {
    final e = current;
    if (e == null) return;
    final pos = player.position;
    if (pos > Duration.zero) {
      lib.setPosition(e, pos);
      lib.saveState(immediate: true);
    }
  }

  @override
  void dispose() {
    _savePosition();
    for (final s in _subs) {
      s.cancel();
    }
    player.dispose();
    super.dispose();
  }
}
