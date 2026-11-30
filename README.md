# dictate

Push-to-talk dictation for GNOME on Wayland. Press a key, speak, press it again: the text is pasted where
your cursor is. By default speech goes to **Whisper Large v3 Turbo on Cloudflare Workers AI** (about 210 free minutes a
day); ElevenLabs Scribe and Soniox are optional engines for mixed Hindi + English. If the cloud fails, the same audio is transcribed locally instead, so nothing is lost.

One Python file, standard library only.

## Why

I used [Handy](https://github.com/cjpais/Handy), a great local dictation app, on a 2012 laptop (i7-3632QM,
no AVX2, no usable GPU). The best local model it could run (NVIDIA Nemotron 0.6B, streaming) kept up only
just, and on the laptop's noisy built-in mic it dropped whole sentences. On the same 39 s recording of a
read-aloud passage:

| Engine | Words captured (of ~130) | Word error rate |
|---|---|---|
| Nemotron 0.6B, local (Handy) | 39 | 71% |
| Whisper Large v3 Turbo, Cloudflare | 131 | 35% |

The rest of the error rate is the microphone (speech only ~18 dB above fan noise, even after noise
suppression). A clip-on mic is the next fix.

Handy's maintainer keeps it local-only on purpose, and running Handy plus a cloud hook would still burn the CPU
on a local transcript nobody uses. Everything else Handy did here was already handled by GNOME (the shortcut),
PipeWire (recording) and ydotool (pasting), so this replaces it with a single Python file.

## How it works

1. A GNOME custom shortcut runs `dictate toggle`.
2. First press: `pw-record` captures 16 kHz mono from the default source. GNOME's top bar shows its
   A small bubble appears at the bottom centre: red dot, live level meter, timer; after you stop it shows
   "Transcribing…" until the text is pasted. GNOME on Wayland doesn't let apps place floating windows, so the
   bubble runs under XWayland as a popup window: it stays on top and never takes keyboard focus.
3. Second press: recording stops, ffmpeg makes a 48 kbps MP3 (~5× smaller than WAV, same transcript in
   tests), and it's sent to Cloudflare. Typical round trip: 3–5 s for 40 s of speech.
4. The text is put on the clipboard and pasted with Shift+Insert via ydotool (the same method Handy uses), then
   your previous clipboard is put back.
5. Every transcript goes to `~/.local/state/dictate/history.jsonl`; the last 20 recordings are kept.

**Fallback:** if Cloudflare errors, times out (30 s) or you're offline, the audio goes through a local model with
Handy's CLI (`handy --transcribe-file`). Handy stays installed but no longer runs in the background.

## Install

Needs: `pw-record` (PipeWire), `ffmpeg`, `wl-clipboard`, `ydotool` with `ydotoold` running, `notify-send`,
and PyGObject with GTK 3 for the bubble (preinstalled on Ubuntu; dictate works without it, just no bubble).
Optional: Handy with a model, for the offline fallback.

1. Create a Cloudflare API token from the **Workers AI** template (My Profile → API Tokens) and save it plus
   your account ID (in the dashboard URL) as exports in `~/.zshrc`:
   ```bash
   read "t?Paste Cloudflare API token: " && echo "export CLOUDFLARE_AI_TOKEN=$t" >> ~/.zshrc && source ~/.zshrc && echo "Saved"
   ```
   ```bash
   read "a?Paste Cloudflare account ID: " && echo "export CLOUDFLARE_ACCOUNT_ID=$a" >> ~/.zshrc && source ~/.zshrc && echo "Saved"
   ```
   dictate reads them from the environment, or from those `export` lines when GNOME starts it without your shell.
2. Run `./install.sh` (Ctrl+Space; another key: `DICTATE_HOTKEY='<Super><Alt>d' ./install.sh`).
   `./install.sh --uninstall` puts the shortcut back on Handy.

## Use

```
dictate toggle        start, or stop and paste (what the shortcut runs)
dictate cancel        stop and throw the recording away
dictate status        recording / idle, current mode
dictate local on|off  on: never send audio to the cloud
dictate position P    bubble at bottom (default), top, bottom-left, bottom-right, top-left or top-right
dictate engine E      cloudflare (default), elevenlabs, soniox or local
dictate lang L        en (default), hi, mixed (Hindi + English as spoken) or auto
dictate last [N]      print the last N transcripts
dictate file F.wav    transcribe a file and print the text (no paste)
```

### Engines

| Engine | Model | Cost | Notes |
|---|---|---|---|
| `cloudflare` (default) | Whisper Large v3 Turbo on Workers AI | free, ~210 min/day | Best for English. With mixed Hindi + English it *translates* the Hindi into English, even with `lang hi`. |
| `elevenlabs` | Scribe v1 | your ElevenLabs plan's credits | Keeps mixed speech as spoken: Hindi in Devanagari, English in Latin, switching mid-sentence. Needs a key with Speech to Text permission in `ELEVENLABS_API_KEY`. |
| `soniox` | stt-async-v6 | $0.10/hour | Built for mixed languages within a sentence (`lang mixed` sends hints en + hi). Needs `SONIOX_API_KEY`. |
| `local` | Nemotron 0.6B via Handy's CLI | free, offline | Slow on old CPUs, English only. |

If the chosen engine fails (missing key, error, timeout), dictate tries Cloudflare, then local, and tells you with a
notification. `dictate local on` forces local regardless of the engine.

Mixed Hindi + English test (same 11 s clip): Whisper turned the Hindi into English guesses; Deepgram Nova-3 on Workers AI
ignored its multilingual setting; ElevenLabs Scribe v1 gave "…हमने बीच में Hindi switch कर रहा हूँ और बाद में मैं English
switch कर रहा हूँ। Let us see how it does it." (Scribe v2 decided it was all English.)

Names and jargon Whisper keeps misspelling: put them in `~/.config/dictate/vocab.txt` (sent as Whisper's
`initial_prompt`).

## Noisy mic? (optional)

`extras/60-noise-suppressed-mic.conf` adds a PipeWire virtual mic with WebRTC noise suppression, a high-pass filter
(cuts fan rumble) and auto gain. On my laptop it doubled speech-over-noise from ~10 dB to ~19 dB.

```bash
mkdir -p ~/.config/pipewire/pipewire.conf.d && cp extras/60-noise-suppressed-mic.conf ~/.config/pipewire/pipewire.conf.d/
```

```bash
systemctl --user restart pipewire pipewire-pulse wireplumber && pactl set-default-source ns_mic
```

## Privacy

In cloud mode your audio goes to Cloudflare (its model pages list zero data retention for Whisper).
`dictate local on` keeps everything on the laptop. The API token in the install step can only run Workers AI
models, nothing else on the account.

## Ideas

- Upload pause-separated chunks while you're still speaking, so long dictations finish faster.
- Optional cleanup pass with a small LLM on Workers AI (paragraphs, "scratch that").

MIT licence.
