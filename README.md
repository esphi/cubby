<p align="center">
  <img src="docs/icon.png" width="128" alt="Cubby">
</p>

<h1 align="center">Cubby</h1>

<p align="center"><b>Your MacBook notch, finally useful.</b><br>
A free, open-source notch app with a tiny jelly mascot that lives in your notch.</p>

<p align="center">
  <a href="https://github.com/esphi/cubby/releases/latest"><b>⬇ Download for macOS</b></a> ·
  <a href="docs/cubby-film.mp4">▶ Watch the film</a> ·
  <a href="README.tr.md">Türkçe</a>
</p>

<p align="center">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-7c5cff">
  <img alt="Apple Silicon" src="https://img.shields.io/badge/Apple%20Silicon-native-7c5cff">
  <img alt="Signed and notarized" src="https://img.shields.io/badge/signed%20%26%20notarized-yes-5ee0a0">
  <img alt="License MIT" src="https://img.shields.io/badge/license-MIT-lightgrey">
</p>

<p align="center">
  <a href="docs/cubby-film.mp4"><img src="docs/cubby-film.gif" width="860" alt="Cubby film preview"></a>
</p>

## Why Cubby

- **Everything one hover away.** Music, files, clipboard, agenda, focus timer and your Mac's status open right from the notch.
- **Private by design.** No account, no analytics, no server. Summaries and to-dos use the AI model on your Mac.
- **It has a personality.** Cubby follows your cursor, blinks, sleeps, celebrates and wears one of 160 outfits.

## Tour

| | |
|---|---|
| <img src="docs/home.png" alt="Home"><br>**Home** · time, music, what's next and quick actions | <img src="docs/drop.png" alt="Drop targets"><br>**Files** · drag a file to the notch and drop it on a target |
| <img src="docs/files.png" alt="Shelf"><br>**Convert** · JPG, HEIC, PDF, shrink, remove background, copy text | <img src="docs/clipboard.png" alt="Clipboard"><br>**Clipboard** · everything you copy, ⌃⌥V from anywhere |
| <img src="docs/pick.png" alt="Grab text"><br>**Grab text** (⌃⌥S) · copy, translate or find to-dos with on-device AI | <img src="docs/music.png" alt="Music"><br>**Music** · live in the notch, with lyrics and rhythm |
| <img src="docs/focus.png" alt="Focus"><br>**Focus** · a countdown that stays in the notch | <img src="docs/ai.png" alt="AI"><br>**AI** · Claude Code and Codex sessions and limits at a glance |
| <img src="docs/settings.png" alt="Settings"><br>**Settings** · tabs, looks, shortcuts and more | <img src="docs/wardrobe.png" alt="Wardrobe"><br>**Wardrobe** · outfits that follow your mood, or one you pick |

## Keyboard shortcuts

| Shortcut | Action |
|---|---|
| ⌃⌥V | Clipboard history: arrows to pick, Enter to paste |
| ⌃⌥S | Grab text from the screen |
| ⌃⌥N | Tell Cubby: turn a sentence into a reminder, event, timer or note |
| ⌃⌥P | Start or pause the teleprompter |
| ⌃⌥⇧V | Paste without formatting |
| ⌃⌥M | Mute or unmute the microphone |
| ⌃⌥← ⌃⌥→ ⌃⌥↩ ⌃⌥⌫ | Window snapping: halves, fill, restore (off by default) |

## Everything it does

**While the notch is closed**, it can show the song that's playing, your next meeting, a focus timer, a download including Steam, a live football score, or whether Claude Code and Codex are working or waiting for you. Cubby stays on the right by default, leaving scores and other status information on the left. You can change this in Settings.

**Hover over it** to open the panel. You can choose click to open and hide optional tabs in Settings.

| Tab | What's inside |
|---|---|
| Home | Weather, music with lyrics, internet radio, what's next, and quick actions |
| Files | Keep and convert files, and view recent screenshots |
| Clipboard | Search the text, links and images you've copied. Press ⌃⌥V to open it and use the arrow keys to select an item. Enter pastes into the previous app with Accessibility permission |
| Agenda | Today's calendar, reminders, a note, countdowns and world clocks |
| Focus | Focus timer and screen time. Start a focus session from a reminder and mark it complete when the session ends |
| Teleprompter | A script that scrolls under the camera and can follow your voice |
| AI | Watch Claude Code and Codex sessions live from local logs, including the latest request, steps and reply. The tab also shows usage limits and appears when either tool is detected |
| Market | Exchange rates, gold and other market data. Enable the tab in Settings. For stocks, add your own Twelve Data API key, which Cubby stores in Keychain |
| Mac | Battery, disks, sound output, keep awake and disk cleanup |

