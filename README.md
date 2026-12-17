# Sauti

![Sauti: hold Fn and speak, and a sound wave flows from the microphone into a text window, where your words appear at the cursor.](docs/images/hero.svg)

Sauti ("voice" in Swahili) is push-to-talk dictation for the macOS menu bar.
Hold a key, speak, and release the key: Sauti types your words at the cursor,
in any app. Speech recognition runs on your Mac, so your voice and your text do
not leave it. There is no account and no cloud service. Sauti is built to be
light on memory and CPU: it pauses its audio engine between dictations and
checks its state only every 15 seconds (its use is not yet measured).

- Hold Fn (or Right Option or Right Command) to talk. Tap two times for
  hands-free mode.
- On-device speech recognition with NVIDIA Parakeet, through FluidAudio.
  English only.
- A word list and corrections for your names and jargon.
- Voice commands: "new line", "new paragraph" and "scratch that".
- Removes "um", "uh" and doubled short words ("the the"), and fits the text to terminals and chat
  apps.
- Puts your clipboard back, and keeps text from password fields out of history.

> **Status: early, personal-use software.** Sauti is written for one Apple
> silicon Mac with macOS 26. The unit tests pass, but the installed app has not
> yet had its first smoke test on a real Mac. Expect rough edges.

## Install

You need macOS 26 and the Command Line Tools. You do not need Xcode.

1. Make the signing identity, one time only. First read "The signing key".
   Then run `scripts/make-signing-cert.sh`. It adds a self-signed certificate
   and private key, "Sauti Local Signing", to your login keychain, valid for 10
   years. If the identity is there, the script does nothing. Each build signed
   with it keeps the Microphone and Accessibility permissions.
2. Run `scripts/build-app.sh`. It builds a release binary, signs it with the
   hardened runtime, installs it at `~/Applications/Sauti.app` and opens it.
   If the first signing asks for your login password, choose Always Allow.
   - It signs and checks the new app at `Sauti.app.new` first. Then it quits
     Sauti and waits up to 5 seconds. If a step fails or Sauti does not quit,
     the installed app does not change. Quit Sauti and run the script again.
   - The previous app moves to `Sauti.app.old`. The next install deletes it.
   - To install in a different folder, set `SAUTI_APP` to the full path of the
     app, for example `SAUTI_APP=~/Apps/Sauti.app`. The path must end in
     `.app`, and its folder must exist.
   - At `Sauti.app` and `Sauti.app.old`, the script replaces or deletes only a
     Sauti app (identifier `local.sauti`). If one is a different item, the
     script stops and changes nothing. It always deletes `Sauti.app.new`, its
     own build folder, so keep nothing else at that path.
   - Without the identity, the script signs ad hoc, and macOS forgets the
     permissions at each rebuild. Then remove Sauti from the Accessibility list
     with − and add it again.
3. Give the permissions. Sauti asks for Microphone and Accessibility when it
   starts. It needs Accessibility (Privacy & Security) for the hotkey and to
   paste, and checks for it every 2 seconds. If the menu shows "Hotkey is off:
   allow Sauti under Input Monitoring", click it, turn on Sauti (or add it with
   +), then quit and reopen Sauti.
4. In System Settings › Keyboard, set "Press 🌐 key to" to Do Nothing. If you
   do not, macOS also acts on Fn. The menu shows a warning until you do.
5. If you use Wispr Flow, which also uses Fn, quit it and stop it from
   starting at login (its own setting, or System Settings › General › Login
   Items & Extensions). While it runs and the hotkey is Fn, Sauti does not
   record. A held Fn, a double tap or Fn+Space
   shows a reminder; a tap or an Fn shortcut shows nothing.

### The signing key

The script gives `/usr/bin/codesign` access to the private key (`-T`). After
Always Allow, any program that runs as you can sign with the key, with no
prompt, and so replace the Sauti binary and keep its permissions. This risk is
accepted, so that a rebuild does not ask for your password. To get a prompt
each time, remove `-T /usr/bin/codesign` from the script before you run it and
choose Allow; or remove codesign from the key's Access Control list in Keychain
Access. The key cannot be exported. If you lose it, run the script again and
give the permissions again.

### Go back to the previous build

Quit Sauti. If `~/Applications/Sauti.app.bad` is there from an earlier time,
delete it first, or `mv` puts the app inside it. Then run:

