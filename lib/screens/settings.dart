import 'package:flutter/material.dart';

import '../l10n.dart';
import '../models.dart';
import '../translator.dart';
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
    final lib = AppScope.of(context).lib;
    final l = L10n.of(context);
    final header = Theme.of(context).textTheme.titleSmall
        ?.copyWith(color: Theme.of(context).colorScheme.primary);
    return ListenableBuilder(
      listenable: lib,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: Text(l.t('settings'))),
        body: SafeArea(
          top: false,
          child: ListView(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Text(l.t('language'), style: header),
              ),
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
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Text(l.t('translationEngine'), style: header),
              ),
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
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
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
            ],
          ),
        ),
      ),
    );
  }
}
