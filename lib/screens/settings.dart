import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../l10n.dart';
import '../models.dart';
import '../translator.dart';
import 'queue.dart';
import '../voice.dart';
import '../widgets.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Future<int>? _usage;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _usage ??= AppScope.of(context).lib.usedBytes();
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final lib = scope.lib;
    final l = L10n.of(context);
    final header = Theme.of(context).textTheme.titleSmall
        ?.copyWith(color: Theme.of(context).colorScheme.primary);
    Widget section(String key) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(l.t(key), style: header),
    );
    return ListenableBuilder(
      listenable: Listenable.merge([lib, scope.voice]),
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: Text(l.t('settings'))),
        body: SafeArea(
          top: false,
          child: ListView(
            children: [
              section('language'),
              RadioGroup<String>(
                groupValue: lib.language,
                onChanged: (v) => lib.setLanguage(v ?? 'system'),
                child: Column(
                  children: [
                    RadioListTile(
                      value: 'system',
                      title: Text(l.t('systemDefault')),
                    ),
                    for (final entry in L10n.languageNames.entries)
                      RadioListTile(value: entry.key, title: Text(entry.value)),
                  ],
                ),
              ),
              const Divider(),
              section('transcription'),
              const _TranscriptionSettings(),
              if (voiceSupported) ...[
                const Divider(),
                section('ttsSection'),
                const _TtsSettings(),
              ],
              const Divider(),
              section('translationEngine'),
              RadioGroup<String>(
                groupValue: deviceTranslationSupported
                    ? lib.translationEngine
                    : 'online',
                onChanged: (v) => lib.setTranslationEngine(v ?? 'online'),
                child: Column(
                  children: [
                    RadioListTile(
                      value: 'online',
                      title: Text(l.t('engineOnline')),
                      subtitle: Text(l.t('engineOnlineDesc')),
                    ),
                    RadioListTile(
                      value: 'device',
                      enabled: deviceTranslationSupported,
                      title: Text(l.t('engineDevice')),
                      subtitle: Text(
                        deviceTranslationSupported
                            ? l.t('engineDeviceDesc')
                            : l.t('engineDeviceUnsupported'),
                      ),
                    ),
                  ],
                ),
              ),
              const _TranslationCacheTile(),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                child: Text(
                  '${l.t('fontSize')}: ${lib.fontSize.round()}',
                  style: header,
                ),
              ),
              Slider(
                value: lib.fontSize,
                min: 13,
                max: 32,
                divisions: 19,
                onChanged: lib.setFontSize,
              ),
              const Divider(),
              FutureBuilder<int>(
                future: _usage,
                builder: (context, snap) => ListTile(
                  leading: const Icon(Icons.storage),
                  title: Text(
                    l.t('storage', {
                      'size': snap.hasData ? formatBytes(snap.data!) : '…',
                    }),
                  ),
                  subtitle: Text('${lib.downloaded.length} × MP3'),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

/// Speech-model download (opt-in) and the switch that enables transcription.
class _TranscriptionSettings extends StatelessWidget {
  const _TranscriptionSettings();

  @override
  // const widget: listen here, or parent rebuilds skip it.
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([scope.lib, scope.voice]),
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final scope = AppScope.of(context);
    final lib = scope.lib;
    final voice = scope.voice;
    final l = L10n.of(context);
    final textTheme = Theme.of(context).textTheme;
    final anyReady = speechModels.any(voice.isModelReady);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(l.t('transcriptionDesc'), style: textTheme.bodySmall),
        ),
        for (final m in speechModels) _ModelTile(m),
        SwitchListTile(
          title: Text(l.t('enableTranscription')),
          subtitle: anyReady ? null : Text(l.t('enableNeedsModel')),
          value:
              lib.transcriptionEnabled &&
              voice.isModelReady(voice.selectedModel),
          onChanged: anyReady
              ? (v) {
                  if (v && !voice.isModelReady(voice.selectedModel)) {
                    lib.setSpeechModel(
                      speechModels.firstWhere(voice.isModelReady).id,
                    );
                  }
                  lib.setTranscriptionEnabled(v);
                  voice.resume();
                }
              : null,
        ),
        if (gpuSupported)
          SwitchListTile(
            title: Text(l.t('useGpu')),
            subtitle: Text(
              voice.gpuCrashed ? l.t('gpuCrashed') : l.t('useGpuDesc'),
            ),
            value: lib.useGpu,
            onChanged: lib.setUseGpu,
          ),
        if (Platform.isAndroid || Platform.isIOS)
          SwitchListTile(
            title: Text(l.t('onlyCharging')),
            subtitle: Text(l.t('onlyChargingDesc')),
            value: lib.voiceOnlyCharging,
            onChanged: (v) {
              lib.setVoiceOnlyCharging(v);
              voice.resume();
            },
          ),
        if (voice.queue.isNotEmpty)
          ListTile(
            leading: const Icon(Icons.queue_music),
            title: Text(l.t('queueCount', {'n': voice.queue.length})),
            subtitle: voice.waitingForCharger
                ? Text(l.t('waitingCharger'))
                : null,
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const QueueScreen()),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
          child: Text(
            '${l.t('wifiHint')}  ${l.t('modelCredit')}',
            style: textTheme.labelSmall,
          ),
        ),
      ],
    );
  }
}

