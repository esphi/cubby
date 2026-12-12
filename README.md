<p align="center">
  <img src="docs/banner.png" alt="Cubby: your MacBook notch, finally useful" width="100%">
</p>

<p align="center">
  <a href="https://github.com/esphi/cubby/releases/latest/download/Cubby-1.0.1.dmg"><img src="docs/download.svg" alt="Download Cubby for macOS" height="56"></a>
</p>

<p align="center">
  <a href="https://github.com/esphi/cubby/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/esphi/cubby?style=flat-square&color=7c5cff&label=release"></a>
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-7c5cff?style=flat-square">
  <img alt="Signed and notarized" src="https://img.shields.io/badge/signed%20%26%20notarized-yes-3fb950?style=flat-square">
  <a href="https://github.com/esphi/cubby/releases"><img alt="Downloads" src="https://img.shields.io/github/downloads/esphi/cubby/total?style=flat-square&color=7c5cff"></a>
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/github/license/esphi/cubby?style=flat-square&color=lightgrey"></a>
</p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#what-cubby-does">Features</a> ·
  <a href="#keyboard-shortcuts">Shortcuts</a> ·
  <a href="#faq">FAQ</a> ·
  <a href="#build-from-source">Build</a> ·
  <a href="README.tr.md">Türkçe</a>
</p>

Cubby turns the black notch on your MacBook into a small control center. Hover over it to see your music, drop a file to convert it, find something you copied an hour ago or check whether Claude Code is waiting for you. A jelly mascot lives in the notch, follows your cursor, falls asleep when you're away and has 160 outfits to wear.

It's free, it has no account and no analytics, and the AI features run on your Mac.

<p align="center">
  <a href="docs/cubby-film.mp4"><img src="docs/cubby-film.gif" width="860" alt="Cubby in action. Click to watch the 40-second film."></a>
  <br><sub>Click to watch the 40-second film</sub>
</p>

## Install

