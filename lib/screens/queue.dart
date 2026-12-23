import 'package:flutter/material.dart';

import '../categories.dart';
import '../l10n.dart';
import '../widgets.dart';
import 'episode.dart';

/// The read-aloud queue: reorder by dragging, remove entries, postpone the
/// running job or clear everything.
class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key});

  Future<void> _confirmClear(BuildContext context) async {
    final l = L10n.of(context);
    final voice = AppScope.of(context).voice;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l.t('queueClearConfirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.t('clearQueue')),
          ),
        ],
      ),
    );
    if (ok == true) await voice.clearQueue();
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final voice = scope.voice;
    final l = L10n.of(context);
    final textTheme = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: voice,
      builder: (context, _) {
        final queue = voice.queue;
        final job = voice.job;
        return Scaffold(
          appBar: AppBar(
            title: Text(l.t('queueTitle')),
            actions: [
              if (queue.isNotEmpty)
                IconButton(
                  tooltip: l.t('clearQueue'),
                  icon: const Icon(Icons.clear_all),
                  onPressed: () => _confirmClear(context),
                ),
            ],
          ),
          body: queue.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      l.t('queueEmpty'),
                      textAlign: TextAlign.center,
                      style: textTheme.bodyMedium,
                    ),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (voice.waitingForCharger)
                      ListTile(
                        leading: const Icon(Icons.power),
                        title: Text(l.t('waitingCharger')),
                        trailing: FilledButton.tonal(
                          onPressed: voice.startNow,
                          child: Text(l.t('startNow')),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                      child: Text(l.t('queueHint'), style: textTheme.bodySmall),
                    ),
                    Expanded(
                      child: ReorderableListView.builder(
                        buildDefaultDragHandles: false,
                        padding: const EdgeInsets.only(bottom: 24),
                        itemCount: queue.length,
                        onReorderItem: voice.reorderQueue,
                        itemBuilder: (context, i) {
                          final q = queue[i];
                          final e = scope.lib.byId(q.id);
                          final running = job?.episodeId == q.id;
                          final book = e == null ? null : bookFor(e);
                          final title = book?.title ?? e?.title ?? q.id;
                          final langName =
                              L10n.languageNames[q.target] ?? q.target;
                          final String subtitle;
                          if (running) {
                            subtitle = job!.cancelled
                                ? l.t('voiceCancelling')
                                : voiceStageText(l, job);
                          } else if (e != null &&
                              voice.hasTranscript(e, 'fa')) {
                            subtitle = l.t('queueLight', {'lang': langName});
                          } else {
                            subtitle = l.t('queueFull', {'lang': langName});
                          }
                          return Material(
                            key: ValueKey(q.id),
                            child: ListTile(
                              leading: ReorderableDragStartListener(
                                index: i,
                                child: const Icon(Icons.drag_handle),
                              ),
                              title: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(subtitle),
                                  if (running)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: LinearProgressIndicator(
                                        value: job!.progress > 0
                                            ? job.progress
                                            : null,
                                      ),
                                    ),
                                ],
                              ),
                              onTap: e == null
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            EpisodeScreen(episodeId: e.id),
                                      ),
                                    ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (running &&
                                      !job!.cancelled &&
                                      queue.length > 1)
                                    IconButton(
                                      tooltip: l.t('queuePostpone'),
                                      icon: const Icon(Icons.low_priority),
                                      onPressed: voice.postponeJob,
                                    ),
                                  IconButton(
                                    tooltip: l.t('voiceRemoveQueue'),
                                    icon: const Icon(Icons.close),
                                    onPressed: running && job!.cancelled
                                        ? null
                                        : () => voice.removeFromQueue(q.id),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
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
