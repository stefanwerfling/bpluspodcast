import 'package:bpluspodcast/voice.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('groups whisper segments into paragraphs', () {
    final long = 'ا' * 460;
    final paragraphs = segmentsToParagraphs([
      (startMs: 0, endMs: 2000, text: ' سلام.'),
      (startMs: 2000, endMs: 4000, text: '[موسیقی]'),
      (startMs: 4000, endMs: 9000, text: '$long.'),
      (startMs: 9000, endMs: 12000, text: 'بعدی'),
      // pause > 2.5 s closes the paragraph
      (startMs: 16000, endMs: 18000, text: 'آخر'),
    ]);
    expect(paragraphs.map((p) => p.startMs), [0, 9000, 16000]);
    expect(paragraphs.first.text, startsWith('سلام. ا'));
    expect(paragraphs.first.endMs, 9000);
    expect(paragraphs[1].text, 'بعدی');
  });

  test('transcript paragraphs survive JSON round trip', () {
    final p = TranscriptParagraph(1, 2, 'متن', voiceStartMs: 3);
    final back = TranscriptParagraph.fromJson(p.toJson());
    expect(
      [back.startMs, back.endMs, back.text, back.voiceStartMs],
      [1, 2, 'متن', 3],
    );
  });

  test('speech models are pinned with checksums', () {
    for (final m in speechModels) {
      expect(m.url, contains('/resolve/'));
      expect(m.url, isNot(contains('/main/')));
      expect(m.sha256, hasLength(64));
    }
  });
}
