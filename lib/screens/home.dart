import 'package:flutter/material.dart';

import '../feed.dart';
import '../l10n.dart';
import '../models.dart';
import '../widgets.dart';
import 'episode.dart';
import 'settings.dart';

enum _Filter { all, downloaded, article, unplayed }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _query = '';
  _Filter _filter = _Filter.all;
  bool _blog = false;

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
        return DefaultTabController(
          length: 2,
          initialIndex: _blog ? 1 : 0,
          child: Scaffold(
            appBar: AppBar(
              title: Text(l.t('appTitle')),
              bottom: TabBar(
                onTap: (i) => setState(() => _blog = i == 1),
                tabs: [
                  Tab(text: l.t('tabPodcast')),
                  Tab(text: l.t('tabBlog')),
                ],
              ),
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
                            content: Text(
                              l.t('queueAdded', {'n': todo.length}),
                            ),
                          ),
                        );
                      case 'settings':
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const SettingsScreen(),
                          ),
                        );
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
                            'lang':
                                L10n.languageNames[l.translationTarget] ?? '',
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
                      elevation: const WidgetStatePropertyAll(0),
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
                              itemCount: list.length,
                              itemBuilder: (context, i) => _blog
                                  ? _BlogTile(list[i])
                                  : _EpisodeTile(list[i]),
                            ),
                    ),
                  ),
                ],
              ),
            ),
            bottomNavigationBar: const MiniPlayer(),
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

class _EpisodeTile extends StatelessWidget {
  const _EpisodeTile(this.e);
  final Episode e;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final l = L10n.of(context);
    final lib = scope.lib;
    final progress = lib.progress(e);
    final played = lib.finished.contains(e.id);
    final meta = [
      if (e.number != null) '#${e.number}',
      formatDate(e.published),
      if (e.durationSec > 0) formatDuration(Duration(seconds: e.durationSec)),
      if (!e.hasAudio) l.t('textOnly'),
    ].join(' · ');
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => EpisodeScreen(episodeId: e.id)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
        child: Row(
          children: [
            Opacity(opacity: played ? 0.55 : 1, child: Cover(e)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    e.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.rtl,
                    style: textTheme.titleSmall?.copyWith(
                      color: played ? Theme.of(context).disabledColor : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          meta,
                          style: textTheme.bodySmall,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (e.hasArticle) ...[
                        const SizedBox(width: 6),
                        Icon(
                          Icons.article_outlined,
                          size: 14,
                          color: textTheme.bodySmall?.color,
                        ),
                      ],
                      if (played) ...[
                        const SizedBox(width: 6),
                        Icon(
                          Icons.check,
                          size: 14,
                          color: textTheme.bodySmall?.color,
                        ),
                      ],
                    ],
                  ),
                  if (progress > 0 && !played)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 3,
                      ),
                    ),
                ],
              ),
            ),
            DownloadButton(e),
          ],
        ),
      ),
    );
  }
}

class _BlogTile extends StatelessWidget {
  const _BlogTile(this.e);
  final Episode e;

  @override
  Widget build(BuildContext context) {
    final l = L10n.of(context);
    final textTheme = Theme.of(context).textTheme;
    final words = htmlToText(e.articleHtml ?? '').split(RegExp(r'\s+')).length;
    final minutes = (words / 200).ceil().clamp(1, 999);
    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => EpisodeScreen(episodeId: e.id)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(
          children: [
            Cover(e),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    e.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.rtl,
                    style: textTheme.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${formatDate(e.published)} · ${l.t('readTime', {'n': minutes})}',
                    style: textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