class _ModelTile extends StatelessWidget {
  const _ModelTile(this.m);
  final SpeechModel m;

  @override
  // const widget: listen here, or parent rebuilds skip it.
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([scope.lib, scope.voice]),
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final scope = AppScope.of(context);
    final voice = scope.voice;
    final lib = scope.lib;
    final l = L10n.of(context);
    final ready = voice.isModelReady(m);
    final downloading = voice.modelDownloadingId == m.id;
    final partial = voice.partialBytes(m);
    final selected = lib.speechModelId == m.id;

    Widget trailing;
    if (downloading) {
      trailing = TextButton(
        onPressed: voice.verifying ? null : voice.cancelModelDownload,
        child: Text(l.t('modelCancel')),
      );
    } else if (ready) {
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!selected)
            TextButton(
              onPressed: () => lib.setSpeechModel(m.id),
              child: Text(l.t('modelUse')),
            ),
          IconButton(
            tooltip: l.t('modelDelete'),
            icon: const Icon(Icons.delete_outline),
            onPressed: () => voice.deleteModel(m),
          ),
        ],
      );
    } else {
      trailing = FilledButton.tonalIcon(
        icon: const Icon(Icons.download),
        label: Text(
          partial > 0
              ? l.t('modelResume', {'size': formatBytes(partial)})
              : l.t('modelDownload'),
        ),
        onPressed: voice.modelDownloadingId == null
            ? () => voice.downloadModel(m)
            : null,
      );
    }

    String? subtitle;
    if (downloading) {
      subtitle = voice.verifying
          ? l.t('modelVerifying')
          : '${((voice.modelProgress ?? 0) * 100).toStringAsFixed(1)} % · '
                '${formatBytes(((voice.modelProgress ?? 0) * m.size).round())} / ${formatBytes(m.size)}';
    } else if (ready && selected) {
      subtitle = l.t('modelInUse');
    } else if (voice.modelError != null && !ready) {
      subtitle = '${l.t('modelFailed')} (${voice.modelError})';
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          leading: Icon(
            ready ? Icons.check_circle : Icons.record_voice_over_outlined,
            color: ready ? Theme.of(context).colorScheme.primary : null,
          ),
          title: Text(l.t(m.labelKey)),
          subtitle: subtitle == null ? null : Text(subtitle),
          trailing: trailing,
        ),
        if (downloading)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: LinearProgressIndicator(
              value: voice.verifying ? null : voice.modelProgress,
            ),
          ),
      ],
    );
  }
}

/// Voice and speed of the Android text-to-speech engine.
class _TtsSettings extends StatefulWidget {
  const _TtsSettings();

  @override
  State<_TtsSettings> createState() => _TtsSettingsState();
}

