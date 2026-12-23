<p align="center">
  <img src="Resources/AppIcon.png" width="128" alt="Vyt app icon">
</p>

<h1 align="center">Vyt</h1>

<p align="center">A native macOS video app written in SwiftUI, built as a research and learning project.</p>

---

> **Disclaimer.** Vyt is an independent, unofficial project. It is **not affiliated with, endorsed by,
> sponsored by, or connected in any way to YouTube, Google LLC, or Alphabet Inc.** "YouTube" and "Google"
> are trademarks of Google LLC and are named here only to state that there is no relationship. See
> [Legal](#legal) before using it.

## About

Vyt is a study in building a modern macOS app with SwiftUI: Liquid Glass surfaces, `AVPlayer` playback
with Picture in Picture and AirPlay, a ⌘K command palette, user-configurable keyboard shortcuts, and a
Keychain-backed session. It exists to learn and experiment with these, not as a commercial product.

Vyt was inspired by **[ytms](https://github.com/kasvith/ytms)** by [@kasvith](https://github.com/kasvith),
a native macOS music app. ytms's code and design notes showed what a native, well-made client can be. Its
window layout, glass styling and install script were the starting point for Vyt's own. Thank you to its
author.

## Features

- **Watching:** quality picker (Auto up to 4K), playback speed from 0.25× to 2×, Picture in Picture,
  AirPlay, full screen, a floating mini player, and autoplay with an Up Next countdown.
- **Player keys:** Space or K to play and pause, ← → or J L to skip 10 seconds, ↑ ↓ for volume, M to mute,
  F for full screen, I for the mini player, < > for speed, and 0–9 to jump through the video.
- **Finding:** a ⌘K palette with live suggestions, recent searches and video previews. Topic shelves can be
  browsed without signing in.
- **Signed in (optional):** home feed, subscriptions, history, Watch Later, liked videos, playlists,
  comments, likes and subscribing.
- **Your way:** settings to show or hide the Up Next column, comments, hero banners, player buttons and
  sidebar sections; every shortcut can be changed; Liquid Glass can be turned off.
- **Watched:** a red bar on each video shows how much you've seen, and it picks up where you left off.
- **Offline:** save a video to watch later without a connection (see [Legal](#legal)).

## Requirements

- macOS 15 Sequoia or later. Liquid Glass needs macOS 26 or later; macOS 15 uses frosted materials instead.
- An Apple silicon or Intel Mac.

## Installation

### Terminal (recommended)

Paste this into Terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/nayane95/Vyt/main/install.sh | sh
```

The script downloads the latest release, checks it against its SHA-256 checksum, installs **Vyt.app** to
`/Applications` (or `~/Applications` on an account without admin rights), and opens it. Run the same
command again to update. To install somewhere else, set `VYT_DEST`:

```sh
curl -fsSL https://raw.githubusercontent.com/nayane95/Vyt/main/install.sh | VYT_DEST=~/Apps sh
```

The script is short and readable; please [read it](install.sh) before you run it.

### Updating

Vyt looks for a new release on GitHub at launch and once a day, and shows an **Update** button when there is
one. It then installs it with the same script and opens again. **Vyt → Check for Updates…** looks right away;
**Settings → General** turns the automatic check off.

### Download by hand

1. Download `Vyt-<version>.dmg` from the [latest release](https://github.com/nayane95/Vyt/releases/latest).
2. Open it and drag **Vyt** into **Applications**.
3. Vyt is not notarized by Apple, so macOS blocks the first launch of a copy downloaded in a browser.
   Clear that flag once:

   ```sh
   xattr -dr com.apple.quarantine /Applications/Vyt.app
   ```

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
- Vyt asks GitHub once a day whether there's a new version. You can turn this off in **Settings → General**.
- As you type a search, Vyt asks Google's public suggestion service for completions. You can turn this
  off in **Settings → Search**.
- Saved videos, settings and how far you watched each video stay on your Mac. Clear the last in
  **Settings → Watching**.

## Releasing

Pushing a version tag runs [the release workflow](.github/workflows/release.yml). It tests, builds a
universal app, and publishes `Vyt.zip`, its checksum and a `.dmg` as a GitHub Release, which the install
script then picks up. The release page's text comes from [RELEASE.md](RELEASE.md), so update it first:

```sh
git tag v0.1.0 && git push origin v0.1.0
```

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

**Content and copyright.** Vyt hosts, stores and distributes no content. Everything it shows comes from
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
