import 'package:flutter/material.dart';

import '../categories.dart';
import '../design.dart';
import '../l10n.dart';
import '../widgets.dart';

/// All episodes of one category under a large artwork header.
class CategoryScreen extends StatelessWidget {
  const CategoryScreen({super.key, required this.category});
  final BookCategory category;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final l = L10n.of(context);
    final text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: scope.lib,
      builder: (context, _) {
        final list =
            groupByCategory(scope.lib.episodes)[category.id] ?? const [];
        return Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                expandedHeight: 230,
                foregroundColor: Colors.white,
                backgroundColor: category.colors.last,
                flexibleSpace: FlexibleSpaceBar(
                  titlePadding: const EdgeInsetsDirectional.only(
                    start: 56,
                    end: 16,
                    bottom: 14,
                  ),
                  title: Text(
                    l.t(category.nameKey),
                    maxLines: 2,
                    style: text.titleMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  background: CategoryArt(
                    category: category,
                    iconSize: 220,
                    child: Align(
                      alignment: AlignmentDirectional.bottomStart,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(
                          start: 56,
                          bottom: 56,
                        ),
                        child: Text(
                          l.t(
                            category.id == 0 ? 'episodesCount' : 'booksCount',
                            {'n': list.length},
                          ),
                          style: text.labelLarge?.copyWith(
                            color: Colors.white70,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                sliver: SliverList.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) =>
                      EpisodeCard(list[i], showCategory: false),
                ),
              ),
            ],
          ),
          bottomNavigationBar: const MiniPlayer(),
        );
      },
    );
  }
}
