import 'dart:io';
import 'dart:typed_data';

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

  test('WAV slices keep the format and cover the requested range', () async {
    final dir = await Directory.systemTemp.createTemp('wav_test');
    try {
      // 3 s of 16 kHz mono 16-bit PCM with an extra LIST chunk before data.
      const samples = 48000;
      final pcm = Uint8List(samples * 2);
      for (var i = 0; i < samples; i++) {
        pcm[i * 2] = i & 0xff;
        pcm[i * 2 + 1] = (i >> 8) & 0xff;
      }
      final fmt = ByteData(16)
        ..setUint16(0, 1, Endian.little)
        ..setUint16(2, 1, Endian.little)
        ..setUint32(4, 16000, Endian.little)
        ..setUint32(8, 32000, Endian.little)
        ..setUint16(12, 2, Endian.little)
        ..setUint16(14, 16, Endian.little);
      Uint8List u32(int v) =>
          (ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List();
      final b = BytesBuilder()
        ..add('RIFF'.codeUnits)
        ..add(u32(4 + 8 + 4 + 8 + 16 + 8 + pcm.length))
        ..add('WAVE'.codeUnits)
        ..add('LIST'.codeUnits)
        ..add(u32(4))
        ..add('INFO'.codeUnits)
        ..add('fmt '.codeUnits)
        ..add(u32(16))
        ..add(fmt.buffer.asUint8List())
        ..add('data'.codeUnits)
        ..add(u32(pcm.length))
        ..add(pcm);
      final src = File('${dir.path}/a.wav')..writeAsBytesSync(b.takeBytes());

      final info = (await readWavInfo(src))!;
      expect(info.durationMs, 3000);

      final out = File('${dir.path}/b.wav');
      await writeWavSlice(src, info, 1000, 2500, out);
      final slice = (await readWavInfo(out))!;
      expect(slice.durationMs, 1500);
      final bytes = out.readAsBytesSync();
      final first = bytes[slice.dataOffset] | bytes[slice.dataOffset + 1] << 8;
      expect(first, 16000 & 0xffff); // sample index 16000 = 1.0 s
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