### Files

Pick a file to change its format, shrink it, remove its background or copy its text. Originals stay intact. Output files go to `Downloads/Cubby`.


You can also drop a file straight onto a target while dragging it to the notch.


### Grab text from screen (⌃⌥S)

Frame part of the screen to copy, translate or search its text, open a QR link, or ask about the selection. Summaries, answers and to-dos use the model on your Mac.


### Also

- Cubby has 43 preset looks and 160 wardrobe items. Pick a fixed look or let Cubby dress for its mood, activity or the genre of the music playing in Music or Spotify.
- When a track changes, the closed notch can briefly expand into a Dynamic Island-style music card with artwork, track name, artist and progress. Use the 10-second rewind button on the card or in the player.
- The line along the notch edge can show track progress, stay fully lit, react to the music or be turned off. Rhythm mode needs macOS 14.2 and System Audio Recording permission. Cubby measures the music level without saving audio.
- The optional lyrics strip shows the current synced lyric under the closed notch when one is available. On macOS 14.2 or later, you can also enable music pausing when another app starts using the microphone during a call.
- Claude Code permission requests can be answered from the notch. This is off by default. Enabling it backs up the settings and adds a single `PermissionRequest` hook to `~/.claude/settings.json` or the directory set by `CLAUDE_CONFIG_DIR`. You can allow once, deny or hand the request back to the terminal. Approval applies only to the current request. If Cubby gives no answer, Claude Code prompts in the terminal.
- Steam download progress comes from local Steam files. Cubby can greet you at the first panel opening of the day or after a long break, and show confetti for a finished Steam download, a goal, a finished focus session or the last reminder of the day.
- Browse internet radio stations from Radio Browser, play HTTPS streams and save favorites.
- **Tell Cubby** (⌃⌥N) turns a plain sentence into a reminder, calendar event, timer or note for you to review. It uses local rules and can refine the result with Apple's on-device model when available.
- World clocks show the time in up to six selected time zones and the difference from your local time.
- Cubby can show a notch alert 10 minutes before a followed football match. Hide scores until you hover over them.
- The open panel can follow the season and special dates. Pick a decoration yourself or turn it off in Settings.
- Weather can use your location or a city you enter. Automatic location checks normally run once every 24 hours. The forecast refreshes separately.
- The notch briefly labels camera and microphone use. Press ⌃⌥M to mute or unmute the default input on supported devices.
- Window snapping is off by default. Drag a window to the notch to choose a layout, or use ⌃⌥← and ⌃⌥→ for halves, ⌃⌥↩ to fill the usable screen, and ⌃⌥⌫ to restore.
- Volume and brightness in the notch are off by default.
- Paste without formatting (⌃⌥⇧V) and optional eye breaks every 20 minutes.
- English and Turkish.

## Requirements

- macOS 14 or later. Macs without a notch get a small one in the menu bar.
- Translation needs macOS 15. Summaries, to-dos and questions need macOS 26 with Apple Intelligence enabled. Questions about images without text need macOS 27.

## Build it

You need Xcode 27 or later.

```bash
git clone https://github.com/esphi/cubby.git
cd cubby
./derle.sh ac
```

The script builds and signs `build/Cubby.app`. The `ac` argument opens it after the build. Run the tests with `swift test`.

The script uses an Apple Development certificate if available and falls back to ad hoc signing. Set `CUBBY_IMZA` to choose a signing identity. With ad hoc signing, macOS may ask for permissions again after a rebuild.

### Add a wardrobe item

Put the PNG in `Kaynak/maskot/esya`. Add a matching `CubbyItem` case in [CubbyLook.swift](Sources/Kutu/CubbyLook.swift) and a row with its slot and both names in [CubbyCatalog.swift](Sources/Kutu/CubbyCatalog.swift).

## Privacy

<details>
<summary>No account, analytics or server. Show which services Cubby contacts and why.</summary>

Cubby has no account, analytics or server of its own. Cubby processes calendar and reminder data, clipboard history, screen time, audio, screen selections and AI session logs on your Mac. Clipboard history skips copies from known password managers and items marked as sensitive. Claude Code permission requests pass through a local socket. Steam download status comes from local files.

