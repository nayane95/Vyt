<p align="center">
  <img src="Resources/AppIcon.png" width="128" alt="Vyt app icon">
</p>

<h1 align="center">Vyt — Native YouTube client for macOS</h1>

<p align="center">
  <a href="https://nayane95.github.io/Vyt/">Website</a> ·
  <a href="https://github.com/nayane95/Vyt/releases/latest">Download for Mac</a> ·
  <a href="#installation">Installation</a> ·
  <a href="#build-from-source">Build from source</a> ·
  <a href="https://github.com/nayane95/Vyt/issues">Report an issue</a>
</p>

Vyt is an unofficial YouTube app for Mac built with Swift and SwiftUI. Press **⌘K** to search,
keep a video beside your work with Picture in Picture or the floating mini player, or send it
to a bigger screen with AirPlay.

![Vyt Home on macOS with a featured video, topic filters and a sidebar for subscriptions and playlists](docs/images/vyt-home.png)

*Both screenshots show Vyt’s native SwiftUI views with fictional video data and generated thumbnails.*

> Vyt is an independent research and learning project with no affiliation to YouTube or Google.
> It uses unofficial interfaces that may change or stop working. Read the [account and usage risks](#legal)
> before signing in.

## Find videos with ⌘K

Open the search palette to see recent searches, suggestions and video previews. You can browse
topic shelves without signing in. Sign in to access subscriptions, playlists, Watch Later,
liked videos and history, or to leave comments.

![Vyt search palette showing suggestions and a video preview for the query alpine](docs/images/vyt-search.png)

## Playback and customization

- **Native playback** uses AVPlayer with full screen, Picture in Picture, AirPlay and a floating mini player.
- **Video controls** include automatic quality selection, resolutions up to 4K when available,
  playback speeds from 0.25× to 2× and an Up Next countdown.
- **Layout settings** let you hide comments, sidebar sections, hero banners and player buttons,
  or turn off Liquid Glass.
- **Offline viewing** lets you save videos you have the [right to save](#legal).

### Player shortcuts and resume

The [v0.2.0 notes](RELEASE.md) cover keyboard controls, watched progress and automatic resume.
Check the [latest release](https://github.com/nayane95/Vyt/releases/latest) for availability in the downloadable app.

| Action | Default keys |
| --- | --- |
| Play or pause | Space or K |
| Skip back or forward 10 seconds | ← / → or J / L |
| Adjust volume or mute | ↑ / ↓ or M |
| Toggle full screen or mini player | F or I |
| Change speed | `<` / `>` |
| Jump to a percentage of the video | 0–9 |

## Requirements

- macOS 15 Sequoia or later. Liquid Glass needs macOS 26 or later; macOS 15 uses frosted materials instead.
- An Apple silicon or Intel Mac.

## Installation

### Terminal (recommended)

Review the [installation script](install.sh) before running it in Terminal.

```sh
curl -fsSL https://raw.githubusercontent.com/nayane95/Vyt/main/install.sh | sh
```

The script downloads the latest release, checks it against its SHA-256 checksum, installs **Vyt.app** to
`/Applications` (or `~/Applications` on an account without admin rights), and opens it. Run the same
command again to update. To install somewhere else, set `VYT_DEST`:

```sh
curl -fsSL https://raw.githubusercontent.com/nayane95/Vyt/main/install.sh | VYT_DEST=~/Apps sh
```

### Updating (v0.2.0 onward)

Vyt looks for a new release on GitHub at launch and once a day, and shows an **Update** button when there is
one. It then installs it with the same script and opens again. **Vyt → Check for Updates…** looks right away;
**Settings → General** turns the automatic check off.

### Download by hand

1. Download `Vyt-<version>.dmg` from the [latest release](https://github.com/nayane95/Vyt/releases/latest).
2. Open it and drag **Vyt** into **Applications**.
3. Vyt is not notarized by Apple. If macOS blocks the download, review the warning and
   consider [building from source](#build-from-source).

### Build from source

You need Xcode 26 or later (or a Swift 6.2 toolchain).

```sh
git clone https://github.com/nayane95/Vyt.git
cd Vyt
./scripts/package.sh --open      # builds dist/Vyt.app and opens it
```

Other useful commands:

```sh
swift test                         # unit tests, using saved fixtures
VYT_LIVE=1 swift test              # also run the tests that reach the network
./scripts/package.sh --universal   # one app for Apple silicon and Intel, as releases ship
```

### Uninstall

Delete any saved videos on Vyt's **Downloads** page first (macOS keeps them outside the app), then quit
Vyt and run:

```sh
rm -rf /Applications/Vyt.app ~/Library/Application\ Support/Vyt
defaults delete local.vyt
```

If you signed in, also delete the `local.vyt` item in **Keychain Access**.

## Privacy

- Vyt has no servers of its own, no analytics and no tracking.
- Signing in is optional. It happens on Google's own sign-in page, inside the app. The resulting session
  is kept only in your Mac's Keychain and is sent only to the service it came from. Sign Out deletes it.
- From v0.2.0, Vyt asks GitHub once a day whether there's a new version. You can turn this off in **Settings → General**.
- As you type a search, Vyt asks Google's public suggestion service for completions. You can turn this
  off in **Settings → Search**.
- Saved videos, settings and how far you watched each video stay on your Mac. Clear the last in
  **Settings → Watching**.

## Releasing

Pushing a version tag runs [the release workflow](.github/workflows/release.yml). It tests, builds a
universal app, and publishes `Vyt.zip`, its checksum and a `.dmg` as a GitHub Release, which the install
script then picks up. The release page's text comes from [RELEASE.md](RELEASE.md), so update it before tagging a release.

If a run fails after the tag is pushed, fix the cause, push the fix to `main`, then release the same tag
again from **Actions → Release → Run workflow**.

## Legal

**Research and learning only.** Vyt is provided for personal, educational and research use: to study
native macOS app development and how media clients work. It is not a commercial product. It is not sold,
and it carries no advertising.

**No affiliation.** Vyt is not affiliated with, endorsed by or sponsored by YouTube, Google LLC, Alphabet
Inc., or any content creator. All trademarks, service marks, logos and product names belong to their
owners and are mentioned only to identify them. Vyt has its own name and icon, and it does not present
itself as an official app.

**Unofficial interfaces.** Vyt talks to a video service through interfaces that are not documented or
supported for third-party apps. Those interfaces can change or stop working at any time, and using them
may conflict with the service's Terms of Service. **You are responsible for making sure your use of Vyt
complies with every agreement and law that applies to you,** including the service's Terms of Service and
the laws of your country. If you are not sure, do not use it.

**Content and copyright.** Vyt runs no content hosting service. Everything it shows comes from
the service at your request and belongs to its creators. The offline feature is for your personal viewing
of content you have the right to save. Do not use Vyt to copy, redistribute, publish or otherwise infringe
anyone's copyright or other rights.

**Your account.** Signing in is optional. An unofficial client may be treated differently by the service,
and that could include limits on, or action against, the account you use. If that concerns you, use Vyt
without signing in, or with an account you don't depend on.

**No warranty.** Vyt is provided **"as is", without warranty of any kind**, express or implied, including
merchantability, fitness for a particular purpose and non-infringement. In no event shall the authors or
contributors be liable for any claim, damages or other liability arising from, out of or in connection
with Vyt or its use, including loss of data, loss of account access, or legal claims by third parties.

**Takedown.** If you are a rights holder and believe this project infringes your rights, please
[open an issue](https://github.com/nayane95/Vyt/issues) or contact the maintainer. The concern will be
reviewed promptly and in good faith, including by removing features or taking the project down.

## Acknowledgements

- **[ytms](https://github.com/kasvith/ytms)** by [@kasvith](https://github.com/kasvith): the inspiration
  and reference for this project's approach, design and installer.
- **[yt-dlp](https://github.com/yt-dlp/yt-dlp)**: its public documentation of client versions was used as a
  reference.
