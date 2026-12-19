# Roadmap

## Ideas (parked)

### Batch transcription on a free cloud GPU
On-device transcription with whisper.cpp takes roughly 2.5–3 hours per
79-minute episode on a 2018 laptop CPU (i7-8705G, measured 2026-12-19).
For the backlog of ~300 episodes:

- Kaggle notebook (free tier, ~30 GPU hours/week, phone-verified account)
  running `givia/whisper-large-v3-turbo-persian` – a few minutes per episode.
- Output in the app's transcript JSON format (`TranscriptParagraph`:
  `s`/`e` in ms, `t` text) and an import function in the app.
- Translation and read-aloud audio stay on the phone.
- Transcripts stay private – the podcast content is copyrighted.
