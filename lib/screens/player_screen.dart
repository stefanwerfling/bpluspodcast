import 'package:flutter/material.dart';

import '../categories.dart';
import '../design.dart';
import '../l10n.dart';
import '../models.dart';
import '../widgets.dart';
import 'episode.dart';

const _speeds = [0.75, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0];

class PlayerScreen extends StatelessWidget {
  const PlayerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final pc = scope.player;
    final l = L10n.of(context);
    return ListenableBuilder(
      listenable: pc,
      builder: (context, _) {
        final e = pc.current;
        if (e == null) return Scaffold(appBar: AppBar());
        final textTheme = Theme.of(context).textTheme;
        final scheme = Theme.of(context).colorScheme;
        final cat = categoryOf(e);
        final book = bookFor(e);
        final accent = cat.colors.first;
        return Scaffold(
          extendBodyBehindAppBar: true,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            actions: [
              IconButton(
                icon: const Icon(Icons.article_outlined),
                onPressed: () => Navigator.of(context).pushReplacement(
                  MaterialPageRoute<void>(
                    builder: (_) => EpisodeScreen(episodeId: e.baseId),
                  ),
                ),
              ),
            ],
          ),
          body: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, 0.65],
                colors: [accent.withValues(alpha: 0.45), scheme.surface],
              ),
            ),
            child: SafeArea(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: accent,
                  thumbColor: accent,
                  inactiveTrackColor: accent.withValues(alpha: 0.2),
                ),
                child: LayoutBuilder(
                  builder: (context, c) {
                    final coverSize = (c.maxWidth - 64)
                        .clamp(120.0, 360.0)
                        .toDouble();
                    return ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      children: [
                        const SizedBox(height: 8),
                        Center(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(24),
                              boxShadow: [
                                BoxShadow(
                                  color: accent.withValues(alpha: 0.5),
                                  blurRadius: 40,
                                  offset: const Offset(0, 16),
                                ),
                              ],
                            ),
                            child: Cover(e, size: coverSize, radius: 24),
                          ),
                        ),
                        const SizedBox(height: 28),
                        if (book != null) ...[
                          Center(child: BookLine(book, color: accent)),
                          const SizedBox(height: 6),
                        ],
                        Text(
                          e.title,
                          textAlign: TextAlign.center,
                          textDirection: TextDirection.rtl,
                          style: textTheme.titleLarge,
                        ),
                        if (e.subtitle.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              e.subtitle,
                              textAlign: TextAlign.center,
                              textDirection: TextDirection.rtl,
                              style: textTheme.bodyMedium,
                            ),
                          ),
                        const SizedBox(height: 16),
                        StreamBuilder<Duration>(
                          stream: pc.player.positionStream,
                          builder: (context, snap) {
                            final pos = snap.data ?? Duration.zero;
                            final dur =
                                pc.player.duration ??
                                Duration(seconds: e.durationSec);
                            final max = dur.inMilliseconds.toDouble();
                            return Column(
                              children: [
                                Slider(
                                  value: max > 0
                                      ? pos.inMilliseconds
                                            .clamp(0, max)
                                            .toDouble()
                                      : 0,
                                  max: max > 0 ? max : 1,
                                  onChanged: max > 0
                                      ? (v) => pc.player.seek(
                                          Duration(milliseconds: v.round()),
                                        )
                                      : null,
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        formatDuration(pos),
                                        style: textTheme.bodySmall,
                                      ),
                                      Text(
                                        '-${formatDuration(dur - pos < Duration.zero ? Duration.zero : dur - pos)}',
                                        style: textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 8),
                        // Media controls always run left-to-right, even in Persian.
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IconButton(
                                iconSize: 36,
                                icon: const Icon(Icons.replay_10),
                                onPressed: () => pc.seekRelative(
                                  const Duration(seconds: -15),
                                ),
                              ),
                              const SizedBox(width: 16),
                              const PlayPauseButton(size: 72),
                              const SizedBox(width: 16),
                              IconButton(
                                iconSize: 36,
                                icon: const Icon(Icons.forward_30),
                                onPressed: () => pc.seekRelative(
                                  const Duration(seconds: 30),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Center(
                          child: PopupMenuButton<double>(
                            tooltip: l.t('speed'),
                            initialValue: scope.lib.speed,
                            onSelected: pc.setSpeed,
                            itemBuilder: (_) => [
                              for (final s in _speeds)
                                PopupMenuItem(value: s, child: Text('${s}x')),
                            ],
                            child: Chip(
                              avatar: const Icon(Icons.speed, size: 18),
                              label: Text(
                                '${l.t('speed')}: ${scope.lib.speed}x',
                              ),
                            ),
                          ),
                        ),
                        if (pc.error != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 16),
                            child: Text(
                              l.t('playbackError'),
                              textAlign: TextAlign.center,
                              style: textTheme.bodySmall?.copyWith(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                        const SizedBox(height: 24),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