```sh
mv ~/Applications/Sauti.app ~/Applications/Sauti.app.bad
mv ~/Applications/Sauti.app.old ~/Applications/Sauti.app
open ~/Applications/Sauti.app
```

The permissions stay if the identity signed both builds. The next build
deletes `Sauti.app.old`, so go back first. If the two builds pin different
model commits, the models download again.

## Speech models

On first launch, Sauti downloads two models from Hugging Face into
`~/Library/Application Support/FluidAudio/Models/`: Parakeet TDT 0.6B v2, the
speech model (`parakeet-tdt-0.6b-v2`, 464 MB), and Parakeet CTC 110M for the
word list (`parakeet-ctc-110m-coreml`, 103 MB), about 0.57 GB in all. The
first menu line shows "Downloading speech model: N%", then "Preparing speech
model…", then "Ready". After that, Sauti works offline.

Sauti loads the models from fixed Hugging Face commits, set in
`Sources/Sauti/SpeechEngine.swift`. The first launch with these commits checks
the models already in the folder and downloads only the files that differ.
After that, a build with other commits deletes both model folders and
downloads them again (0.57 GB). Do this with the network on and the disk space
free.

If a model does not load, Sauti tries again after 30 seconds, 2 minutes and 10
minutes. After that, click the first menu line. A dictation made while the
model loads waits for it. If the load fails, the dictation is lost and Sauti
tells you.

A test on 25 sentences spoken by the author chose Parakeet with the word list
(4.9% word error rate, 0.07 s per clip) over Whisper large-v3-turbo (3.9%,
6.27 s per clip). The test tool is not part of this repository.

## Use

The default hotkey is Fn (🌐). The "Hold to talk" menu also offers Right
Option and Right Command, with the same gestures. A change of key cancels a
recording in progress.

| Gesture | Result |
|---|---|
| Hold Fn, speak, release Fn | Sauti puts the text at the cursor. |
| Tap Fn two times quickly | Hands-free mode. Press Fn again to stop. |
| Hold Fn, then press Space | Hands-free mode (Fn only). Release both keys. Press Fn again to stop. |
| Escape while Sauti listens | Cancels. The app does not get the Escape. |
| Hold Fn, press another key in the first second | Cancels, so Fn shortcuts such as Fn+Delete work. |
| One short tap of Fn | Nothing. |
| Control+Command+V | Pastes a held dictation, or else the last transcript. |

- Sauti records from the key press, so it keeps your first word. The sound and
  the level bars come after a hold of 0.25 seconds. A double tap is a press
  shorter than 0.25 seconds, then a second press within 0.35 seconds.
- A recording stops after 10 minutes, and Sauti holds its text.
- Sauti cancels a recording when the screen locks, when another user's session
  comes in front, or when the Mac goes to sleep. Nothing from it is
  transcribed.
- Control+Command+V needs exactly Control and Command, with the key that types
  "v" in your layout. While Sauti runs, other apps do not get it.
- With no speech, Sauti shows "No speech heard", or says that the microphone
  sent no sound.
- At quit, Sauti finishes an open recording and waits up to 4 seconds for
  dictations in progress. It does not paste them. With "Keep history" on, a
  dictation that is ready in time is in "Recent" when Sauti starts again. With
  "Keep history" off, or for text spoken under secure input, it is lost. A
  dictation that is not ready after 4 seconds (for example, while the model
  still downloads) is lost; the log says how many. Then Sauti puts your
  clipboard back.

### Voice commands & shortcuts

The Sauti menu › "Voice commands & shortcuts" lists the keys above for your
hotkey, and these spoken commands. "Full guide…" opens this page. Hold the
pointer over the menu-bar icon to see the hotkey.

| Say | Result |
|---|---|
| "new line" | A line break. |
| "new paragraph" | A blank line. |
| "scratch that" | Removes the sentence before it. Pause, then say it on its own. |

"No wait" and "I mean" stay as words. Sauti removes "um", "uh" and "erm", and
the second copy of a doubled "I", "we", "she", "they", "the" or "a" ("I I"
becomes "I").

Until your first dictation, the pill says "Ready: hold Fn (🌐) and speak" when
the model is ready. After later dictations, the pill shows five short tips,
each one time: at most two each time Sauti starts, at least two dictations
apart, and never in place of another message. Sauti skips
the tip for a feature that you already used. If you say "scratch that" after
a comma, so that it stays as words, the pill tells you one time how to say it. VoiceOver
reads every notice in the pill, but not its status text such as "Waiting for
the speech model…".

