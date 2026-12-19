import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'categories.dart';
import 'l10n.dart';
import 'models.dart';
import 'screens/episode.dart';
import 'widgets.dart';

/// Decorative category artwork: gradient, soft circles, a wave and a large
/// translucent icon. Used behind category cards and screen headers.
class CategoryArt extends StatelessWidget {
  const CategoryArt({
    super.key,
    required this.category,
    this.child,
    this.iconSize = 120,
  });
  final BookCategory category;
  final Widget? child;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final c = category.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: c,
        ),
      ),
      // Sized by [child] (or the parent's constraints); the art fills it.
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(painter: _ArtPainter(category.id)),
          ),
          PositionedDirectional(
            end: -iconSize * 0.18,
            top: -iconSize * 0.12,
            child: Icon(
              category.icon,
              size: iconSize,
              color: Colors.white.withValues(alpha: 0.16),
            ),
          ),
          ?child,
        ],
      ),
    );
  }
}

class _ArtPainter extends CustomPainter {
  _ArtPainter(this.seed);
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(seed * 7919 + 13);
    final circle = Paint()..color = Colors.white.withValues(alpha: 0.07);
    for (var i = 0; i < 3; i++) {
      final r = size.shortestSide * (0.25 + rnd.nextDouble() * 0.35);
      canvas.drawCircle(
        Offset(size.width * rnd.nextDouble(), size.height * rnd.nextDouble()),
        r,
        circle,
      );
    }
    final ring = Paint()
      ..color = Colors.white.withValues(alpha: 0.10)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(
      Offset(size.width * 0.15, size.height * 1.05),
      size.shortestSide * 0.55,
      ring,
    );
    final wave = Path()..moveTo(0, size.height * 0.78);
    for (var x = 0.0; x <= size.width; x += 4) {
      wave.lineTo(
        x,
        size.height * 0.78 +
            math.sin(x / size.width * math.pi * 2 + seed) * size.height * 0.05,
      );
    }
    wave
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      wave,
      Paint()..color = Colors.black.withValues(alpha: 0.12),
    );
  }

  @override
  bool shouldRepaint(_ArtPainter old) => old.seed != seed;
}

/// Grid card of a category with a fanned stack of episode covers.
class CategoryCard extends StatelessWidget {
  const CategoryCard({
    super.key,
    required this.category,
    required this.episodes,
    required this.onTap,
  });
  final BookCategory category;
  final List<Episode> episodes;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = L10n.of(context);
    final text = Theme.of(context).textTheme;
    return Card(
      child: InkWell(
        onTap: onTap,
        child: CategoryArt(
          category: category,
          iconSize: 110,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.t(category.nameKey),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  l.t(category.id == 0 ? 'episodesCount' : 'booksCount', {
                    'n': episodes.length,
                  }),
                  style: text.labelMedium?.copyWith(color: Colors.white70),
                ),
                const Spacer(),
                SizedBox(height: 66, child: _CoverFan(episodes.take(3))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CoverFan extends StatelessWidget {
  const _CoverFan(this.episodes);
  final Iterable<Episode> episodes;

  @override
  Widget build(BuildContext context) {
    final list = episodes.toList();
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (var i = list.length - 1; i >= 0; i--)
          PositionedDirectional(
            start: i * 34.0,
            bottom: 0,
            child: Transform.rotate(
              angle: (i - 1) * 0.08,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black38,
                      blurRadius: 8,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                child: Cover(list[i], size: 62, radius: 10),
              ),
            ),
          ),
      ],
    );
  }
}

/// Section title with an optional trailing action.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: Theme.of(context).textTheme.titleLarge),
          ),
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action!)),
        ],
      ),
    );
  }
}

void openEpisode(BuildContext context, Episode e) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => EpisodeScreen(episodeId: e.id)),
  );
}

/// Book title + author line for book-summary episodes.
class BookLine extends StatelessWidget {
  const BookLine(this.book, {super.key, this.color, this.compact = false});
  final Book book;
  final Color? color;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: book.title,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            TextSpan(
              text: ' · ${book.author}',
              style: TextStyle(color: color?.withValues(alpha: 0.75)),
            ),
          ],
        ),
        maxLines: compact ? 1 : 2,
        overflow: TextOverflow.ellipsis,
        style: (compact ? text.labelMedium : text.bodyMedium)?.copyWith(
          color: color,
        ),
      ),
    );
  }
}

/// Episode row used in lists: cover, book, Persian title, meta, progress.
class EpisodeCard extends StatelessWidget {
  const EpisodeCard(this.e, {super.key, this.showCategory = true});
  final Episode e;
  final bool showCategory;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final l = L10n.of(context);
    final lib = scope.lib;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final book = bookFor(e);
    final cat = categoryOf(e);
    final progress = lib.progress(e);
    final played = lib.finished.contains(e.id);
    final meta = [
      if (bookNumber(e) != null) '#${bookNumber(e)}',
      formatDate(e.published),
      if (e.durationSec > 0) formatDuration(Duration(seconds: e.durationSec)),
      if (!e.hasAudio) l.t('textOnly'),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: Card(
        child: InkWell(
          onTap: () => openEpisode(context, e),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(10, 10, 4, 10),
            child: Row(
              children: [
                Opacity(
                  opacity: played ? 0.5 : 1,
                  child: Cover(e, size: 76, radius: 14),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (book != null) ...[
                        BookLine(book, compact: true, color: scheme.primary),
                        const SizedBox(height: 2),
                      ],
                      Text(
                        e.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textDirection: TextDirection.rtl,
                        style: text.titleSmall?.copyWith(
                          height: 1.35,
                          color: played ? scheme.outline : null,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          if (showCategory && book != null) ...[
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: cat.colors.first,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Flexible(
                            child: Text(
                              meta,
                              style: text.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (e.hasArticle) ...[
                            const SizedBox(width: 6),
                            Icon(
                              Icons.article_outlined,
                              size: 14,
                              color: scheme.onSurfaceVariant,
                            ),
                          ],
                          if (played) ...[
                            const SizedBox(width: 6),
                            Icon(
                              Icons.check_circle,
                              size: 14,
                              color: scheme.primary,
                            ),
                          ],
                        ],
                      ),
                      if (progress > 0 && !played)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 4,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                DownloadButton(e),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
