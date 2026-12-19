import 'package:flutter/material.dart';

import '../categories.dart';
import '../design.dart';
import '../feed.dart';
import '../l10n.dart';
import '../models.dart';
import '../widgets.dart';
import 'category.dart';
import 'settings.dart';

enum _Filter { all, downloaded, article, unplayed }

void openSettings(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));

/// App shell: Discover, Library and Blog with the mini player on top of the
/// navigation bar.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final l = L10n.of(context);
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          DiscoverTab(onShowLibrary: () => setState(() => _tab = 1)),
          const LibraryTab(key: PageStorageKey('library')),
          const LibraryTab(key: PageStorageKey('blog'), blog: true),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const MiniPlayer(safeBottom: false),
          NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: [
              NavigationDestination(
                icon: const Icon(Icons.explore_outlined),
                selectedIcon: const Icon(Icons.explore),
                label: l.t('tabDiscover'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.headphones_outlined),
                selectedIcon: const Icon(Icons.headphones),
                label: l.t('tabLibrary'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.article_outlined),
                selectedIcon: const Icon(Icons.article),
                label: l.t('tabBlog'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Start page: continue listening, latest episode and the category grid.
class DiscoverTab extends StatelessWidget {
  const DiscoverTab({super.key, required this.onShowLibrary});
  final VoidCallback onShowLibrary;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final l = L10n.of(context);
    return ListenableBuilder(
      listenable: scope.lib,
      builder: (context, _) {
        final lib = scope.lib;
        final audio = lib.episodes.where((e) => e.hasAudio).toList();
        final resume = audio
            .where(
              (e) => lib.progress(e) > 0.01 && !lib.finished.contains(e.id),
            )
            .take(10)
            .toList();
        final groups = groupByCategory(audio);
        final cats = [
          ...bookCategories.where((c) => groups[c.id]?.isNotEmpty ?? false),
          if (groups[0]?.isNotEmpty ?? false) otherCategory,
        ];
        return RefreshIndicator(
          onRefresh: lib.sync,
          child: CustomScrollView(
            slivers: [
              SliverAppBar(
                floating: true,
                title: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.asset('assets/icon/icon.png', width: 34),
                    ),
                    const SizedBox(width: 12),
                    Text(l.t('appTitle')),
                  ],
                ),
                actions: [
                  IconButton(
                    tooltip: l.t('refresh'),
                    icon: const Icon(Icons.refresh),
                    onPressed: lib.syncing ? null : lib.sync,
                  ),
                  IconButton(
                    tooltip: l.t('settings'),
                    icon: const Icon(Icons.settings_outlined),
                    onPressed: () => openSettings(context),
                  ),
                ],
              ),
              SliverToBoxAdapter(child: _StatusBar()),
              if (audio.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        l.t('noEpisodes'),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                )
              else ...[
                SliverToBoxAdapter(child: _HeroCard(audio.first)),
                if (resume.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: SectionHeader(l.t('continueListening')),
                  ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 214,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: resume.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (_, i) => _ResumeCard(resume[i]),
                      ),
                    ),
                  ),
                ],
                SliverToBoxAdapter(child: SectionHeader(l.t('categories'))),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverGrid.builder(
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 240,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: 1.0,
                        ),
                    itemCount: cats.length,
                    itemBuilder: (context, i) => CategoryCard(
                      category: cats[i],
                      episodes: groups[cats[i].id]!,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => CategoryScreen(category: cats[i]),
                        ),
                      ),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SectionHeader(
                    l.t('newEpisodes'),
                    action: l.t('seeAll'),
                    onAction: onShowLibrary,
                  ),
                ),
                SliverList.builder(
                  itemCount: audio.length.clamp(0, 6) - 1,
                  itemBuilder: (_, i) => EpisodeCard(audio[i + 1]),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 24)),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Large card of the newest episode on the category artwork.
class _HeroCard extends StatelessWidget {
  const _HeroCard(this.e);
  final Episode e;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final l = L10n.of(context);
    final text = Theme.of(context).textTheme;
    final cat = categoryOf(e);
    final book = bookFor(e);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: SizedBox(
        height: 220,
        child: Card(
          child: InkWell(
            onTap: () => openEpisode(context, e),
            child: CategoryArt(
              category: cat,
              iconSize: 200,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black45,
                            blurRadius: 18,
                            offset: Offset(0, 8),
                          ),
                        ],
                      ),
                      child: Cover(e, size: 120, radius: 18),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              l.t('latestEpisode'),
                              style: text.labelSmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: Text(
                              e.title,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              textDirection: TextDirection.rtl,
                              style: text.titleMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                height: 1.4,
                              ),
                            ),
                          ),
                          if (book != null)
                            BookLine(book, compact: true, color: Colors.white),
                          const SizedBox(height: 10),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: cat.colors.last,
                              minimumSize: const Size(0, 40),
                            ),
                            onPressed: () => scope.player.play(e),
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: Text(l.t('listenNow')),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small card in the horizontal "continue listening" row.
class _ResumeCard extends StatelessWidget {
  const _ResumeCard(this.e);
  final Episode e;