### What Sauti does to the text

- It removes fillers such as "um", "uh" and "erm". A filler written in
  capitals ("HMM", "UM") is a name or a unit and stays.
- Say "new line" or "new paragraph" anywhere, or alone for only the break.
  After "a", "the" or a similar word, the words stay ("a new line of shoes").
- Say "scratch that" (or "no, scratch that") as a sentence by itself, after a
  short pause, to remove the sentence before it: "Send it Tuesday. Scratch
  that. Send it Wednesday." pastes "Send it Wednesday." It removes the
  sentence as the speech engine punctuated it, so two sentences spoken without
  a pause can both go. Saying it twice in a row removes one sentence. It never
  reaches past a line break; right after "new line" or "new paragraph" it
  removes only the break. The pill says "Scratch that: removed one sentence",
  or "Scratched: nothing to paste" when nothing is left.
- "Scratch that" never changes text Sauti already pasted: at the start of a
  dictation the words stay. To undo an earlier paste, press Command+Z in the
  app; to drop a recording, press Escape while you speak. In the middle of a
  sentence ("at 3, scratch that, at 4"), as part of one ("scratch that off
  the list") or after an abbreviation such as "p.m." or "Dr.", the words
  stay. They also stay when the sentence to remove may begin after an
  abbreviation that can end a sentence, such as "etc." or "approx.". "No wait", "I mean" and "actually" are not commands; they stay as
  you said them. To write "Scratch that." as a sentence by itself, type it.
- It applies your corrections.
- It removes a short word said twice by mistake: "I", "we", "she", "they",
  "the" and "a" ("the the build" becomes "the build"). It does this only when
  a single space separates the two copies, the second is in lowercase (or is "I") and
  more words follow. "Ann said it, it is not true", "log in in five minutes", "pole
  pole", "we finished Phase I I think" and repeated phrases stay as you said them. It does not do this in a
  terminal. To remove other repeats, add a correction such as `to to => to`;
  your corrections run first, and that one also changes "talk to to get
  access".
- It tidies spaces and punctuation.
- In a terminal, the text becomes one line with no added capitals. A dictation
  of only "new line" types nothing there, and Sauti says so. In a terminal or a
  chat app, a single sentence loses its full stop.
- Sauti adds a space when the text before the cursor needs one. It reads that
  text through Accessibility, or else uses its own last dictation into the same
  app in the last two minutes, if you did not type or switch apps since.

Terminals: Terminal, iTerm2, Ghostty, Warp, kitty, Alacritty and WezTerm. Chat
apps: Slack, WhatsApp, Messages, Discord, Telegram, Microsoft Teams and Signal.

### Held dictations

Sauti takes the style from the app in front when you release the key. It
pastes only into that app, while it is still in front and the screen is
unlocked, in the order that you spoke. In these cases Sauti holds the text and
tells you to press Control+Command+V: you switched apps before the text was
ready; the screen locked (Sauti tells you after you unlock); the recording
reached its 10-minute limit; the model was loading at the key release and the
text was ready more than 15 seconds later; or secure input was on while you
spoke and is off when the text is ready.

Control+Command+V pastes the held dictation until the next dictation is pasted
or held, or you clear the history. When a newer dictation replaces a held one,
Sauti tells you that the earlier one is in "Recent", or, for text from a
password field, that it was dropped.

Text spoken under secure input is not kept in history. Control+Command+V
copies it once, for 30 seconds, for you to paste into the password field with
Command+V. It is forgotten at sleep, at the lock screen, when another user's
session comes in front, and at "Clear history". If its text is ready only
after the screen locked, Sauti drops it. When Sauti drops it without "Clear
history", it tells you when you are back. At sleep or lock, a secret that Sauti copied to
the clipboard is taken off it at once.

### Your clipboard

Sauti puts the text on the clipboard and presses Command+V. After 1.2 seconds
it puts your clipboard back, if nothing else changed the clipboard. The text
has the `org.nspasteboard.TransientType` marker, so clipboard managers that
obey it do not record it, and it does not go to your other devices.
- If macOS does not let Sauti read the clipboard, Sauti pastes but cannot put
  your clipboard back. The first time, it tells you to allow Sauti under
  Privacy & Security › Paste from Other Apps.
- Sauti does not keep a clipboard of more than 32 MB, and tells you.
- Sauti does not keep an item that a password manager marked
  `org.nspasteboard.ConcealedType`. When it would put your clipboard back, it
  clears the clipboard and says "Copied password cleared. Copy it again." If
  you copied something since, Sauti leaves it and says nothing.
- Under secure input (a password field, or Secure Keyboard Entry in a
  terminal), Sauti only copies the text, hidden from clipboard managers and
  kept out of history, and tells you to press Command+V. After 30 seconds it
  puts your clipboard back.
- Without Accessibility, Sauti only copies the text and tells you.

### The menu

The first line shows the model state and the hotkey; click it to retry a
failed load. ⚠ lines show a missing permission, a conflict or a file problem.
"Recent" shows the 10 newest transcripts; click one for a normal copy. "Clear
history" also drops a held dictation. "Use built-in mic when headphones are
Bluetooth" is on by default; it does not apply while the lid is closed.
"Sounds" and "Keep history" are on by default. The icon is a waveform when
ready, a filled circle while you speak, an hourglass while the model loads, and
a triangle for a warning.

The pill on the screen shows one message at a time. A message about your text
stays for at least 3 seconds. If a recording cuts it short, it shows again
when the recording ends.

### Word list and corrections

Both files are in `~/Library/Application Support/Sauti/`. Sauti makes them
with examples, which you can edit or delete. Lines that start with `#` are
comments. Save the files as plain text (UTF-8). If Sauti cannot read a file,
it tells you and uses nothing from it.

`vocabulary.txt` has one word or phrase on each line. The engine favours these
words. Words with fewer than 3 characters are ignored; add them as corrections.
Sauti reads the file at launch and at "Reload word list and corrections".

`corrections.txt` changes what the engine writes into what you meant, for
example `post gres, postgres QL => PostgreSQL`. Spoken forms go on the left, separated by
commas. The match ignores case. If two lines give the same spoken form, the
later line wins. Sauti reads the file again at the next dictation after you
save it. The written forms also go into the word list at launch and at Reload.
At the start of a sentence, a lowercase written form takes a capital if the
engine wrote one. A written form with a capital (iPhone) stays as typed.

### History

Sauti keeps the 20 newest transcripts. With "Keep history" on, it saves them
to `~/Library/Application Support/Sauti/history.json`. With it off, new
transcripts stay in memory only. Only turning "Keep history" off or "Clear
history" deletes `history.json` and `history.json.bad`. Starting Sauti never
deletes `history.json`. When you turn "Keep history" on, the saved transcripts load after this
session's own. If `history.json` cannot be read, Sauti moves it to
`history.json.bad`, over an older one; if the move fails, the next save
replaces it. If reading, saving or deleting a history file fails, Sauti says
"History file problem: see the log" once, and "Recent" shows a warning until a
later step succeeds.

### Settings file

The menu writes `~/Library/Application Support/Sauti/settings.json`, with the
keys `trigger` (`fn`, `rightOption` or `rightCommand`), `sounds`,
`preferBuiltInMic`, `keepHistory` and `tipsShown`. Sauti also writes it when it
records a one-time hint or tip, from the settings it read at launch, so quit Sauti
before you edit the file by hand. A missing or mistyped key
keeps its default. `tipsShown` lists the one-time hints and tips that Sauti
showed, or skipped because you used the feature; quit Sauti and delete it to
see them again.
Sauti keeps ids in it that it does not know, and shows no tips while
`settings.json` cannot be read. Sauti ignores any other key and leaves it out of the next save. A
`keepHistory` value that is not `true` or `false` turns history off. If
`settings.json` cannot be read, Sauti starts with the default settings and
history off. It keeps a copy as `settings.json.bad` when it can, and says
so in a notice and in the menu. Your next settings change saves over the file.
Sauti writes `settings.json` and `history.json` as plain files, so a link at
either path is replaced by a file at the next save.

## Resource use

The models use about 0.57 GB of disk, and stay loaded in memory while Sauti
runs, so a dictation does not wait for a load. A recording stays in memory
until it is transcribed: about 3.8 MB a minute, at most 38 MB. Between
dictations, Sauti pauses its audio engine. A timer checks the hotkey and the
icon every 15 seconds. The memory and CPU use of the running app are not yet
measured.

![A vintage dark chrome microphone on a stand, warm amber lights blurred behind it.](docs/images/microphone.jpg)

Photo by [Yoel J Gonzalez](https://unsplash.com/@yoeljgonzalez) on [Unsplash](https://unsplash.com/photos/a-black-microphone-with-a-blurry-background-Nf3ko-k2TPI)

## Privacy

Sauti does all its work on this Mac. It uses the network only to get the
speech models, and keeps audio in memory only. In `~/Library/Application
Support/Sauti/` it keeps `settings.json`, `vocabulary.txt`, `corrections.txt`,
`history.json` (when "Keep history" is on), and a `.bad` copy of a file that
could not be read. Sauti marks the history files to be left out of Time
Machine when it loads, saves or moves them. Copies already in a backup or a
local snapshot stay until they are removed.

The log does not contain your dictated text, word list, corrections or
clipboard. Only these values in it are public:

- step and event names, for example that a dictation was held and why (this
  can show that you spoke under secure input);
- file steps and file names;
- error domains and codes;
- counts: dictations lost at quit, and how often "scratch that" and the
  doubled-word rule acted;
- why the keyboard event tap was switched off;
- at debug level, the time of the first key event.

None of them holds dictated text. The text of an error shows as `<private>`. To read the log live, run
`log stream --level info --predicate 'subsystem == "local.sauti"'`; for the
last hour, `log show --last 1h --info` with the same predicate. To see one
area, add `AND category == "engine"`. The categories are `files`, `engine`,
`audio`, `hotkey` and `login`. To see how key events are timed, use
`--level debug` with `category == "hotkey"` and press a key once after launch.

## Known limits

- Sauti checks the app, not the window: a dictation can go into another window,
  tab or chat of the same app.
- Sauti does not detect a terminal inside an editor (VS Code, Cursor, Zed) or
  in Hyper, Tabby or Rio. There the text keeps its line breaks and capitals.
- Sauti cannot see when an app pastes. An app that takes more than 1.2 seconds
  can paste your old clipboard.

## Uninstall

In the Sauti menu, turn off "Open at login", then quit Sauti. Run the commands
below in this order, because `tccutil` finds Sauti through the installed app.
A "No such file" error is normal. If you installed with `SAUTI_APP`, use that
path. Keep other folders in `FluidAudio/Models` if another app uses them.

```sh
tccutil reset All local.sauti
rm -r ~/Applications/Sauti.app ~/Applications/Sauti.app.old ~/Applications/Sauti.app.new ~/Applications/Sauti.app.bad
rm -r ~/Library/Application\ Support/Sauti
rm -r ~/Library/Application\ Support/FluidAudio/Models/parakeet-tdt-0.6b-v2
rm -r ~/Library/Application\ Support/FluidAudio/Models/parakeet-ctc-110m-coreml
defaults delete local.sauti
rm -r ~/Library/Caches/local.sauti ~/Library/HTTPStorages/local.sauti
security delete-identity -c "Sauti Local Signing"
```

## Development

Build with `swift build`. Run the tests with `scripts/test.sh` (add `--filter
HotkeyGestureTests` for one suite): it adds the test library paths of the
Command Line Tools. The app target has no tests. Put logic that needs a test in
`Sources/SautiCore`, and test it in `Tests/SautiCoreTests`.

## Licence

Sauti is under the MIT licence. See [LICENSE](LICENSE).

## Credits

- [FluidAudio](https://github.com/FluidInference/FluidAudio) runs the speech
  models on the Mac. Apache License 2.0.
- The speech model is NVIDIA
  [Parakeet TDT 0.6B v2](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v2),
  in the Core ML conversion
  [FluidInference/parakeet-tdt-0.6b-v2-coreml](https://huggingface.co/FluidInference/parakeet-tdt-0.6b-v2-coreml).
  CC-BY-4.0.
- The word-list model is NVIDIA
  [Parakeet TDT-CTC 110M](https://huggingface.co/nvidia/parakeet-tdt_ctc-110m),
  in the Core ML conversion
  [FluidInference/parakeet-ctc-110m-coreml](https://huggingface.co/FluidInference/parakeet-ctc-110m-coreml).
  CC-BY-4.0.
- The models are not in this repository. Sauti downloads them from Hugging
  Face at first launch.
- Microphone photo by
  [Yoel J Gonzalez](https://unsplash.com/@yoeljgonzalez) on
  [Unsplash](https://unsplash.com/photos/a-black-microphone-with-a-blurry-background-Nf3ko-k2TPI),
  under the [Unsplash License](https://unsplash.com/license), cropped.
