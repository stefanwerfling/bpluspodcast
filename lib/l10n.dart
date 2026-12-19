import 'package:flutter/widgets.dart';

/// Minimal map-based localization for English, German and Persian.
/// The app follows the system language unless the user picks one.
class L10n {
  L10n(this.locale);
  final Locale locale;

  static const supported = [Locale('en'), Locale('de'), Locale('fa')];
  static const delegate = _L10nDelegate();

  static L10n of(BuildContext context) =>
      Localizations.of<L10n>(context, L10n) ?? L10n(const Locale('en'));

  String get lang =>
      _strings.containsKey(locale.languageCode) ? locale.languageCode : 'en';

  /// Target language for translating Persian articles.
  String get translationTarget => lang == 'fa' ? 'en' : lang;

  String t(String key, [Map<String, Object> args = const {}]) {
    var s = _strings[lang]![key] ?? _strings['en']![key] ?? key;
    args.forEach((k, v) => s = s.replaceAll('{$k}', '$v'));
    return s;
  }

  static const languageNames = {
    'en': 'English',
    'de': 'Deutsch',
    'fa': 'فارسی',
  };

  static const Map<String, Map<String, String>> _strings = {
    'en': {
      'appTitle': 'BPlus Offline',
      'search': 'Search episodes …',
      'filterAll': 'All',
      'filterDownloaded': 'Downloaded',
      'filterArticle': 'With article',
      'filterUnplayed': 'Unplayed',
      'refresh': 'Refresh',
      'syncEpisodes': 'Loading episode list …',
      'syncArticles': 'Loading articles from bpluspodcast.com …',
      'syncMatching': 'Matching articles ({done}/{total}) …',
      'errorWebsite':
          'Website not reachable – articles stay at their previous state.',
      'errorNoConnection': 'No connection. Please try again later.',
      'errorSync': 'Update failed – showing offline data.',
      'lastSync': 'Last updated: {date}',
      'neverSynced': 'Not updated yet',
      'downloadAll': 'Download all',
      'downloadAllTitle': 'Download all episodes?',
      'downloadAllBody': '{count} episodes, about {size}. Downloads continue one after another and resume after interruptions.',
      'downloadFiltered': 'Download shown episodes',
      'cancelAll': 'Cancel all downloads',
      'pending': '{n} downloads pending',
      'settings': 'Settings',
      'language': 'Language',
      'systemDefault': 'System default',
      'fontSize': 'Text size',
      'storage': 'Storage used: {size}',
      'translationEngine': 'Translation',
      'engineOnline': 'Online (better quality)',
      'engineOnlineDesc': 'Uses Google Translate. Falls back to the on-device model when offline.',
      'engineDevice': 'On device (works offline)',
      'engineDeviceDesc': 'Google ML Kit. Downloads a language model once (~30 MB), then translates without internet.',
      'engineDeviceUnsupported':
          'On-device translation is only available on Android and iOS.',
      'play': 'Play',
      'pause': 'Pause',
      'resume': 'Resume at {time}',
      'download': 'Download',
      'downloading': 'Downloading {pct}%',
      'queued': 'Queued',
      'deleteDownload': 'Delete download',
      'downloaded': 'Available offline',
      'downloadError': 'Download failed – tap to retry',
      'article': 'Article',
      'showNotes': 'Show notes',
      'noText': 'No text available for this episode.',
      'translate': 'Translate',
      'showOriginal': 'Original',
      'translating': 'Translating … {pct}%',
      'translationFailed': 'Translation failed. Check your connection or switch to on-device translation in the settings.',
      'retranslate': 'Translate again',
      'translatedNote': 'Machine translation ({lang})',
      'markPlayed': 'Mark as played',
      'markUnplayed': 'Mark as unplayed',
      'episode': 'Episode {n}',
      'textOnly': 'Text only',
      'speed': 'Speed',
      'playbackError':
          'Playback failed. Download the episode to listen offline.',
      'noEpisodes': 'No episodes yet. Pull down to refresh.',
      'noResults': 'No matching episodes.',
      'cancel': 'Cancel',
      'ok': 'OK',
      'count': '{n} episodes',
      'played': 'Played',
    },
    'de': {
      'appTitle': 'BPlus Offline',
      'search': 'Episoden suchen …',
      'filterAll': 'Alle',
      'filterDownloaded': 'Heruntergeladen',
      'filterArticle': 'Mit Artikel',
      'filterUnplayed': 'Ungehört',
      'refresh': 'Aktualisieren',
      'syncEpisodes': 'Lade Episodenliste …',
      'syncArticles': 'Lade Artikel von bpluspodcast.com …',
      'syncMatching': 'Ordne Artikel zu ({done}/{total}) …',
      'errorWebsite':
          'Website nicht erreichbar – Artikel bleiben auf altem Stand.',
      'errorNoConnection': 'Keine Verbindung. Bitte später erneut versuchen.',
      'errorSync':
          'Aktualisierung fehlgeschlagen – Offline-Stand wird angezeigt.',
      'lastSync': 'Zuletzt aktualisiert: {date}',
      'neverSynced': 'Noch nicht aktualisiert',
      'downloadAll': 'Alle herunterladen',
      'downloadAllTitle': 'Alle Episoden herunterladen?',
      'downloadAllBody': '{count} Episoden, ca. {size}. Die Downloads laufen nacheinander und werden nach Unterbrechungen fortgesetzt.',
      'downloadFiltered': 'Angezeigte Episoden herunterladen',
      'cancelAll': 'Alle Downloads abbrechen',
      'pending': '{n} Downloads ausstehend',
      'settings': 'Einstellungen',
      'language': 'Sprache',
      'systemDefault': 'Systemsprache',
      'fontSize': 'Schriftgröße',
      'storage': 'Belegter Speicher: {size}',
      'translationEngine': 'Übersetzung',
      'engineOnline': 'Online (bessere Qualität)',
      'engineOnlineDesc': 'Nutzt Google Übersetzer. Ohne Internet wird automatisch das Gerätemodell verwendet.',
      'engineDevice': 'Auf dem Gerät (offline)',
      'engineDeviceDesc': 'Google ML Kit. Lädt einmalig ein Sprachmodell (~30 MB), danach Übersetzung ohne Internet.',
      'engineDeviceUnsupported':
          'Übersetzung auf dem Gerät gibt es nur unter Android und iOS.',
      'play': 'Abspielen',
      'pause': 'Pause',
      'resume': 'Fortsetzen bei {time}',
      'download': 'Herunterladen',
      'downloading': 'Lädt {pct} %',
      'queued': 'In Warteschlange',
      'deleteDownload': 'Download löschen',
      'downloaded': 'Offline verfügbar',
      'downloadError': 'Download fehlgeschlagen – tippen zum Wiederholen',
      'article': 'Artikel',
      'showNotes': 'Shownotes',
      'noText': 'Für diese Episode gibt es keinen Text.',
      'translate': 'Übersetzen',
      'showOriginal': 'Original',
      'translating': 'Übersetze … {pct} %',
      'translationFailed': 'Übersetzung fehlgeschlagen. Prüfe die Verbindung oder wähle in den Einstellungen die Übersetzung auf dem Gerät.',
      'retranslate': 'Neu übersetzen',
      'translatedNote': 'Maschinelle Übersetzung ({lang})',
      'markPlayed': 'Als gehört markieren',
      'markUnplayed': 'Als ungehört markieren',
      'episode': 'Episode {n}',
      'textOnly': 'Nur Text',
      'speed': 'Geschwindigkeit',
      'playbackError': 'Wiedergabe fehlgeschlagen. Lade die Episode herunter, um offline zu hören.',
      'noEpisodes': 'Noch keine Episoden. Zum Aktualisieren nach unten ziehen.',
      'noResults': 'Keine passenden Episoden.',
      'cancel': 'Abbrechen',
      'ok': 'OK',
      'count': '{n} Episoden',
      'played': 'Gehört',
    },
    'fa': {
      'appTitle': 'بی‌پلاس آفلاین',
      'search': 'جستجوی اپیزودها …',
      'filterAll': 'همه',
      'filterDownloaded': 'دانلودشده',
      'filterArticle': 'با متن',
      'filterUnplayed': 'شنیده‌نشده',
      'refresh': 'به‌روزرسانی',
      'syncEpisodes': 'در حال دریافت فهرست اپیزودها …',
      'syncArticles': 'در حال دریافت متن‌ها از bpluspodcast.com …',
      'syncMatching': 'تطبیق متن‌ها ({done}/{total}) …',
      'errorWebsite': 'سایت در دسترس نیست – متن‌ها به‌روز نشدند.',
      'errorNoConnection': 'اتصال برقرار نیست. لطفاً بعداً دوباره تلاش کنید.',
      'errorSync': 'به‌روزرسانی ناموفق بود – نسخهٔ آفلاین نمایش داده می‌شود.',
      'lastSync': 'آخرین به‌روزرسانی: {date}',
      'neverSynced': 'هنوز به‌روزرسانی نشده',
      'downloadAll': 'دانلود همه',
      'downloadAllTitle': 'همهٔ اپیزودها دانلود شوند؟',
      'downloadAllBody': '{count} اپیزود، حدود {size}. دانلودها یکی‌یکی انجام می‌شوند و پس از قطعی ادامه پیدا می‌کنند.',
      'downloadFiltered': 'دانلود اپیزودهای نمایش‌داده‌شده',
      'cancelAll': 'لغو همهٔ دانلودها',
      'pending': '{n} دانلود در انتظار',
      'settings': 'تنظیمات',
      'language': 'زبان',
      'systemDefault': 'زبان سیستم',
      'fontSize': 'اندازهٔ متن',
      'storage': 'فضای استفاده‌شده: {size}',
      'translationEngine': 'ترجمه',
      'engineOnline': 'آنلاین (کیفیت بهتر)',
      'engineOnlineDesc': 'از مترجم گوگل استفاده می‌کند. در حالت آفلاین از مدل دستگاه استفاده می‌شود.',
      'engineDevice': 'روی دستگاه (آفلاین)',
      'engineDeviceDesc': 'Google ML Kit. یک بار مدل زبان (~۳۰ مگابایت) دانلود می‌شود، سپس بدون اینترنت ترجمه می‌کند.',
      'engineDeviceUnsupported':
          'ترجمه روی دستگاه فقط در اندروید و iOS در دسترس است.',
      'play': 'پخش',
      'pause': 'توقف',
      'resume': 'ادامه از {time}',
      'download': 'دانلود',
      'downloading': 'در حال دانلود {pct}٪',
      'queued': 'در صف',
      'deleteDownload': 'حذف دانلود',
      'downloaded': 'در دسترس آفلاین',
      'downloadError': 'دانلود ناموفق بود – برای تلاش دوباره بزنید',
      'article': 'متن',
      'showNotes': 'یادداشت‌ها',
      'noText': 'برای این اپیزود متنی وجود ندارد.',
      'translate': 'ترجمه',
      'showOriginal': 'متن اصلی',
      'translating': 'در حال ترجمه … {pct}٪',
      'translationFailed': 'ترجمه ناموفق بود. اتصال را بررسی کنید یا در تنظیمات ترجمه روی دستگاه را انتخاب کنید.',
      'retranslate': 'ترجمهٔ دوباره',
      'translatedNote': 'ترجمهٔ ماشینی ({lang})',
      'markPlayed': 'علامت‌گذاری به‌عنوان شنیده‌شده',
      'markUnplayed': 'علامت‌گذاری به‌عنوان شنیده‌نشده',
      'episode': 'اپیزود {n}',
      'textOnly': 'فقط متن',
      'speed': 'سرعت',
      'playbackError':
          'پخش ناموفق بود. برای شنیدن آفلاین، اپیزود را دانلود کنید.',
      'noEpisodes': 'هنوز اپیزودی نیست. برای به‌روزرسانی به پایین بکشید.',
      'noResults': 'اپیزودی پیدا نشد.',
      'cancel': 'لغو',
      'ok': 'تأیید',
      'count': '{n} اپیزود',
      'played': 'شنیده‌شده',
    },
  };
}

class _L10nDelegate extends LocalizationsDelegate<L10n> {
  const _L10nDelegate();

  @override
  bool isSupported(Locale locale) =>
      L10n.supported.any((l) => l.languageCode == locale.languageCode);

  @override
  Future<L10n> load(Locale locale) async => L10n(locale);

  @override
  bool shouldReload(_L10nDelegate old) => false;
}