  @override
  Widget build(BuildContext context) {
    final lib = AppScope.of(context).lib;
    final text = Theme.of(context).textTheme;
    final cat = categoryOf(e);
    final book = bookFor(e);
    return SizedBox(
      width: 140,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => openEpisode(context, e),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                Cover(e, size: 140, radius: 18),
                PositionedDirectional(
                  start: 10,
                  end: 10,
                  bottom: 10,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: lib.progress(e),
                      minHeight: 5,
                      color: Colors.white,
                      backgroundColor: Colors.black38,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              book?.title ?? e.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textDirection: book == null ? TextDirection.rtl : null,
              style: text.labelLarge?.copyWith(height: 1.3),
            ),
            Text(
              L10n.of(context).t(cat.nameKey),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.labelSmall?.copyWith(color: cat.colors.first),
            ),
          ],
        ),
      ),
    );
  }
}

/// Searchable list of all podcast episodes or blog posts.
class LibraryTab extends StatefulWidget {
  const LibraryTab({super.key, this.blog = false});
  final bool blog;

  @override
  State<LibraryTab> createState() => _LibraryTabState();
}

class _LibraryTabState extends State<LibraryTab> {
  bool get _blog => widget.blog;
  String _query = '';
  _Filter _filter = _Filter.all;

  /// Search index: episode id -> normalized searchable text.
  final Map<String, String> _searchCache = {};

  String _searchText(Episode e) => _searchCache.putIfAbsent(
    e.id,
    () => normalizeTitle(
      '${e.title} ${e.subtitle} ${e.number ?? ''} ${htmlToText(e.articleHtml ?? '')} '
      '${htmlToText(e.notesHtml)}',
    ),
  );

  List<Episode> _visible(List<Episode> all) {
    final scope = AppScope.of(context);
    final q = normalizeTitle(_query);
    final numQuery = _blog ? null : int.tryParse(_query.trim());
    return all.where((e) {
      switch (_blog ? _Filter.all : _filter) {
        case _Filter.downloaded:
          if (!scope.lib.isDownloaded(e)) return false;
        case _Filter.article:
          if (!e.hasArticle) return false;
        case _Filter.unplayed:
          if (scope.lib.finished.contains(e.id)) return false;
        case _Filter.all:
          break;
      }
      if (numQuery != null) return e.number == numQuery;
      if (q.isEmpty) return true;
      return _searchText(e).contains(q);
    }).toList();
  }

