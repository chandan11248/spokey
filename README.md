<p align="center"><img src="Icon/AppIcon.svg" width="120" alt="Spokey icon"></p>
<h1 align="center">Spokey</h1>
<p align="center"><b>Say it. It's written.</b><br>Free dictation for the Mac. Hold right Option, talk, let go, and the text appears where your cursor is.</p>

<p align="center"><a href="https://chandan11248.github.io/spokey/Film/launch-film.mp4"><img src="Film/loop.webp" width="800" alt="Hold one key and talk. Let go, and 0.2 seconds later it is written."></a><br>
<a href="https://chandan11248.github.io/spokey/Film/launch-film.mp4"><b>▶ Watch the film with sound</b></a> (74 seconds)</p>

- **Private:** your voice is turned into text on your Mac. It is never saved and never sent anywhere.
- **Light:** 100 dictations a day use about 0.03% of the battery.
- **Quick:** the text appears about 0.2 seconds after you let go.
- **In any app:** it types where your cursor is, like a keyboard.

## The numbers

Measured on one MacBook Pro (M4 Pro, macOS 27.0.1). [BENCHMARKS.md](BENCHMARKS.md) says how, and lists more engines.

| | Spokey |
|---|---|
| From letting go to the finished text | about 0.2 s |
| Battery, 100 dictations of 10 seconds a day | 0.03% |
| Battery, waiting in the background all day | 0.0013% |
| Memory, waiting in the background | 40 to 60 MB |
| Memory, while you talk and for one minute after | about 520 MB |
| Processor, waiting in the background | 0.01 s in 45 s |
| Disk | 7 MB for the app, 461 MB for the speech model |
| Wrong words, reading aloud | 3.6% |
| Wrong words, conversation in 19 accents | 13.5% |

Next to Apple's dictation engine for developers, `DictationTranscriber`, on the same Mac and the same recordings:

| | Spokey | Apple |
|---|---|---|
| Energy for 10 seconds of speech | **0.51 J** | 5.30 J |
| Wrong words, reading aloud | **3.6%** | 15.2% |
| Wrong words, conversation in 19 accents | **13.5%** | 24.0% |
| Memory, waiting | 40 to 60 MB | **14 MB** |
| Memory, working | 520 MB | **150 MB** |

The Dictation built into macOS 27 may do better than this, because on some Macs it uses an extra model for English. Apple's newer engine for developers, `SpeechTranscriber`, is about as accurate as Spokey.

## Install

You need a Mac with Apple silicon (M1 or newer) and macOS 14 or newer.

1. Download **Spokey.zip** from the [latest release](https://github.com/chandan11248/spokey/releases/latest), open it, and drag Spokey into your Applications folder.
2. Open Spokey. macOS blocks it the first time, because Apple has not checked the app. Click **Done**, go to System Settings > Privacy & Security, scroll down and click **Open Anyway**.
3. Allow the microphone.
4. In System Settings > Privacy & Security, turn on Spokey in the list below. It needs this to notice the key and to type for you.

   | Your macOS | Name of the list |
   |---|---|
   | 14 to 26 | Accessibility |
   | 27.0 to 27.2 | Device Control and Data Access |
   | 27.3 or newer | System & App Protection Override |

   On 27.3, macOS warns that it can no longer protect your data from the app, as it does for other apps that control the keyboard. If Spokey is not in the list, add it with **+**, then choose **Override System Protections**. (These two steps come from other developers. I have not tried 27.3 yet.)
5. Wait for the speech model (461 MB, only once). The microphone icon in the menu bar shows how far it is.

Now hold **right Option** and talk. To have Spokey ready after every restart, click its icon and choose **Start at Login**.

**Is the download really made from this code?** GitHub builds it, not a person. You can check: `gh attestation verify Spokey.zip --repo chandan11248/spokey`

## Good to know

- **Languages:** Bulgarian, Croatian, Czech, Danish, Dutch, English, Estonian, Finnish, French, German, Greek, Hungarian, Italian, Latvian, Lithuanian, Maltese, Polish, Portuguese, Romanian, Russian, Slovak, Slovenian, Spanish, Swedish and Ukrainian. It notices by itself which one you speak. Other languages do not work.
- **Special characters:** right Option still types them. As soon as you press another key with it, Spokey stops listening and throws the recording away.
- **Microphone:** it uses the Mac's own one, and only while you hold the key. With the lid closed it uses the one chosen in System Settings > Sound. It never uses an iPhone.
- **Internet:** only for downloading the speech model once, from [Hugging Face](https://huggingface.co/FluidInference/parakeet-tdt-0.6b-v3-coreml).
- **After an update:** if nothing happens when you hold the key, remove Spokey from the list in step 4 with **−** and add it again. macOS treats every new version as a new app.
- **Text got lost?** Click the icon and choose **Copy Last Text**.

**Tested so far:** used for real on one Mac with macOS 27.0.1. GitHub also tries every version on macOS 15 and 26, with a sound file instead of a microphone. macOS 14 and 27.3 are untested. Tell me how it runs on your Mac: [open an issue](https://github.com/chandan11248/spokey/issues) with your Mac model and macOS version.

## Build it yourself

You need Xcode 26 or newer.

```sh
git clone https://github.com/chandan11248/spokey.git
cd spokey
./build.sh
open Spokey.app
```

Run the tests with `swift test`. `Spokey.app/Contents/MacOS/Spokey --transcribe file.wav` prints the text of a sound file.

| To change | Look in |
|---|---|
| The key | `Sources/SpokeyCore/KeyWatcher.swift` |
| The language, or how long the model stays in memory | `Sources/SpokeyCore/Transcriber.swift` |

## Remove it

Quit Spokey from its icon, then delete the app, `~/Library/Application Support/Spokey` and `~/Library/Caches/io.github.chandan11248.spokey`.

## Thanks

The speech model is [Parakeet TDT 0.6B v3](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3) by NVIDIA (CC BY 4.0). [FluidAudio](https://github.com/FluidInference/FluidAudio) by Fluid Inference (Apache 2.0) runs it on the Neural Engine. Spokey itself is under the [MIT licence](LICENSE); see also the [third-party notices](THIRD-PARTY-NOTICES.md). It is not made or endorsed by Apple or NVIDIA.

In the film, the narrator's voice is made by a computer and the message to Maya is invented. The "Listening" label is the app's own, and the text is what Spokey wrote when it heard the narrator.
