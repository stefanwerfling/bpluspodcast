# Test transcripts

Real transcripts pulled from a phone, to test translation and read-aloud
without re-running the hour-long Whisper transcription.

| File | Content |
|------|---------|
| `episode-122_fa.md` | Readable Persian transcript of episode 122 |
| `6b22adfe1deddfca6d076a47_fa.json` | The same, in the app's format (`[{s, e, t}]`, ms) |

## Where it belongs in the app

Android: `/data/user/0/com.bpluspodcast.bpluspodcast/files/bplus/transcripts/<episodeBaseId>_fa.json`
(`Library.transcriptFile`, under `getApplicationSupportDirectory()/bplus`).

## Restore onto a device

Only works with a **debug** build installed (`run-as` needs a debuggable app):

```sh
adb push doc/transcript/6b22adfe1deddfca6d076a47_fa.json /data/local/tmp/t.json
adb shell run-as com.bpluspodcast.bpluspodcast \
  cp /data/local/tmp/t.json files/bplus/transcripts/6b22adfe1deddfca6d076a47_fa.json
```

Then restart the app; episode 122 shows "Continue" and only translates + reads aloud.
