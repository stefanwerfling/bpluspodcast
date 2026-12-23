import 'package:flutter/material.dart';

import '../l10n.dart';
import '../models.dart';
import '../voice.dart';
import '../widgets.dart';
import 'queue.dart';
import 'settings.dart';

/// "Listen in German" card on the episode screen: creates the transcript,
/// translation and read-aloud audio, shows progress and plays the result.
class VoicePanel extends StatelessWidget {
  const VoicePanel({super.key, required this.episode, required this.target});
  final Episode episode;
  final String target;

  void _openQueue(BuildContext context) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const QueueScreen()));

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final voice = scope.voice;
    final l = L10n.of(context);
    final e = episode;
    final langName = L10n.languageNames[target] ?? target;
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    return ListenableBuilder(
      listenable: Listenable.merge([voice, scope.lib]),
      builder: (context, _) {
        final hasVoice = voice.hasVoice(e, target);
        final hasTranslation = voice.hasTranscript(e, target);
        final hasOriginal = voice.hasTranscript(e, 'fa');
        final running = voice.isRunning(e);
        final job = voice.job;
        final done = voiceSupported ? hasVoice : hasTranslation;
        final queuePos = voice.queuePosition(e);

        final children = <Widget>[
          Row(
            children: [
              Icon(Icons.record_voice_over, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.t('voiceSection', {'lang': langName}),
                  style: textTheme.titleSmall,
                ),
              ),
              if ((hasOriginal || hasVoice || voice.hasPartialTranscript(e)) &&
                  !running &&
                  queuePos == 0)
                PopupMenuButton<String>(
                  onSelected: (v) {
                    switch (v) {
                      case 'revoice':
                        voice.recreateVoice(e, target);
                      case 'retranslate':
                        voice.retranslate(e, target);
                      case 'deleteTranslation':
                        voice.deleteTranslation(e, target);
                      case 'delete':
                        voice.deleteVoice(e);
                    }
                  },
                  itemBuilder: (_) => [
                    if (hasTranslation && voiceSupported)
                      PopupMenuItem(
                        value: 'revoice',
                        child: Text(l.t('voiceRecreate')),
                      ),
                    if (hasOriginal)
                      PopupMenuItem(
                        value: 'retranslate',
                        child: Text(l.t('retranslate')),
                      ),
                    if (hasOriginal)
                      PopupMenuItem(
                        value: 'deleteTranslation',
                        child: Text(l.t('deleteTranslation')),
                      ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(l.t('voiceDelete')),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 8),
        ];

        if (running && job != null) {
          children.addAll([
            LinearProgressIndicator(
              value: job.progress > 0 ? job.progress : null,
            ),
            const SizedBox(height: 6),
            Text(
              job.cancelled ? l.t('voiceCancelling') : voiceStageText(l, job),
              style: textTheme.bodySmall,
            ),
            if (!job.cancelled)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Wrap(
                  spacing: 8,
                  children: [
                    if (voice.queue.length > 1)
                      TextButton(
                        onPressed: () => _openQueue(context),
                        child: Text(l.t('queueEdit')),
                      ),
                    TextButton(
                      onPressed: voice.cancelJob,
                      child: Text(l.t('voiceCancel')),
                    ),
                  ],
                ),
              ),
          ]);
        } else if (queuePos > 0) {
          children.addAll([
            Text(
              l.t('voiceQueued', {'n': queuePos}),
              style: textTheme.bodyMedium,
            ),
            if (voice.waitingForCharger)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(l.t('waitingCharger'), style: textTheme.bodySmall),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (voice.waitingForCharger)
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.play_arrow),
                    label: Text(l.t('startNow')),
                    onPressed: voice.startNow,
                  ),
                TextButton(
                  onPressed: () => voice.dequeue(e),
                  child: Text(l.t('voiceRemoveQueue')),
                ),
                TextButton(
                  onPressed: () => _openQueue(context),
                  child: Text(l.t('queueEdit')),
                ),
              ],
            ),
          ]);
        } else if (done) {
          children.add(
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (hasVoice)
                  FilledButton.icon(
                    icon: const Icon(Icons.play_arrow),
                    label: Text(l.t('voicePlay', {'lang': langName})),
                    onPressed: () =>
                        scope.player.play(voice.voiceEpisode(e, target)),
                  ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.subject),
                  label: Text(l.t('voiceTranscript')),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          TranscriptScreen(episode: e, target: target),
                    ),
                  ),
                ),
              ],
            ),
          );
        } else if (!voice.transcriptionReady && !hasOriginal) {
          children.addAll([
            Text(
              l.t('voiceDisabled', {'lang': langName}),
              style: textTheme.bodySmall,
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SettingsScreen(),
                  ),
                ),
                child: Text(l.t('openSettings')),
              ),
            ),
          ]);
        } else {
          final partlyDone =
              hasOriginal || hasTranslation || voice.hasPartialTranscript(e);
          children.addAll([
            Text(l.t('voiceCreateDesc'), style: textTheme.bodySmall),
            if (!voiceSupported)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(l.t('voiceNoTts'), style: textTheme.bodySmall),
              ),
            if (voice.jobError != null && voice.jobErrorEpisode == e.baseId)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  l.t('voiceFailed', {'error': voice.jobError!}),
                  style: textTheme.bodySmall?.copyWith(color: scheme.error),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.auto_awesome),
                  label: Text(
                    voice.job != null || voice.queue.isNotEmpty
                        ? l.t('voiceQueue')
                        : partlyDone
                        ? l.t('voiceContinue')
                        : l.t(
                            voiceSupported ? 'voiceCreate' : 'voiceCreateText',
                            {'lang': langName},
                          ),
                  ),
                  onPressed: () => voice.enqueue(e, target),
                ),
                if (hasOriginal)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.subject),
                    label: Text(l.t('voiceTranscript')),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            TranscriptScreen(episode: e, target: target),
                      ),
                    ),
                  ),
              ],
            ),
          ]);
        }

        return Card.outlined(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        );
      },
    );
  }
}

