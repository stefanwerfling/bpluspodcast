import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';

import 'downloads.dart';
import 'l10n.dart';
import 'library.dart';
import 'player.dart';
import 'screens/home.dart';
import 'translator.dart';
import 'voice.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (Platform.isLinux || Platform.isWindows) {
    JustAudioMediaKit.ensureInitialized();
  }
  if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) {
    // Background playback with notification / lock screen controls.
    await JustAudioBackground.init(
      androidNotificationChannelId: 'com.bpluspodcast.bpluspodcast.audio',
      androidNotificationChannelName: 'Playback',
      androidNotificationOngoing: true,
      fastForwardInterval: const Duration(seconds: 30),
      rewindInterval: const Duration(seconds: 15),
    );
  }

  final lib = Library();
  await lib.init();
  final downloader = Downloader(lib);
  final player = PlayerController(lib);
  final translator = ArticleTranslator(lib);
  final voice = VoiceService(lib, downloader, translator);
  VoiceService.initForegroundTask();
  await voice.init();

  runApp(
    AppScope(
      lib: lib,
      downloader: downloader,
      player: player,
      translator: translator,
      voice: voice,
      child: const BPlusApp(),
    ),
  );

  // Offline first: show cached data immediately, refresh in the background.
  lib.sync();
}

class BPlusApp extends StatelessWidget {
  const BPlusApp({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = AppScope.of(context).lib;
    return ListenableBuilder(
      listenable: lib,
      builder: (context, _) {
        ThemeData theme(Brightness b) => ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF2E6B5E),
            brightness: b,
          ),
          useMaterial3: true,
        );
        return MaterialApp(
          onGenerateTitle: (ctx) => L10n.of(ctx).t('appTitle'),
          debugShowCheckedModeBanner: false,
          theme: theme(Brightness.light),
          darkTheme: theme(Brightness.dark),
          // null = follow the system language (falls back to English).
          locale: lib.language == 'system' ? null : Locale(lib.language),
          supportedLocales: L10n.supported,
          localizationsDelegates: const [
            L10n.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          // Lets the background-job notification use the current language.
          builder: (ctx, child) {
            final l = L10n.of(ctx);
            final voice = AppScope.of(context).voice;
            voice.notificationText = (j) => voiceStageText(l, j);
            voice.waitingText = () => l.t('waitingCharger');
            return child!;
          },
          home: const HomeScreen(),
        );
      },
    );
  }
}