**Download:** get [Cubby-1.0.1.dmg](https://github.com/esphi/cubby/releases/latest/download/Cubby-1.0.1.dmg), open it and drag Cubby into Applications.

**Homebrew:**

```bash
brew trust --cask esphi/tap/cubby
brew install --cask esphi/tap/cubby
```

Cubby is signed and notarized by Apple, so macOS opens it without the "unidentified developer" block. On first launch a short tour shows you the notch, a file drop and the shortcuts. Cubby updates itself. You can also choose **Check for Updates…** from the Cubby icon in the menu bar.

Requires macOS 14 Sonoma or later on an Apple Silicon Mac.

## What Cubby does

<table>
  <tr>
    <td width="50%" valign="top"><img src="docs/home.png" alt="Home tab"><br><b>Home</b><br>The time, what's playing, what's next, a live score and quick actions in one hover.</td>
    <td width="50%" valign="top"><img src="docs/drop.png" alt="Drop targets"><br><b>Drop a file on the notch</b><br>Turn it into a JPG, shrink it, remove its background or make a PDF before you let go.</td>
  </tr>
  <tr>
    <td valign="top"><img src="docs/pick.png" alt="Grab text"><br><b>Grab text from the screen</b> <kbd>⌃⌥S</kbd><br>Frame any part of the screen to copy, translate or summarize the text, or pull to-dos out of it with on-device AI.</td>
    <td valign="top"><img src="docs/clipboard.png" alt="Clipboard history"><br><b>Clipboard history</b> <kbd>⌃⌥V</kbd><br>Everything you copied, searchable. Password managers are skipped.</td>
  </tr>
  <tr>
    <td valign="top"><img src="docs/music.png" alt="Music"><br><b>Music</b><br>Spotify and Music with artwork, synced lyrics and a notch edge that moves with the beat. Internet radio is built in.</td>
    <td valign="top"><img src="docs/ai.png" alt="AI sessions"><br><b>Claude Code and Codex</b><br>See when a session finishes or needs you, follow its steps live and keep an eye on your usage limits.</td>
  </tr>
  <tr>
    <td valign="top"><img src="docs/focus.png" alt="Focus"><br><b>Focus</b><br>A timer that stays in the closed notch, plus your screen time.</td>
    <td valign="top"><img src="docs/wardrobe.png" alt="Wardrobe"><br><b>Wardrobe</b><br>160 outfits. Pick one, or let Cubby dress for its mood, what you're doing or the genre that's playing.</td>
  </tr>
</table>

<details>
<summary><b>Everything else</b></summary>

<br>

**While the notch is closed**, it can show the song that's playing, your next meeting, a focus timer, a download (Steam included), a live football score, or whether Claude Code and Codex are working or waiting for you.

| Tab | What's inside |
|---|---|
| Home | Weather, music with lyrics, internet radio, what's next and quick actions |
| Files | Keep and convert files, and see recent screenshots |
| Clipboard | Text, links and images you copied. ⌃⌥V opens it, arrows pick, Enter pastes |
| Agenda | Today's calendar, reminders, a note, countdowns and up to six world clocks |
| Focus | Focus timer and screen time. Start a session from a reminder and tick it off at the end |
| Teleprompter | A script that scrolls under the camera and can follow your voice |
| AI | Claude Code and Codex sessions read from local logs: latest request, steps, reply and usage limits |
| Market | Exchange rates and gold. Add your own Twelve Data key for stocks; it's kept in Keychain |
| Mac | Battery, disks, sound output, keep awake and disk cleanup |

- When the track changes, the closed notch can grow into a Dynamic Island style music card.
- The line along the notch edge can show track progress, react to the music or stay off. Rhythm mode needs macOS 14.2 and System Audio Recording permission. Audio is measured, never saved.
- Music can pause on its own when another app starts using the microphone for a call (macOS 14.2+).
- **Tell Cubby** (⌃⌥N) turns a plain sentence into a reminder, event, timer or note for you to review.
- Claude Code permission requests can be answered from the notch. This is off by default. Turning it on backs up your settings and adds a single `PermissionRequest` hook to `~/.claude/settings.json` (or `CLAUDE_CONFIG_DIR`). If Cubby doesn't answer, Claude Code asks in the terminal as usual.
- A notch alert 10 minutes before a followed football match, with scores hidden until you hover if you prefer.
- Camera and microphone use is labeled in the notch. ⌃⌥M mutes the default input.
- Window snapping, notch volume and brightness are there but off by default.
- Confetti for a finished download, a goal for your team, a finished focus session or the last reminder of the day.
- Seasonal decorations, a greeting after a long break, optional eye breaks every 20 minutes.
- English and Turkish.

</details>

## Keyboard shortcuts

| Shortcut | Action |
|---|---|
| <kbd>⌃⌥V</kbd> | Clipboard history |
| <kbd>⌃⌥S</kbd> | Grab text from the screen |
| <kbd>⌃⌥N</kbd> | Tell Cubby: a sentence becomes a reminder, event, timer or note |
| <kbd>⌃⌥P</kbd> | Start or pause the teleprompter |
| <kbd>⌃⌥⇧V</kbd> | Paste without formatting |
| <kbd>⌃⌥M</kbd> | Mute or unmute the microphone |
| <kbd>⌃⌥←</kbd> <kbd>⌃⌥→</kbd> <kbd>⌃⌥↩</kbd> <kbd>⌃⌥⌫</kbd> | Window halves, fill and restore (off by default) |

## FAQ

<details>
<summary><b>My Mac doesn't have a notch. Does Cubby work?</b></summary>
<br>
Yes. Macs without a notch get a small one in the menu bar, and everything else works the same way.
</details>

<details>
<summary><b>Does it run on Intel Macs?</b></summary>
<br>
The release is built for Apple Silicon only.
</details>

<details>
<summary><b>Why does it ask for so many permissions?</b></summary>
<br>
Every permission is optional and belongs to one feature: Calendar for your agenda, Screen Recording for grabbing text, Accessibility for snapping windows. Skip the ones you don't need and the rest of Cubby keeps working. See <a href="#permissions">Permissions</a> for the full list.
</details>

<details>
<summary><b>Does anything leave my Mac?</b></summary>
<br>
There is no account, analytics or Cubby server. Summaries, translations and to-dos use the models built into macOS. Weather, lyrics, radio, scores and market data come from public services, listed in <a href="#privacy">Privacy</a> with exactly what each one receives.
</details>

<details>
<summary><b>How do I start it when my Mac starts?</b></summary>
<br>
Settings → General → <i>Open at login</i>.
</details>

<details>
<summary><b>How do I uninstall it?</b></summary>
<br>
Quit Cubby from its menu bar icon and move it to the Trash. To remove its data as well, delete <code>~/Library/Application Support/Kutu</code>. With Homebrew: <code>brew uninstall --zap --cask cubby</code>. If you turned on Claude Code approvals, turn them off in Settings first so the hook is removed.
</details>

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
| GitHub | Cubby checks `github.com/esphi/cubby/releases/latest/download/appcast.xml` for updates and downloads new versions from GitHub releases. |

macOS Location Services obtains your location. Apple's reverse geocoding service may receive the rounded coordinates to look up a place name. macOS can download language or model assets for on-device translation and Apple Intelligence. Calendar, Reminders and Notes can sync items through accounts configured in macOS. For Claude usage limits, Cubby runs the installed Claude Code CLI with `/usage`. The CLI handles its own connection through the configured service.

When you choose **Search**, your browser sends the selected text to `www.google.com/search`. Opening a QR, clipboard or meeting link hands it to the browser or the associated app. Cubby recognizes meeting links from `meet.google.com`, Zoom subdomains under `zoom.us`, `teams.microsoft.com`, `teams.live.com`, Webex subdomains under `webex.com`, `facetime.apple.com`, `whereby.com` and `discord.gg`. The SportScore credit and Twelve Data sign-up links open `sportscore.com/` and `twelvedata.com/register`. **Open in ChatGPT** hands the selected thread to the app that handles Codex links.

</details>

## Permissions

<details>
<summary>Every permission is optional. Show the full list.</summary>

| Permission | What it enables |
|---|---|
| Calendar (full access) | Show events and add approved calendar events |
| Reminders (full access) | Show, add and complete reminders |
| Camera | Mirror preview |
| Microphone | Voice input, voice following and the teleprompter's audio glow |
| Speech Recognition | On-device transcription for voice input and voice following |
| Location | Weather for your current location. You can enter a city instead |
| Screen Recording | Select and capture a screen region |
| System Audio Recording | Measure music levels for the rhythm line, without saving audio |
| Accessibility | Window snapping, notch volume and brightness, and automatic pasting from clipboard history or when pasting without formatting |
| Automation | Query and control Music and Spotify, and add approved notes to Apple Notes |
| Notifications | Focus, break and timer alerts |
| Files and Folders | Access to protected folders when listing screenshots, working with files or scanning for disk cleanup, if macOS asks |

The notch's camera and microphone indicators, microphone mute and call-based music pausing use device status or controls without camera or microphone capture permissions.

Translation needs macOS 15. Summaries, to-dos and questions need macOS 26 with Apple Intelligence turned on. Questions about images without text need macOS 27.

</details>

## Build from source

You need Xcode 27 or later.

```bash
git clone https://github.com/esphi/cubby.git
cd cubby
./derle.sh ac      # build, sign and open build/Cubby.app
swift test         # run the tests
```

The script signs with an Apple Development certificate if you have one and falls back to ad hoc signing. Set `CUBBY_IMZA` to choose a signing identity. With ad hoc signing, macOS may ask for permissions again after each rebuild.

**Adding an outfit:** put a 545×495 PNG of Cubby wearing it in `Kaynak/maskot/tam/`, add a matching case to `CubbyItem` in [CubbyLook.swift](Sources/Kutu/CubbyLook.swift) and a row with its slot and both names in [CubbyCatalog.swift](Sources/Kutu/CubbyCatalog.swift).

## Contributing

Bug reports, ideas and pull requests are welcome, in English or Turkish. Please [open an issue](https://github.com/esphi/cubby/issues/new/choose) before a large change so we can talk it through. Questions and show-and-tell go to [Discussions](https://github.com/esphi/cubby/discussions). The code comments are in Turkish.

## Credits

Masa (MIT) provided the poems and religious holiday dates. Liquid Glass UI (MIT) inspired the button design. Cubby's illustrations were generated with ChatGPT. Football scores come from [SportScore](https://sportscore.com/). File action, clipboard and screenshot ideas came from Nashi, ClipBoardLine and Tendedero. See [Lisanslar.txt](Kaynak/veri/Lisanslar.txt) for notices.

Film music: "Chill Wave" by Kevin MacLeod ([incompetech.com](https://incompetech.com)), licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

## Star history

<a href="https://star-history.com/#esphi/cubby&Date">
  <img src="https://api.star-history.com/svg?repos=esphi/cubby&type=Date" alt="Star history" width="600">
</a>

## License

[MIT](LICENSE)