class _TtsSettingsState extends State<_TtsSettings> {
  final _tts = FlutterTts();
  List<Map<String, String>> _voices = [];
  String? _locale;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final target = L10n.of(context).translationTarget;
    final locale = target == 'de' ? 'de' : 'en';
    if (locale != _locale) {
      _locale = locale;
      _loadVoices(locale);
    }
  }

  Future<void> _loadVoices(String lang) async {
    try {
      final raw = await _tts.getVoices as List<dynamic>? ?? const [];
      final voices =
          [
              for (final v in raw)
                if (v is Map)
                  {
                    'name': '${v['name']}',
                    'locale': '${v['locale']}',
                    'quality': '${v['quality'] ?? ''}',
                    'network': '${v['network_required'] ?? ''}',
                  },
            ].where((v) => v['locale']!.toLowerCase().startsWith(lang)).toList()
            // Offline voices first; network voices don't work without internet.
            ..sort((a, b) => a['network']!.compareTo(b['network']!));
      if (mounted) setState(() => _voices = voices);
    } catch (_) {}
  }

  Future<void> _sample() async {
    final lib = AppScope.of(context).lib;
    final l = L10n.of(context);
    await _tts.setLanguage(_locale == 'de' ? 'de-DE' : 'en-US');
    final v = _voices.where((v) => v['name'] == lib.ttsVoice).firstOrNull;
    if (v != null) {
      await _tts.setVoice({'name': v['name']!, 'locale': v['locale']!});
    }
    await _tts.setSpeechRate(lib.ttsRate);
    final sample = _locale == 'de'
        ? 'Hallo! So klingt die Vorlesestimme.'
        : l.t('ttsSample');
    await _tts.speak(sample);
  }

  @override
  void dispose() {
    _tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lib = AppScope.of(context).lib;
    final l = L10n.of(context);
    final known = _voices.any((v) => v['name'] == lib.ttsVoice);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: DropdownButtonFormField<String>(
            initialValue: known ? lib.ttsVoice : '',
            isExpanded: true,
            decoration: InputDecoration(labelText: l.t('ttsVoice')),
            items: [
              DropdownMenuItem(value: '', child: Text(l.t('ttsDefault'))),
              for (final v in _voices)
                DropdownMenuItem(
                  value: v['name'],
                  child: Text(
                    '${v['name']}${v['network'] == 'true' ? ' ☁' : ''}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (v) => lib.setTtsVoice(v ?? ''),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Text(
            '${l.t('ttsRate')}: ${(lib.ttsRate * 2).toStringAsFixed(2)}×',
          ),
        ),
        Slider(
          value: lib.ttsRate,
          min: 0.3,
          max: 0.8,
          divisions: 10,
          onChanged: lib.setTtsRate,
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: OutlinedButton.icon(
              icon: const Icon(Icons.volume_up),
              label: Text(l.t('ttsTest')),
              onPressed: _sample,
            ),
          ),
        ),
      ],
    );
  }
}

class _TranslationCacheTile extends StatefulWidget {
  const _TranslationCacheTile();

  @override
  State<_TranslationCacheTile> createState() => _TranslationCacheTileState();
}

class _TranslationCacheTileState extends State<_TranslationCacheTile> {
  Future<int>? _size;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _size ??= AppScope.of(context).translator.cacheSize();
  }

  Future<void> _clear() async {
    final scope = AppScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final text = L10n.of(context).t('translationCacheCleared');
    await scope.translator.clearAll();
    scope.lib.touch();
    if (!mounted) return;
    setState(() => _size = scope.translator.cacheSize());
    messenger.showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final l = L10n.of(context);
    return FutureBuilder<int>(
      future: _size,
      builder: (context, snap) => ListTile(
        leading: const Icon(Icons.delete_sweep_outlined),
        title: Text(l.t('clearTranslationCache')),
        subtitle: Text(
          l.t('clearTranslationCacheDesc', {
            'size': snap.hasData ? formatBytes(snap.data!) : '…',
          }),
        ),
        enabled: (snap.data ?? 0) > 0,
        onTap: _clear,
      ),
    );
  }
}
