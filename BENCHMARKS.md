# Measurements

Every number in the README and in the launch film comes from here.

**One Mac, one day:** MacBook Pro 14-inch (M4 Pro, 24 GB), macOS 27.0.1, 31 December 2026. Your Mac will differ, and so will the numbers.

1. [Battery](#1-battery)
2. [Memory](#2-memory)
3. [Processor](#3-processor)
4. [Speed](#4-speed)
5. [Accuracy](#5-accuracy)
6. [Room noise](#6-room-noise)
7. [Disk](#7-disk)
8. [What to keep in mind when comparing with Apple](#8-what-to-keep-in-mind-when-comparing-with-apple)
9. [Not tested](#9-not-tested)

## 1. Battery

### 1.1 Energy for 10 seconds of speech

| Engine | Energy | Rounds |
|---|---|---|
| **Parakeet v3, which Spokey uses** | **0.51 J** (±0.02) | 5 |
| Apple's newer engine, `SpeechTranscriber` | 1.45 J | 1 |
| GigaAM v4, on one processor core | 1.59 J | 1 |
| Apple's dictation engine, `DictationTranscriber` | 5.30 J (±0.46) | 5 |

This is the power drawn by the whole Mac (sensor `PSTR`, read ten times a second) while an engine converts recorded speech, minus the power of the idle Mac just before and after. ± is the standard error. The microphone and the label on the screen are not included. One round is not much, so read those two rows as rough.

### 1.2 A day of dictating

The example is 100 dictations of 10 seconds each, which is about 17 minutes of talking.

| | Energy a day | Share of the battery |
|---|---|---|
| Turning the speech into text | 51 J | |
| Loading the model 100 times, 0.15 J each | 15 J | |
| Waiting in the background for 24 hours | 3.3 J | 0.0013% |
| **Spokey in total** | **69 J** | **0.03%** |
| Apple's dictation engine, speech only | 530 J | 0.2% |

A full battery held 67 Wh on this Mac (72.4 Wh when new, now at 93%). The whole day of Spokey equals about 8 seconds of normal use at 9 W, or a tenth of one charge cycle in a year.

## 2. Memory

| | Spokey | Apple's dictation engine |
|---|---|---|
| Waiting in the background | 40 to 60 MB | 14 MB |
| While you talk, and for one minute after | about 520 MB | about 150 MB |

Spokey needs more memory than Apple's engine while it works. That is why it loads the speech model when you press the key and drops it after a minute without use.

The background figure comes from the app in daily use, and from a test with 60 dictations in a row, dropping the model after each one. It moved between 40 and 60 MB and did not keep growing.

## 3. Processor

| | Processor time |
|---|---|
| Spokey, waiting | 0.01 s in 45 s |
| Spokey, 10 seconds of speech | 0.05 s |
| Apple's newer engine, 10 seconds of speech | 0.16 s |
| Apple's dictation engine, 10 seconds of speech | 0.49 s |

Parakeet runs on the Neural Engine, so the processor has little to do.

## 4. Speed

| | Time |
|---|---|
| From letting go to the finished text | about 0.2 s |
| – waiting for the last sound to arrive | about 0.12 s |
| – turning the speech into text | 0.08 s (middle value of 32 real dictations, 0.05 to 0.15 s) |
| From pressing the key to an open microphone | under 0.05 s |
| Loading the model, while you already talk | 0.11 to 0.17 s |
| Very first start, when macOS prepares the model | about 14 s |

The 32 dictations were 1 to 19 seconds long. For the same 20 recordings, the wait after the end of speech was 0.05 s for Parakeet, 0.13 s for Apple's newer engine and 0.40 s for Apple's dictation engine (middle values, engine only).

## 5. Accuracy

Share of words that came out wrong, were left out or were added. Lower is better. Measured with the speech engines alone, without the limit from section 6.

| Engine | Read aloud | Conversation, 19 accents |
|---|---|---|
| **Parakeet v3, which Spokey uses** | **3.6%** (2.5 to 4.9) | **13.5%** (9.5 to 18.3) |
| Apple's newer engine, `SpeechTranscriber` | 3.7% (2.7 to 4.7) | 14.0% (10.5 to 18.1) |
| GigaAM v4 | 3.5% (2.4 to 4.8) | 14.1% (11.1 to 17.8) |
| TinyASR, English-Russian-Ukrainian model | 9.8% (7.8 to 12.1) | 20.2% (16.9 to 24.0) |
| Whisper tiny.en | 11.4% (9.2 to 13.8) | 24.4% (20.2 to 29.0) |
| Apple's dictation engine, `DictationTranscriber` | 15.2% (12.7 to 17.8) | 24.0% (19.5 to 29.1) |

- **Read aloud:** 100 random clips of 3 to 20 seconds from [LibriSpeech](https://www.openslr.org/12) `test-other`, 1,852 words.
- **Conversation:** 65 random clips of 3 to 20 seconds from the [EdAcc](https://groups.inf.ed.ac.uk/edacc/) test set, at most 5 per accent, 1,464 words. For 3 of them the accent is not known. Clips marked with overlapping speech or laughter were left out.
- Each clip got 0.6 s of near silence before and 1.0 s after it, as when you hold a key. Numbers and spellings were evened out with the Whisper text normaliser before counting.
- The range in brackets is a 95% interval from resampling the clips. Where two ranges overlap a lot, as with the first three rows, the test cannot tell the engines apart.
- All clips are English. The other 24 languages were not measured here. [NVIDIA publishes figures for them](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3).

## 6. Room noise

Given pure noise, speech models sometimes invent a word such as "Yeah." Spokey drops text the model is unsure about. On recordings that were not used to set the limit:

| | Without the limit | With it |
|---|---|---|
| Everyday sounds ([ESC-50](https://github.com/karolpiczak/ESC-50)) that produced text | 6 of 110 | 3 of 110 |
| Real speech clips that were dropped | 0 of 150 | 14 of 150 |

Nearly all of those 14 clips had come out wrong anyway.

## 7. Disk

| | Size |
|---|---|
| The app | 7 MB |
| The speech model, downloaded once | 461 MB |

## 8. What to keep in mind when comparing with Apple

- Apple's engines were tested through the interface Apple gives to developers, not through the Dictation built into macOS.
- Apple says that Dictation in macOS 27 uses an extra on-device model for English on some Macs. `DictationTranscriber` may not include it. The Dictation you know could be more accurate than the figures here, and could need more energy.
- Apple's newer engine, `SpeechTranscriber`, is about as accurate as Parakeet. The clear difference is to `DictationTranscriber`.

## 9. Not tested

- Any other Mac with a real person talking. GitHub's test Macs only check that the app starts there and understands a sound file.
- A headset with the lid closed.
- Languages other than English.