| Service | Destination and data |
|---|---|
| iTunes Search | `itunes.apple.com/search` receives the Spotify artist, track name and system region for an uncached genre lookup when genre-based outfits are enabled. Cubby reads the genre directly from Music. |
| Spotify artwork | Cubby downloads the cover image from the URL returned by Spotify for the current track. The host comes from Spotify at runtime. Cubby reads Music artwork directly from the Music app. |
| LRCLIB | `lrclib.net/api/get` receives artist, track name and duration when available. The fallback at `lrclib.net/api/search` receives artist and track name. |
| Radio Browser | `de1.api.radio-browser.info/json/stations/search` and the fallback `nl1.api.radio-browser.info/json/stations/search` receive the selected country code and any station name search. Playback connects to the selected station's HTTPS stream URL from the directory. The player may also fetch resources referenced by that stream. |
| Open-Meteo | `geocoding-api.open-meteo.com/v1/search` receives the entered city and interface language. `api.open-meteo.com/v1/forecast` receives coordinates rounded to two decimal places, whether they come from Location Services or the city search. |
| Truncgil | `finans.truncgil.com/v4/today.json` provides market data for Home and Market. |
| SportScore | `sportscore.com/api/v1/team/` receives the selected team identifiers for schedules. `sportscore.com/api/v1/football/live/` returns live scores. Cubby downloads team crests from the HTTPS URLs supplied in the match data. |
| Twelve Data | When stock quotes are configured and Market is visible, `api.twelvedata.com/quote` receives stock symbols and the API key in the authorization header. |

macOS Location Services obtains your location. Apple's reverse geocoding service may receive the rounded coordinates to look up a place name. macOS can download language or model assets for on-device translation and Apple Intelligence. Calendar, Reminders and Notes can sync items through accounts configured in macOS. For Claude usage limits, Cubby runs the installed Claude Code CLI with `/usage`. The CLI handles its own connection through the configured service.

When you choose **Search**, your browser sends the selected text to `www.google.com/search`. Opening a QR, clipboard or meeting link hands it to the browser or the associated app. Cubby recognizes meeting links from `meet.google.com`, Zoom subdomains under `zoom.us`, `teams.microsoft.com`, `teams.live.com`, Webex subdomains under `webex.com`, `facetime.apple.com`, `whereby.com` and `discord.gg`. The SportScore credit and Twelve Data sign-up links open `sportscore.com/` and `twelvedata.com/register`. **Open in ChatGPT** hands the selected thread to the app that handles Codex links.

</details>

## Permissions

<details>
<summary>Every permission is optional. Show the full list.</summary>

You can run Cubby without granting these permissions.

| Permission | What it enables | Optional |
|---|---|---|
| Calendar (full access) | Show events and add approved calendar events | Yes |
| Reminders (full access) | Show, add and complete reminders | Yes |
| Camera | Mirror preview | Yes |
| Microphone | Voice input, voice following and the teleprompter's audio glow | Yes |
| Speech Recognition | On-device transcription for voice input and voice following | Yes |
| Location | Weather for your current location. You can enter a city instead | Yes |
| Screen Recording | Select and capture a screen region | Yes |
| System Audio Recording | Measure music levels for the rhythm line, without saving audio | Yes |
| Accessibility | Window snapping, notch volume and brightness controls, and automatic pasting from clipboard history or when pasting without formatting | Yes |
| Automation | Query and control Music and Spotify, and add approved notes to Apple Notes | Yes |
| Notifications | Focus, break and timer alerts | Yes |
| Files and Folders | Access to protected folders when listing screenshots, working with files or scanning for disk cleanup, if macOS asks | Yes |

The notch's camera and microphone indicators, microphone mute and call-based music pausing use device status or controls without camera or microphone capture permissions.

</details>

## Credits

Masa (MIT) provided the poems and religious holiday dates. Liquid Glass UI (MIT) inspired the button design. Cubby's illustrations were generated with ChatGPT. Football scores come from [SportScore](https://sportscore.com/). File action, clipboard and screenshot ideas came from Nashi, ClipBoardLine and Tendedero. See [Lisanslar.txt](Kaynak/veri/Lisanslar.txt) for notices.

Film music: "Chill Wave" by Kevin MacLeod ([incompetech.com](https://incompetech.com)), licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

The code comments are in Turkish. Issues and pull requests are welcome in either language.

## License

[MIT](LICENSE)