/// Full transcript, original or translated. Tapping a paragraph jumps to it
/// in the matching audio.
class TranscriptScreen extends StatefulWidget {
  const TranscriptScreen({
    super.key,
    required this.episode,
    required this.target,
  });
  final Episode episode;
  final String target;

  @override
  State<TranscriptScreen> createState() => _TranscriptScreenState();
}

class _TranscriptScreenState extends State<TranscriptScreen> {
  List<TranscriptParagraph>? _original;
  List<TranscriptParagraph>? _translated;
  bool _showOriginal = false;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final voice = AppScope.of(context).voice;
    () async {
      final o = await voice.transcript(widget.episode, 'fa');
      final t = await voice.transcript(widget.episode, widget.target);
      if (!mounted) return;
      setState(() {
        _original = o;
        _translated = t;
        _showOriginal = t == null;
      });
    }();
  }

  Future<void> _jump(TranscriptParagraph p, bool original) async {
    final scope = AppScope.of(context);
    final e = widget.episode;
    final voice = scope.voice;
    final player = scope.player;
    final useVoice =
        !original && voice.hasVoice(e, widget.target) && p.voiceStartMs != null;
    final target = useVoice ? voice.voiceEpisode(e, widget.target) : e;
    final pos = Duration(milliseconds: useVoice ? p.voiceStartMs! : p.startMs);
    if (player.current?.id != target.id) {
      scope.lib.setPosition(target, pos);
      await player.play(target);
    } else {
      await player.player.seek(pos);
      if (!player.playing) await player.toggle();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = L10n.of(context);
    final lib = AppScope.of(context).lib;
    final list = _showOriginal ? _original : _translated;
    final rtl = _showOriginal || widget.target == 'fa';
    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('voiceTranscript')),
        actions: [
          if (_original != null && _translated != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: false,
                    label: Text(
                      L10n.languageNames[widget.target] ?? widget.target,
                    ),
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text(l.t('transcriptOriginal')),
                  ),
                ],
                selected: {_showOriginal},
                onSelectionChanged: (s) =>
                    setState(() => _showOriginal = s.first),
              ),
            ),
        ],
      ),
      body: list == null
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              top: false,
              child: Directionality(
                textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                child: SelectionArea(
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                    itemCount: list.length,
                    itemBuilder: (context, i) {
                      final p = list[i];
                      return InkWell(
                        onTap: () => _jump(p, _showOriginal),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                formatDuration(
                                  Duration(milliseconds: p.startMs),
                                ),
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary,
                                    ),
                              ),
                              Text(
                                p.text,
                                style: TextStyle(
                                  fontSize: lib.fontSize,
                                  height: 1.7,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
      bottomNavigationBar: const MiniPlayer(),
    );
  }
}
