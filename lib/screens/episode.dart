import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';

import '../categories.dart';
import '../design.dart';
import '../l10n.dart';
import '../models.dart';
import '../translator.dart';
import '../widgets.dart';
import 'voice_panel.dart';

class EpisodeScreen extends StatefulWidget {
  const EpisodeScreen({super.key, required this.episodeId});
  final String episodeId;

  @override
  State<EpisodeScreen> createState() => _EpisodeScreenState();
}

class _EpisodeScreenState extends State<EpisodeScreen> {
  bool _showNotes = false;

  // Translation state
  String? _target;
  List<TextBlock>? _translation;
  bool _showTranslation = false;
  double? _translating;
  bool _translationFailed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final target = L10n.of(context).translationTarget;
    if (target != _target) {
      _target = target;
      _translation = null;
      _showTranslation = false;
      final e = AppScope.of(context).lib.byId(widget.episodeId);
      if (e != null) {
        AppScope.of(context).translator.cached(e, target).then((t) {
          if (mounted && t != null) setState(() => _translation = t);
        });
      }
    }
  }

  Future<void> _translate(Episode e, {bool force = false}) async {
    final translator = AppScope.of(context).translator;
    final target = _target!;
    if (_translation != null && !force) {
      setState(() => _showTranslation = !_showTranslation);
      return;
    }
    if (force) await translator.deleteCached(e, target);
    setState(() {
      _translating = 0;
      _translationFailed = false;
    });
    try {
      final result = await translator.translate(
        e,
        target,
        onProgress: (p) {
          if (mounted) setState(() => _translating = p);
        },
      );
      if (!mounted) return;
      setState(() {
        _translation = result;
        _showTranslation = true;
      });
    } catch (err) {
      debugPrint('Translation failed: $err');
      if (mounted) setState(() => _translationFailed = true);
    } finally {
      if (mounted) setState(() => _translating = null);
    }
  }

  Future<void> _deleteTranslation(Episode e) async {
    await AppScope.of(context).translator.deleteCached(e, _target!);
    if (!mounted) return;
    setState(() {
      _translation = null;
      _showTranslation = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final l = L10n.of(context);
    return ListenableBuilder(
      listenable: scope.all,
      builder: (context, _) {
        final lib = scope.lib;
        final e = lib.byId(widget.episodeId);
        if (e == null) return Scaffold(appBar: AppBar());
        final played = lib.finished.contains(e.id);
        final textTheme = Theme.of(context).textTheme;
        final pos = lib.position(e);
        final isCurrent = scope.player.current?.id == e.id;
        final hasText = e.hasArticle || e.notesHtml.isNotEmpty;

        final cat = categoryOf(e);
        final book = bookFor(e);
        final number = bookNumber(e) ?? e.number;
        return Scaffold(
          extendBodyBehindAppBar: true,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            foregroundColor: Colors.white,
            actions: [
              IconButton(
                tooltip: l.t('fontSize'),
                icon: const Icon(Icons.text_decrease),
                onPressed: lib.fontSize > 13
                    ? () => lib.setFontSize(lib.fontSize - 1)
                    : null,
              ),
              IconButton(
                tooltip: l.t('fontSize'),
                icon: const Icon(Icons.text_increase),
                onPressed: lib.fontSize < 32
                    ? () => lib.setFontSize(lib.fontSize + 1)
                    : null,
              ),
              if (e.hasAudio)
                IconButton(
                  tooltip: played ? l.t('markUnplayed') : l.t('markPlayed'),
                  icon: Icon(
                    played ? Icons.check_circle : Icons.check_circle_outline,
                  ),
                  onPressed: () => lib.setFinished(e, !played),
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              CategoryArt(
                category: cat,
                iconSize: 240,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 56, 20, 28),
                    child: Column(
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(22),
                            boxShadow: const [
                              BoxShadow(
                                color: Colors.black45,
                                blurRadius: 24,
                                offset: Offset(0, 10),
                              ),
                            ],
                          ),
                          child: Cover(e, size: 180, radius: 22),
                        ),
                        const SizedBox(height: 18),
                        if (book != null) ...[
                          Text(
                            book.title,
                            textAlign: TextAlign.center,
                            textDirection: TextDirection.ltr,
                            style: textTheme.titleLarge?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            book.author,
                            textAlign: TextAlign.center,
                            textDirection: TextDirection.ltr,
                            style: textTheme.bodyMedium?.copyWith(
                              color: Colors.white70,
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        Text(
                          e.title,
                          textAlign: TextAlign.center,
                          textDirection: TextDirection.rtl,
                          style:
                              (book == null
                                      ? textTheme.titleLarge
                                      : textTheme.titleMedium)
                                  ?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    height: 1.5,
                                  ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (!e.isBlog) _Pill(l.t(cat.nameKey), cat.icon),
                            if (number != null)
                              _Pill(l.t('episode', {'n': number}), null),
                            _Pill(formatDate(e.published), null),
                            if (e.durationSec > 0)
                              _Pill(
                                formatDuration(
                                  Duration(seconds: e.durationSec),
                                ),
                                Icons.schedule,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (e.subtitle.isNotEmpty && e.subtitle != e.title)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Text(
                          e.subtitle,
                          textDirection: TextDirection.rtl,
                          style: textTheme.bodyMedium?.copyWith(height: 1.7),
                        ),
                      ),
                    const SizedBox(height: 16),
                    if (e.hasAudio)
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: cat.colors.first,
                                foregroundColor: Colors.white,
                              ),
                              icon: Icon(
                                isCurrent && scope.player.playing
                                    ? Icons.pause
                                    : Icons.play_arrow,
                              ),
                              label: Text(
                                isCurrent && scope.player.playing
                                    ? l.t('pause')
                                    : (pos > Duration.zero && !played
                                          ? l.t('resume', {
                                              'time': formatDuration(pos),
                                            })
                                          : l.t('play')),
                              ),
                              onPressed: () => isCurrent
                                  ? scope.player.toggle()
                                  : scope.player.play(e),
                            ),
                          ),
                          const SizedBox(width: 8),
                          DownloadButton(e),
                        ],
                      ),
                    if (isCurrent && scope.player.error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          l.t('playbackError'),
                          style: textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    if (lib.isDownloaded(e))
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          l.t('downloaded'),
                          style: textTheme.bodySmall,
                        ),
                      ),
                    if (e.hasAudio) ...[
                      const SizedBox(height: 16),
                      VoicePanel(episode: e, target: _target!),
                    ],
                    const SizedBox(height: 16),
                    if (hasText) _textToolbar(e, l),
                    const SizedBox(height: 8),
                    if (_translating != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            LinearProgressIndicator(
                              value: _translating! > 0 ? _translating : null,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              l.t('translating', {
                                'pct': (_translating! * 100).round(),
                              }),
                              style: textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    if (_translationFailed)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          l.t('translationFailed'),
                          style: textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    if (!hasText)
                      Text(l.t('noText'))
                    else if (_showTranslation && _translation != null)
                      _TranslatedText(
                        blocks: _translation!,
                        fontSize: lib.fontSize,
                        target: _target!,
                      )
                    else
                      _OriginalText(
                        html: (_showNotes || !e.hasArticle)
                            ? e.notesHtml
                            : e.articleHtml!,
                        fontSize: lib.fontSize,
                      ),
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: const MiniPlayer(),
        );
      },
    );
  }

  Widget _textToolbar(Episode e, L10n l) {
    final showingTranslation = _showTranslation && _translation != null;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (e.hasArticle && e.notesHtml.isNotEmpty && !showingTranslation)
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text(l.t('article'))),
              ButtonSegment(value: true, label: Text(l.t('showNotes'))),
            ],
            selected: {_showNotes},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _showNotes = s.first),
          ),
        FilledButton.tonalIcon(
          icon: Icon(
            showingTranslation ? Icons.translate_outlined : Icons.translate,
          ),
          label: Text(
            showingTranslation
                ? l.t('showOriginal')
                : '${l.t('translate')} → ${L10n.languageNames[_target]}',
          ),
          onPressed: _translating != null ? null : () => _translate(e),
        ),
        if (showingTranslation)
          IconButton(
            tooltip: l.t('retranslate'),
            icon: const Icon(Icons.refresh),
            onPressed: _translating != null
                ? null
                : () => _translate(e, force: true),
          ),
        if (showingTranslation)
          IconButton(
            tooltip: l.t('deleteTranslation'),
            icon: const Icon(Icons.delete_outline),
            onPressed: _translating != null
                ? null
                : () => _deleteTranslation(e),
          ),
      ],
    );
  }
}

