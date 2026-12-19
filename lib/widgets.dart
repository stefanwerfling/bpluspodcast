import 'dart:io';

import 'package:flutter/material.dart';

import 'downloads.dart';
import 'l10n.dart';
import 'library.dart';
import 'models.dart';
import 'player.dart';
import 'screens/player_screen.dart';
import 'translator.dart';
import 'voice.dart';

/// Makes the app-wide services available to the widget tree.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.lib,
    required this.downloader,
    required this.player,
    required this.translator,
    required this.voice,
    required super.child,
  });

  final Library lib;
  final Downloader downloader;
  final PlayerController player;
  final ArticleTranslator translator;
  final VoiceService voice;

  static AppScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!;

  Listenable get all => Listenable.merge([lib, downloader, player, voice]);

  @override
  bool updateShouldNotify(AppScope oldWidget) => false;
}

/// Episode cover, cached on disk after the first load.
class Cover extends StatefulWidget {
  const Cover(this.episode, {super.key, this.size = 56, this.radius = 8});
  final Episode episode;
  final double size;
  final double radius;

  @override
  State<Cover> createState() => _CoverState();
}

class _CoverState extends State<Cover> {
  Future<File?>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= AppScope.of(context).lib.ensureCover(widget.episode);
  }

  @override
  void didUpdateWidget(Cover old) {
    super.didUpdateWidget(old);
    if (old.episode.id != widget.episode.id) {
      _future = AppScope.of(context).lib.ensureCover(widget.episode);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final placeholder = Container(
      width: widget.size,
      height: widget.size,
      color: scheme.secondaryContainer,
      child: Icon(
        widget.episode.hasAudio ? Icons.headphones : Icons.article_outlined,
        color: scheme.onSecondaryContainer,
        size: widget.size * 0.45,
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: FutureBuilder<File?>(
        future: _future,
        builder: (context, snap) {
          final f = snap.data;
          if (f == null) return placeholder;
          return Image.file(
            f,
            width: widget.size,
            height: widget.size,
            fit: BoxFit.cover,
            cacheWidth: (widget.size * dpr).round(),
            errorBuilder: (_, _, _) => placeholder,
          );
        },
      ),
    );
  }
}

/// Download state icon/button for an episode.
class DownloadButton extends StatelessWidget {
  const DownloadButton(this.episode, {super.key});
  final Episode episode;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final l = L10n.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([scope.lib, scope.downloader]),
      builder: (context, _) {
        final e = episode;
        final dl = scope.downloader;
        if (!e.hasAudio) return const SizedBox(width: 48);
        if (scope.lib.isDownloaded(e)) {
          return IconButton(
            tooltip: l.t('deleteDownload'),
            icon: Icon(
              Icons.offline_pin,
              color: Theme.of(context).colorScheme.primary,
            ),
            onPressed: () => confirmDelete(context, e),
          );
        }
        if (dl.current == e.id) {
          final p = dl.progress[e.id] ?? 0;
          return IconButton(
            tooltip: l.t('downloading', {'pct': (p * 100).round()}),
            onPressed: () => dl.cancel(e),
            icon: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(
                    value: p > 0 ? p : null,
                    strokeWidth: 2.5,
                  ),
                ),
                const Icon(Icons.stop, size: 14),
              ],
            ),
          );
        }
        if (dl.isQueued(e)) {
          return IconButton(
            tooltip: l.t('queued'),
            icon: const Icon(Icons.hourglass_top),
            onPressed: () => dl.cancel(e),
          );
        }
        if (dl.errors.containsKey(e.id)) {
          return IconButton(
            tooltip: l.t('downloadError'),
            icon: Icon(
              Icons.error_outline,
              color: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => dl.enqueue(e),
          );
        }
        return IconButton(
          tooltip: l.t('download'),
          icon: const Icon(Icons.download_outlined),
          onPressed: () => dl.enqueue(e),
        );
      },
    );
  }
}

Future<void> confirmDelete(BuildContext context, Episode e) async {
  final l = L10n.of(context);
  final lib = AppScope.of(context).lib;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l.t('deleteDownload')),
      content: Text(e.title, textDirection: TextDirection.rtl),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(l.t('cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(l.t('ok')),
        ),
      ],
    ),
  );
  if (ok == true) await lib.deleteAudio(e);
}

/// Compact player shown at the bottom of the screens.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key, this.safeBottom = true});

  /// False when a navigation bar below already handles the system inset.
  final bool safeBottom;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final pc = scope.player;
    return ListenableBuilder(
      listenable: pc,
      builder: (context, _) {
        final e = pc.current;
        if (e == null) return const SizedBox.shrink();
        final scheme = Theme.of(context).colorScheme;
        return Material(
          color: scheme.surfaceContainerHigh,
          child: SafeArea(
            top: false,
            bottom: safeBottom,
            child: InkWell(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const PlayerScreen()),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  StreamBuilder<Duration>(
                    stream: pc.player.positionStream,
                    builder: (context, snap) {
                      final d =
                          pc.player.duration ??
                          Duration(seconds: e.durationSec);
                      final p = d.inMilliseconds > 0
                          ? (snap.data ?? Duration.zero).inMilliseconds /
                                d.inMilliseconds
                          : 0.0;
                      return LinearProgressIndicator(
                        value: p.clamp(0, 1),
                        minHeight: 2,
                      );
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                    child: Row(
                      children: [
                        Cover(e, size: 44, radius: 6),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            e.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textDirection: TextDirection.rtl,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.replay_10),
                          onPressed: () =>
                              pc.seekRelative(const Duration(seconds: -15)),
                        ),
                        PlayPauseButton(size: 36),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class PlayPauseButton extends StatelessWidget {
  const PlayPauseButton({super.key, this.size = 36});
  final double size;

  @override
  Widget build(BuildContext context) {
    final pc = AppScope.of(context).player;
    final l = L10n.of(context);
    return StreamBuilder(
      stream: pc.player.playerStateStream,
      builder: (context, snap) {
        final playing = snap.data?.playing ?? false;
        final buffering =
            snap.data?.processingState.name == 'loading' ||
            snap.data?.processingState.name == 'buffering';
        if (buffering && playing) {
          return SizedBox(
            width: size + 16,
            height: size + 16,
            child: const Padding(
              padding: EdgeInsets.all(12),
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
          );
        }
        return IconButton(
          iconSize: size,
          tooltip: playing ? l.t('pause') : l.t('play'),
          icon: Icon(
            playing ? Icons.pause_circle_filled : Icons.play_circle_filled,
          ),
          onPressed: pc.toggle,
        );
      },
    );
  }
}

/// Localized description of a running German-version job.
String voiceStageText(L10n l, VoiceJob j) {
  final pct = (j.progress * 100).round();
  return l.t(
    switch (j.stage) {
      VoiceStage.download => 'stageDownload',
      VoiceStage.transcribe => 'stageTranscribe',
      VoiceStage.translate => 'stageTranslate',
      VoiceStage.speak => 'stageSpeak',
      VoiceStage.encode => 'stageEncode',
    },
    {'pct': pct},
  );
}