  Future<void> _downloadAll(List<Episode> list) async {
    final scope = AppScope.of(context);
    final l = L10n.of(context);
    final todo = list
        .where((e) => e.hasAudio && !scope.lib.isDownloaded(e))
        .toList();
    if (todo.isEmpty) return;
    final bytes = todo.fold<int>(0, (s, e) => s + e.audioSize);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.t('downloadAllTitle')),
        content: Text(
          l.t('downloadAllBody', {
            'count': todo.length,
            'size': formatBytes(bytes),
          }),
        ),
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
    if (ok == true) scope.downloader.enqueueAll(todo);
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final l = L10n.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([scope.lib, scope.downloader]),
      builder: (context, _) {
        final lib = scope.lib;
        if (lib.syncing) _searchCache.clear();
        final list = _visible(_blog ? lib.blog : lib.episodes);
        return Scaffold(
          appBar: AppBar(
            title: Text(l.t(_blog ? 'tabBlog' : 'tabLibrary')),
            actions: [
              IconButton(
                tooltip: l.t('refresh'),
                icon: const Icon(Icons.refresh),
                onPressed: lib.syncing ? null : lib.sync,
              ),
              PopupMenuButton<String>(
                onSelected: (v) {
                  switch (v) {
                    case 'all':
                      _downloadAll(lib.episodes);
                    case 'shown':
                      _downloadAll(list);
                    case 'cancel':
                      scope.downloader.cancelAll();
                    case 'voice':
                      final target = l.translationTarget;
                      final todo = list.where((e) => e.hasAudio).toList();
                      scope.voice.enqueueAll(todo, target);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(l.t('queueAdded', {'n': todo.length})),
                        ),
                      );
                    case 'settings':
                      openSettings(context);
                  }
                },
                itemBuilder: (_) => [
                  if (!_blog)
                    PopupMenuItem(
                      value: 'all',
                      child: Text(l.t('downloadAll')),
                    ),
                  if (!_blog && (_filter != _Filter.all || _query.isNotEmpty))
                    PopupMenuItem(
                      value: 'shown',
                      child: Text(l.t('downloadFiltered')),
                    ),
                  if (!_blog &&
                      scope.voice.transcriptionReady &&
                      (_filter != _Filter.all || _query.isNotEmpty))
                    PopupMenuItem(
                      value: 'voice',
                      child: Text(
                        l.t('queueShown', {
                          'lang': L10n.languageNames[l.translationTarget] ?? '',
                        }),
                      ),
                    ),
                  if (scope.downloader.pending > 0)
                    PopupMenuItem(
                      value: 'cancel',
                      child: Text(l.t('cancelAll')),
                    ),
                  PopupMenuItem(
                    value: 'settings',
                    child: Text(l.t('settings')),
                  ),
                ],
              ),
            ],
          ),
          body: SafeArea(
            top: false,
            bottom: false,
            child: Column(
              children: [
                _StatusBar(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: SearchBar(
                    hintText: l.t('search'),
                    leading: const Icon(Icons.search),
                    onChanged: (v) => setState(() => _query = v),
                    trailing: [
                      if (_query.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () => setState(() => _query = ''),
                        ),
                    ],
                  ),
                ),
                if (!_blog)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    child: Row(
                      children: [
                        for (final f in _Filter.values)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: FilterChip(
                              label: Text(
                                l.t(switch (f) {
                                  _Filter.all => 'filterAll',
                                  _Filter.downloaded => 'filterDownloaded',
                                  _Filter.article => 'filterArticle',
                                  _Filter.unplayed => 'filterUnplayed',
                                }),
                              ),
                              selected: _filter == f,
                              onSelected: (_) => setState(() => _filter = f),
                            ),
                          ),
                      ],
                    ),
                  ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: lib.sync,
                    child: list.isEmpty
                        ? ListView(
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(32),
                                child: Text(
                                  l.t(
                                    (_blog ? lib.blog : lib.episodes).isEmpty
                                        ? (_blog ? 'noBlog' : 'noEpisodes')
                                        : 'noResults',
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.only(top: 4, bottom: 16),
                            itemCount: list.length,
                            itemBuilder: (context, i) => _blog
                                ? BlogCard(list[i])
                                : EpisodeCard(list[i]),
                          ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _StatusBar extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final lib = scope.lib;
    final l = L10n.of(context);
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.bodySmall;
    if (lib.syncing) {
      final s = lib.syncStatus;
      return Column(
        children: [
          const LinearProgressIndicator(minHeight: 2),
          if (s != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: Text(l.t(s.key, s.args), style: style),
            ),
        ],
      );
    }
    final lines = <Widget>[];
    if (lib.syncError != null) {
      lines.add(
        Text(l.t(lib.syncError!), style: style?.copyWith(color: scheme.error)),
      );
    }
    final pending = scope.downloader.pending;
    lines.add(
      Text(
        [
          lib.lastSync == null
              ? l.t('neverSynced')
              : l.t('lastSync', {
                  'date':
                      '${formatDate(lib.lastSync!)} '
                      '${lib.lastSync!.hour.toString().padLeft(2, '0')}:'
                      '${lib.lastSync!.minute.toString().padLeft(2, '0')}',
                }),
          l.t('count', {'n': lib.episodes.length}),
          if (pending > 0) l.t('pending', {'n': pending}),
        ].join(' · '),
        style: style,
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: lines,
      ),
    );
  }
}

class BlogCard extends StatelessWidget {
  const BlogCard(this.e, {super.key});
  final Episode e;

  @override
  Widget build(BuildContext context) {
    final l = L10n.of(context);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final plain = htmlToText(e.articleHtml ?? '');
    final words = plain.split(RegExp(r'\s+')).length;
    final minutes = (words / 200).ceil().clamp(1, 999);
    final teaser = plain.replaceAll(RegExp(r'\s+'), ' ').trim();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Card(
        child: InkWell(
          onTap: () => openEpisode(context, e),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Cover(e, size: 92, radius: 14),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        e.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textDirection: TextDirection.rtl,
                        style: text.titleSmall?.copyWith(height: 1.4),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        teaser,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textDirection: TextDirection.rtl,
                        style: text.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(Icons.schedule, size: 14, color: scheme.primary),
                          const SizedBox(width: 4),
                          Text(
                            '${formatDate(e.published)} · '
                            '${l.t('readTime', {'n': minutes})}',
                            style: text.labelSmall?.copyWith(
                              color: scheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