class _OriginalText extends StatelessWidget {
  const _OriginalText({required this.html, required this.fontSize});
  final String html;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: SelectionArea(
        child: HtmlWidget(
          html,
          textStyle: TextStyle(fontSize: fontSize, height: 1.8),
        ),
      ),
    );
  }
}

class _TranslatedText extends StatelessWidget {
  const _TranslatedText({
    required this.blocks,
    required this.fontSize,
    required this.target,
  });
  final List<TextBlock> blocks;
  final double fontSize;
  final String target;

  @override
  Widget build(BuildContext context) {
    final l = L10n.of(context);
    final textTheme = Theme.of(context).textTheme;
    final base = TextStyle(fontSize: fontSize, height: 1.6);
    return Directionality(
      textDirection: target == 'fa' ? TextDirection.rtl : TextDirection.ltr,
      child: SelectionArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.t('translatedNote', {
                'lang': L10n.languageNames[target] ?? target,
              }),
              style: textTheme.labelSmall,
            ),
            const SizedBox(height: 8),
            for (final b in blocks)
              Padding(
                padding: EdgeInsets.only(
                  bottom: b.isHeading ? 8 : 12,
                  top: b.isHeading ? 8 : 0,
                ),
                child: Text(
                  b.tag == 'li' ? '•  ${b.text}' : b.text,
                  style: b.isHeading
                      ? base.copyWith(
                          fontSize: fontSize * (b.tag == 'h1' ? 1.3 : 1.12),
                          fontWeight: FontWeight.w700,
                        )
                      : base,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.label, this.icon);
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: Colors.white),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: Colors.white, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
